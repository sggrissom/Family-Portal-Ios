import SwiftData
import SwiftUI

/// Starting a book — the web's `/new-book` (`frontend/pages/books/new-book.tsx`). Who and when, what to include, a title; then the server gathers the records, the device drafts the book exactly as the web would, and the draft is saved and opened.
struct NewBookView: View {
    let preset: BookPlans.Preset
    let onCreated: @MainActor (BookDTO) -> Void

    @Environment(BookService.self) private var service
    @Environment(AuthService.self) private var authService
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Person.name) private var allPeople: [Person]

    @State private var personIds: [Int] = []
    /// Who was ticked or unticked by hand in a family yearbook, over its suggestions.
    @State private var choices: [Int: Bool] = [:]
    @State private var yearKind: BookPlans.YearKind = .calendar
    @State private var year = 0
    @State private var age = 0
    @State private var customStart = Calendar.current.date(byAdding: .day, value: -90, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var match = "any"
    @State private var categories: [String] = BookCategory.all.map(\.value)
    @State private var showGrowth = true
    @State private var density: BookDensity = .balanced
    @State private var title = ""
    @State private var titleTouched = false
    @State private var isBusy = false
    @State private var error: String?
    @State private var didSeed = false

    private var today: String { WhenEntry.localDateString(Date()) }

    private var exactAge: Bool { BookPlans.goesByExactAge(preset.value, yearKind) }

    /// The people of this household a book like this can be about.
    private var people: [BookPlans.Candidate] {
        let household = allPeople.filter { isOwn($0) }.compactMap { person in
            person.serverId.map { BookPlans.Candidate(id: $0, name: person.name, life: person.life, isExtended: person.isExtended) }
        }
        return BookPlans.eligible(household, today: today, exactAge: exactAge)
    }

    /// Left out for want of a full birthday, where one is needed.
    private var undated: [Person] {
        exactAge ? allPeople.filter { isOwn($0) && $0.lacksFullBirthday } : []
    }

    private func isOwn(_ person: Person) -> Bool {
        guard let ownFamily = authService.currentUser?.familyId else { return true }
        return (person.familyRemoteId ?? ownFamily) == ownFamily
    }

    private var isFull: Bool { !preset.isSingle && chosen.count >= BookPlans.maxPeople }

    private var chosen: [BookPlans.Candidate] {
        personIds.compactMap { id in people.first { $0.id == id } }
    }

    private var period: BookPlans.Period? {
        let first = chosen.first
        let birthday = first?.life.fullBirthday?.recordDayKey
        switch preset.value {
        case BookPreset.firstYear:
            return birthday.map { BookPlans.firstYear(birthday: $0) }
        case BookPreset.year:
            guard first != nil else { return nil }
            switch yearKind {
            case .past: return BookPlans.pastYear(today: today)
            case .age: return birthday.map { BookPlans.yearOfAge(birthday: $0, age: age) }
            case .calendar: return BookPlans.calendarYear(year)
            }
        case BookPreset.familyYear:
            return BookPlans.calendarYear(year)
        default:
            let start = WhenEntry.localDateString(customStart)
            let last = WhenEntry.localDateString(customEnd)
            guard last >= start else { return nil }
            return BookPlans.Period(start: start, end: BookDay.addDays(last, 1))
        }
    }

    private var shownTitle: String {
        guard !titleTouched, let period, !chosen.isEmpty else { return title }
        return BookPlans.defaultTitle(preset: preset.value, names: chosen.map(\.name), period: period, yearKind: yearKind, age: age)
    }

    private var notBornYet: [BookPlans.Candidate] {
        guard let period else { return [] }
        return chosen.filter { !$0.isBorn(by: period.end) }
    }

    private var years: [Int] {
        BookPlans.yearsToOffer(preset.isSingle && !chosen.isEmpty ? chosen : people, today: today)
    }

    private var isReady: Bool {
        period != nil && !chosen.isEmpty && notBornYet.isEmpty && !categories.isEmpty && !isBusy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.label).font(BookType.serif(.title3))
                            Text(preset.blurb).font(.footnote).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: preset.symbol)
                    }
                }

                peopleSection
                if preset.value != BookPreset.firstYear { whenSection }

                Section {
                    if let period {
                        Text("Covers \(BookDay.bookDates(start: period.start, end: period.end))")
                    } else {
                        Text("Choose who and when.").foregroundStyle(.secondary)
                    }
                    if !notBornYet.isEmpty {
                        Text("\(BookAssembler.joinNames(notBornYet.map(\.name))) \(notBornYet.count > 1 ? "were" : "was") not born yet.")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.footnote)

                Section("What to include") {
                    ForEach(BookCategory.all) { category in
                        Toggle(category.label, isOn: Binding(
                            get: { categories.contains(category.value) },
                            set: { on in
                                categories = on ? categories + [category.value] : categories.filter { $0 != category.value }
                            }
                        ))
                    }
                    Toggle("Growth", isOn: $showGrowth)
                    Picker("How many photos", selection: $density) {
                        ForEach(BookDensity.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    TextField("Title", text: Binding(
                        get: { shownTitle },
                        set: { title = String($0.prefix(120)); titleTouched = true }
                    ))
                    .font(BookType.serif(.title3))
                } header: {
                    Text("Title")
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await create() }
                    } label: {
                        HStack {
                            Spacer()
                            if isBusy {
                                ProgressView()
                                Text("Gathering…")
                            } else {
                                Text("Make the Draft").bold()
                            }
                            Spacer()
                        }
                    }
                    .disabled(!isReady)
                }
            }
            .navigationTitle("New Book")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .interactiveDismissDisabled(isBusy)
            .onAppear(perform: seed)
        }
    }

    // MARK: - Sections

    private var peopleSection: some View {
        Section {
            if people.isEmpty && undated.isEmpty {
                Text("Add someone with a birthday first.").foregroundStyle(.secondary)
            }
            let isFull = self.isFull
            ForEach(people) { person in
                Button {
                    toggle(person.id)
                } label: {
                    HStack {
                        Text(person.name).foregroundStyle(.primary)
                        Spacer()
                        if personIds.contains(person.id) {
                            Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                        }
                    }
                }
                .disabled(isFull && !personIds.contains(person.id))
                .accessibilityAddTraits(personIds.contains(person.id) ? .isSelected : [])
            }
            if !preset.isSingle && people.count > BookPlans.maxPeople {
                Text("A book can be about up to \(BookPlans.maxPeople) people.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            FullBirthdayNote(people: undated)
            if !preset.isSingle && chosen.count > 1 {
                Picker("Which photos", selection: $match) {
                    Text("Photos of any of them").tag("any")
                    Text("Only photos of all of them").tag("all")
                }
            }
        } header: {
            Text(preset.isSingle ? "Whose book?" : "Who's in it?")
        }
    }

    @ViewBuilder
    private var whenSection: some View {
        Section("When") {
            if preset.value == BookPreset.year {
                Picker("Which year", selection: $yearKind) {
                    ForEach(BookPlans.YearKind.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            if preset.value == BookPreset.familyYear || (preset.value == BookPreset.year && yearKind == .calendar) {
                Picker("Year", selection: Binding(get: { year }, set: { pickYear($0) })) {
                    ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                }
            }
            if preset.value == BookPreset.year && yearKind == .age, let life = chosen.first?.life, let birthday = life.fullBirthday {
                Picker("Age", selection: $age) {
                    ForEach(0...BookPlans.ageNow(birthday: birthday.recordDayKey, today: life.lastAgedDay().recordDayKey), id: \.self) { age in
                        Text(age == 0 ? "Birth to one" : "\(age) to \(age + 1)").tag(age)
                    }
                }
            }
            if preset.value == BookPreset.custom {
                DatePicker("From", selection: $customStart, displayedComponents: .date)
                DatePicker("Through", selection: $customEnd, displayedComponents: .date)
            }
        }
    }

    // MARK: - Behaviour

    /// The web's defaults: the youngest person for a book about one; for a family year, last year (this one in December) and the immediate family alive in it.
    private func seed() {
        guard !didSeed else { return }
        didSeed = true
        let thisYear = Int(today.prefix(4)) ?? 2026
        let familyYear = today.dropFirst(5).prefix(2) == "12" ? thisYear : thisYear - 1
        year = thisYear
        showGrowth = preset.value != BookPreset.familyYear
        if preset.value == BookPreset.familyYear {
            pickYear(familyYear)
        } else if let youngest = BookPlans.youngest(people) {
            personIds = [youngest.id]
        }
    }

    /// A yearbook's suggestions are worked out again only here, so nobody is ticked or unticked while the year stays put.
    private func pickYear(_ year: Int) {
        self.year = year
        if preset.value == BookPreset.familyYear {
            personIds = BookPlans.yearbookPeople(people, year: year, choices: choices)
        }
    }

    private func toggle(_ id: Int) {
        error = nil
        if preset.isSingle {
            personIds = [id]
            age = 0
            year = max(year, years.last ?? year)
        } else if personIds.contains(id) {
            personIds.removeAll { $0 == id }
            choices[id] = false
        } else {
            personIds.append(id)
            choices[id] = true
        }
    }

    private func create() async {
        guard let period, isReady else { return }
        isBusy = true
        error = nil
        defer { isBusy = false }

        let title = shownTitle
        let ids = chosen.map(\.id)
        let sentCategories = Set(categories).count == BookCategory.all.count ? [] : categories.sorted()
        do {
            let gathered = try await service.sources(personIds: ids, preset: preset.value, startDate: period.start, endDate: period.end)
            let plan = BookDTO(
                personIds: ids,
                preset: preset.value,
                title: title,
                startDate: period.start,
                endDate: period.end,
                density: density.rawValue,
                categories: sentCategories,
                match: match,
                showGrowth: showGrowth,
                items: []
            )
            let draft = BookAssembler.draft(plan, sources: gathered.sources, density: density)
            let created = try await service.createBook(
                personIds: ids,
                preset: preset.value,
                startDate: period.start,
                endDate: period.end,
                content: draft.content(reviewedAt: nil)
            )
            dismiss()
            onCreated(created)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
