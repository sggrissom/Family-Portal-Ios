import SwiftUI
import SwiftData

/// Home: the immediate family's strip, birthdays, what's in season, a featured memory, on this day, the last two weeks with older records just entered, and the quieter prompts last — the web's dashboard.
/// The strip and Recent render from the store, so they are up before the network answers. Nudges, In season and On this day come from `GetDashboard`, cached: the last good answer shows at once and is replaced when a fetch lands.
/// A cached dashboard from an earlier day is stale in exactly the sections that name a day — a birthday "tomorrow", an event "Today" — so those three are held back until a fresh one arrives.
struct HomeView: View {
    @Query private var people: [Person]
    @Query private var relations: [PersonRelation]
    @Query(sort: \Milestone.date, order: .reverse) private var milestones: [Milestone]
    @Query(sort: \GrowthData.date, order: .reverse) private var growth: [GrowthData]
    @Query(sort: \Photo.photoDate, order: .reverse) private var photos: [Photo]

    @Environment(AuthService.self) private var authService
    @Environment(AppNavigator.self) private var navigator
    @Environment(AddFlow.self) private var addFlow
    @Environment(ActivityService.self) private var activityService
    @Environment(SyncService.self) private var syncService
    @Environment(\.modelContext) private var modelContext

    @State private var dashboard = ActivityScreenState<GetDashboardResponseDTO>()
    @State private var memories = ActivityScreenState<GetMemoriesResponseDTO>()
    private let visit = MemoryVisit.shared
    @State private var dismissedVersion = 0
    /// Which ends of the family strip have people scrolled past them, so the strip can fade there.
    @State private var stripEdges = StripEdges()

    private let dismissals = NudgeDismissals()
    private static let recentDays = 14

    private var today: String { WhenEntry.localDateString(Date()) }

