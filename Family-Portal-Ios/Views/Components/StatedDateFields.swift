import SwiftUI

/// Form rows asking for a date as exactly as the family knows it, opening on a full date — the web's `StatedDateField`.
struct StatedDateFields: View {
    let label: String
    @Binding var form: StatedDateForm
    /// A due date, or a server that only takes full dates.
    var fullOnly = false

    var body: some View {
        if fullOnly || form.kind == .day {
            dayRow
            if !fullOnly {
                Button(Copy.statedDate.dontKnow) { form.setKind(.year) }
            }
        } else {
            Picker(Copy.statedDate.known, selection: Binding(get: { form.kind }, set: { form.setKind($0) })) {
                ForEach(StatedDate.Kind.allCases) { kind in
                    Text(Copy.statedDate.kind(kind)).tag(kind)
                }
            }
            if form.kind == .month {
                Picker(Copy.statedDate.month, selection: $form.month) {
                    if form.month == 0 {
                        Text("Choose…").tag(0)
                    }
                    ForEach(Array(Calendar.current.monthSymbols.enumerated()), id: \.offset) { index, name in
                        Text(name).tag(index + 1)
                    }
                }
            }
            if form.kind != .unknown {
                LabeledContent(Copy.statedDate.year) {
                    TextField(Copy.statedDate.year, text: $form.year)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                if !form.stated.isValid {
                    Text(Copy.statedDate.yearHint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var dayRow: some View {
        if let day = form.day {
            DatePicker(label, selection: Binding(get: { day }, set: { form.day = $0 }), displayedComponents: .date)
        } else {
            LabeledContent(label) {
                Button(Copy.statedDate.chooseDay) { form.day = form.suggestedDay() }
            }
        }
    }
}

/// The birth date section of the Add and Edit Person forms.
struct BirthDateSection: View {
    @Binding var born: StatedDateForm
    @Binding var isPregnancy: Bool
    let fullOnly: Bool

    private var title: String {
        if isPregnancy { return "Due Date" }
        return born.kind == .day ? "Birthday" : Copy.birth.date
    }

    private var showsPregnancyOption: Bool {
        guard born.kind == .day, let day = born.day else { return isPregnancy }
        return AgeCalculator.offersPregnancyOption(isPregnancy: isPregnancy, birthday: day)
    }

    /// The server refuses a birth date after today unless the baby isn't born yet; caught here, since a queued save would only fail later.
    static func canSave(_ born: StatedDateForm, isPregnancy: Bool) -> Bool {
        isPregnancy ? born.stated.fullDate != nil : born.stated.isValid && !born.isInFuture()
    }

    var body: some View {
        Section {
            if showsPregnancyOption {
                Toggle("Baby isn't born yet", isOn: $isPregnancy)
            }
            StatedDateFields(label: title, form: $born, fullOnly: fullOnly || isPregnancy)
        } header: {
            Text(title)
        } footer: {
            if !isPregnancy && born.isInFuture() {
                Text(Copy.person.futureBirthday)
                    .foregroundStyle(.red)
            } else {
                Text(isPregnancy
                     ? "An unborn record's age reads in weeks, and keeps counting in weeks past the due date."
                     : "Used to calculate ages across the app.")
            }
        }
    }
}

/// Marks that someone has died, with a date only if it is known — the web's `DeathFields`.
struct DeathSection: View {
    @Binding var death: DeathForm
    let birth: StatedDate

    var body: some View {
        Section {
            Toggle(Copy.death.mark, isOn: $death.died)
            if death.died {
                StatedDateFields(label: Copy.death.date, form: $death.date)
            }
        } footer: {
            if let problem = death.problem(birth: birth) {
                Text(problem)
                    .foregroundStyle(.red)
            } else if death.died {
                Text(Copy.death.hint)
            }
        }
    }
}