    /// Whether the dashboard in hand answers for today.
    private var current: GetDashboardResponseDTO? {
        guard let value = dashboard.value, value.today == today else { return nil }
        return value
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if dashboard.isShowingCached, !dashboard.isLoading, dashboard.value != nil {
                    ActivityStaleNote(fetchedAt: dashboard.fetchedAt)
                }

                lead

                if let current {
                    nudges(timely(current))
                    inSeason(current)
                }

                featuredMemory

                if let current {
                    onThisDay(current)
                }

                recent

                if let current {
                    chores(current)
                }
            }
            .padding(.vertical)
        }
        .navigationTitle(Copy.nav.home)
        .refreshable {
            async let dashboardReload: Void = dashboard.reload()
            async let memoriesReload: Void = memories.reload()
            _ = await (dashboardReload, memoriesReload)
        }
        .task {
            await dashboard.load(activityService.dashboard(today: today))
        }
        .task {
            await memories.load(activityService.memories(GetMemoriesRequestDTO(
                today: today, seed: visit.seed, seen: visit.seen, recentlyAdded: true, home: true
            )))
        }
        .onChange(of: syncService.familyChoiceVersion) {
            Task { await dashboard.invalidate() }
            Task { await memories.invalidate() }
        }
    }

    // MARK: - Memories

    private var memoryPeople: [Int: (name: String, birthday: Date?)] {
        var byId: [Int: (name: String, birthday: Date?)] = [:]
        for person in people {
            if let id = person.serverId { byId[id] = (person.name, person.isPregnancy ? nil : person.birthday) }
        }
        return byId
    }

    private var opener: MemoryOpener {
        MemoryOpener(context: modelContext, navigator: navigator)
    }

    @ViewBuilder
    private var featuredMemory: some View {
        let all = memories.value?.memories ?? []
        if let memory = visit.featured(all) {
            FeaturedMemoryView(
                memory: memory,
                people: memoryPeople,
                onOpen: { opener.open(memory) },
                onAnother: all.count > 1 ? { visit.advance(count: all.count) } : nil
            )
            .padding(.horizontal)
            .onAppear { visit.markSeen(memory.key) }
            .onChange(of: memory.key) { _, key in visit.markSeen(key) }
        }
    }

    /// Older records entered in the last two weeks, which Recent — by the day they happened — would bury. The featured memory is not repeated here.
    @ViewBuilder
    private var addedFromEarlier: some View {
        let featuredKey = visit.featured(memories.value?.memories ?? [])?.key
        let added = (memories.value?.recentlyAdded ?? []).filter { $0.key != featuredKey }
        if !added.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(Copy.memory.addedFromEarlier)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(added) { memory in
                    MemoryTileView(memory: memory, people: memoryPeople) { opener.open(memory) }
                }
            }
            .padding(.top, 8)
        }
    }

    // MARK: - Family strip

    @ViewBuilder
    private var lead: some View {
        switch HomeStrip.lead(people: people, canChoosePeople: dashboard.value?.canChoosePeople ?? false) {
        case .people(let hasMore):
            familyStrip(hasMore: hasMore)
        case .choosePeople:
            NavigationLink(value: AppRoute.people) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Copy.home.choosePeople)
                            .font(.headline)
                        Text(Copy.home.choosePeopleNote)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "person.2")
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
        case .moreFamily:
            NavigationLink(Copy.home.moreFamily, value: AppRoute.people)
                .padding(.horizontal)
        }
    }

    private func familyStrip(hasMore: Bool) -> some View {
        let immediate = people.filter { !$0.isExtended }
        let ordered = immediate.filter(\.isPregnancy) + FamilyGroups.chipOrder(
            people: immediate,
            relations: relations.map(\.edge),
            ownFamilyId: authService.currentUser?.familyId
        )
        let names = FamilyGroups.chipLabels(ordered)
        let ownFamilyId = authService.currentUser?.familyId
        let familyOf = { (person: Person) in person.familyRemoteId ?? ownFamilyId ?? 0 }
        // Only a strip spanning several families labels them, at the first person of each.
        let labelsFamilies = Set(ordered.map(familyOf)).count > 1
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, person in
                    if labelsFamilies && (index == 0 || familyOf(ordered[index - 1]) != familyOf(person)) {
                        Text(familyName(familyOf(person)))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: 72, alignment: .leading)
                            .padding(.top, 20)
                            .accessibilityAddTraits(.isHeader)
                    }
                    NavigationLink(value: AppRoute.person(person.id)) {
                        stripPerson(person, name: names[person.id] ?? person.name)
                    }
                    .buttonStyle(.plain)
                }
                if authService.access.canContributeAnywhere {
                    Button {
                        addFlow.open(.person)
                    } label: {
                        stripAction(Copy.home.addPerson, systemImage: "plus")
                    }
                    .buttonStyle(.plain)
                }
                if hasMore {
                    NavigationLink(value: AppRoute.people) {
                        stripAction(Copy.home.moreFamily, systemImage: "person.2")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
        .onScrollGeometryChange(for: StripEdges.self) { geometry in
            StripEdges(
                before: geometry.contentOffset.x > 4,
                after: geometry.contentOffset.x + geometry.containerSize.width < geometry.contentSize.width - 4
            )
        } action: { _, edges in
            stripEdges = edges
        }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: stripEdges.before ? Self.stripFade : 0)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: stripEdges.after ? Self.stripFade : 0)
            }
        }
        .animation(.easeOut(duration: 0.15), value: stripEdges)
    }

    private static let stripFade: CGFloat = 40

    private func familyName(_ familyId: Int) -> String {
        let name = dashboard.value?.families.first { $0.id == familyId }?.name
            ?? authService.families.first { $0.id == familyId }?.name
            ?? ""
        return name.isEmpty ? "Family" : name
    }

    private func stripAction(_ title: String, systemImage: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(width: 56, height: 56)
                .background(Color(.secondarySystemBackground), in: Circle())
            Text(title)
                .font(.caption)
                .multilineTextAlignment(.center)
                .frame(width: 72)
        }
        .contentShape(Rectangle())
    }

    private func stripPerson(_ person: Person, name: String) -> some View {
        let age: String = person.birthday.map { birthday in
            person.isPregnancy
                ? FamilyStrip.dueSummary(dueDate: birthday, today: Date().localRecordDay())
                : FamilyStrip.compactAge(birthday: birthday, today: Date().localRecordDay())
        } ?? ""
        return VStack(spacing: 4) {
            PersonAvatarView(person: person, size: 56)
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(age)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 72)
        // The whole label is tappable, bounded to this person's strip cell.
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(age.isEmpty ? person.name : "\(person.name), \(age)")
    }

    // MARK: - Nudges

    /// Birthdays stay at the top; the rest are chores and wait at the bottom, as on the web.
    private static let timelyKinds: Set<String> = ["birthday"]

    private func timely(_ dashboard: GetDashboardResponseDTO) -> [DashboardNudgeDTO] {
        let _ = dismissedVersion
        return dismissals.visible(dashboard.nudges.filter { Self.timelyKinds.contains($0.kind) }, limit: .max)
    }

    @ViewBuilder
    private func chores(_ dashboard: GetDashboardResponseDTO) -> some View {
        let _ = dismissedVersion
        let shown = dismissals.visible(dashboard.nudges.filter { !Self.timelyKinds.contains($0.kind) })
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(Copy.home.whenYouHaveAMinute)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                nudges(shown, prominent: false)
            }
        }
    }

    @ViewBuilder
    private func nudges(_ shown: [DashboardNudgeDTO], prominent: Bool = true) -> some View {
        if !shown.isEmpty {
            VStack(spacing: 8) {
                ForEach(shown) { nudge in
                    HStack {
                        Button {
                            act(on: nudge)
                        } label: {
                            Text(nudge.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button {
                            dismissals.dismiss(nudge.key)
                            dismissedVersion += 1
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption)
                        }
                        .accessibilityLabel(Copy.home.dismiss)
                    }
                    .padding(12)
                    .background(
                        prominent ? Color.accentColor.opacity(0.1) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                    .overlay {
                        if !prominent {
                            RoundedRectangle(cornerRadius: 10).strokeBorder(Color(.separator))
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    /// Where a nudge leads: a measurement for the person, their page, face review, or an interview to start or pick up.
    private func act(on nudge: DashboardNudgeDTO) {
        let person = people.first { $0.serverId == nudge.personId }
        switch nudge.kind {
        case "measure":
            addFlow.open(.measurement(personId: person?.id))
        case "faces":
            navigator.push(.faces)
        case "interview" where nudge.personId > 0:
            navigator.push(.interviewSetup(personId: nudge.personId))
        case "interview-continue" where nudge.interviewId > 0:
            navigator.push(.interviewAsk(id: nudge.interviewId))
        default:
            if let person { navigator.push(.person(person.id)) }
        }
    }

    // MARK: - In season

    @ViewBuilder
    private func inSeason(_ dashboard: GetDashboardResponseDTO) -> some View {
        if !dashboard.seasons.isEmpty {
            section(Copy.home.inSeason) {
                ForEach(dashboard.seasons) { season in
                    VStack(alignment: .leading, spacing: 6) {
                        NavigationLink {
                            SeasonView(seasonId: season.season.id, seasonName: season.season.name)
                        } label: {
                            Text("🏆 \(season.activityName) · \(season.season.name)")
                                .font(.subheadline.weight(.semibold))
                        }
                        if let event = season.event {
                            Button {
                                navigator.push(.event(id: event.id, name: event.name))
                            } label: {
                                Text("\(Copy.home.eventTiming[season.eventTiming] ?? ""): \(event.name) · \(DaySummaries.dayLabel(event.startDate.recordDayKey, today: today))")
                                    .font(.subheadline)
                            }
                            if season.canContribute && season.canAddResults {
                                HStack {
                                    Button(Copy.home.addPhotos) {
                                        navigator.push(.event(id: event.id, name: event.name))
                                    }
                                    .buttonStyle(.bordered)
                                    Button(Copy.home.addResults) {
                                        navigator.push(.event(id: event.id, name: event.name))
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                                .font(.subheadline)
                            } else {
                                Button(Copy.home.viewEvent) {
                                    navigator.push(.event(id: event.id, name: event.name))
                                }
                                .buttonStyle(.bordered)
                                .font(.subheadline)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    // MARK: - On this day

    @ViewBuilder
    private func onThisDay(_ dashboard: GetDashboardResponseDTO) -> some View {
        if !dashboard.onThisDay.isEmpty {
            let byServerId = people.byServerId()
            let names = byServerId.mapValues(\.name.firstName)
            let birthdays = byServerId.compactMapValues(\.birthday)
            let photosById = photos.byServerId()
            section(Copy.home.onThisDay) {
                ForEach(dashboard.onThisDay) { year in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Copy.home.yearsAgo(year.yearsAgo))
                            .font(.subheadline.weight(.semibold))
                        if !year.photos.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(year.photos, id: \.id) { image in
                                        onThisDayPhoto(image.id, local: photosById[image.id])
                                    }
                                }
                            }
                        }
                        let folded = Interviews.fold(year.milestones)
                        ForEach(folded.groups) { answers in
                            let personId = answers.answers.first?.personId ?? 0
                            InterviewCardView(model: InterviewCardModel(
                                answers: answers,
                                personName: names[personId],
                                birthday: birthdays[personId],
                                interview: year.interviews.first { $0.id == answers.interviewId }
                            ))
                        }
                        ForEach(folded.loose, id: \.id) { milestone in
                            let category = MilestoneCategory(rawValue: milestone.category) ?? .other
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: category.icon)
                                    .foregroundStyle(category.color)
                                Text(names[milestone.personId] ?? "").fontWeight(.semibold)
                                    + Text(" \(milestone.displayText)")
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func onThisDayPhoto(_ remoteId: Int, local photo: Photo?) -> some View {
        let thumb = RemotePhotoView(remoteId: remoteId, size: .thumb)
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        if let photo {
            NavigationLink(value: PhotoRoute(id: photo.id)) { thumb }
                .accessibilityLabel("View photo")
        } else {
            thumb
        }
    }

    // MARK: - Recent

    /// The last two weeks, from the store: what was just added shows here before it has synced.
    private var recent: some View {
        let from = recentFrom
        let home = HomeRecords(milestones: milestones)
        let records = DayRecords(
            photos: photos.filter { $0.photoDate.recordDayKey >= from && home.includes($0) },
            growth: growth.filter { $0.date.recordDayKey >= from && home.includes($0.person) },
            milestones: milestones.filter { $0.date.recordDayKey >= from && home.includes($0.person) }
        )
        let days = DaySummaries.summarize(records, people: people.filter { !$0.isExtended }, range: .init(from: from, to: today))
        return section(Copy.home.recent, trailing: {
            NavigationLink(value: AppRoute.history) {
                Text(Copy.home.seeAll).font(.subheadline)
            }
        }) {
            if !days.isEmpty {
                DaySummaryList(days: days, today: today)
            }
            if days.isEmpty && (memories.value?.recentlyAdded ?? []).isEmpty {
                Text(Copy.home.nothingRecent)
                    .foregroundStyle(.secondary)
            }
            addedFromEarlier
        }
    }

    /// The dashboard's own window when it has one for today, else the same 14 days counted here.
    private var recentFrom: String {
        if let current, !current.recent.from.isEmpty { return current.recent.from }
        let start = Calendar.current.date(byAdding: .day, value: -(Self.recentDays - 1), to: Date()) ?? Date()
        return WhenEntry.localDateString(start)
    }

    // MARK: - Layout

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        section(title, trailing: { EmptyView() }, content: content)
    }

    private func section<Trailing: View, Content: View>(
        _ title: String,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.title3.weight(.bold))
                Spacer()
                trailing()
            }
            content()
        }
        .padding(.horizontal)
    }
}

/// Whether the family strip has people past its leading and trailing edges.
nonisolated struct StripEdges: Equatable, Sendable {
    var before = false
    var after = false
}
