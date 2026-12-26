import SwiftUI
import SwiftData

struct CompetitionView: View {
    let eventId: Int
    let eventName: String

    @Environment(ActivityService.self) private var service
    @Environment(AuthService.self) private var authService
    @Environment(SyncService.self) private var syncService
    @Query private var people: [Person]

    private let store = ActivityLocalStore.shared
    private let outbox = ActivityOutboxSender.shared

    @State private var state = ActivityScreenState<GetEventDetailResponseDTO>()
    @State private var seasonState = ActivityScreenState<GetSeasonOverviewResponseDTO>()

    /// One sheet slot rather than several `.sheet` modifiers: SwiftUI presents one sheet per view, and several `isPresented` bindings on the same node race each other.
    private enum AppearanceSheet: Identifiable {
        /// A new performance, of this routine when one is given.
        case record(entryId: Int?, local: PerformanceEditorView.LocalSave?)
        case performance(AppearanceDetailDTO, local: PerformanceEditorView.LocalSave?)
        case editEvent
        case eventPhotos
        case share

        var id: String {
            switch self {
            case .record(let entryId, _): return "record-\(entryId ?? 0)"
            case .performance(let detail, _): return "performance-\(detail.id)"
            case .editEvent: return "event"
            case .eventPhotos: return "event-photos"
            case .share: return "share"
            }
        }
    }

    @State private var sheet: AppearanceSheet?
    @State private var resolveError: String?

    @Environment(\.dismiss) private var dismiss

    private var labels: ActivityLabels {
        let labels = ActivityLabels.forKind(state.value?.season.kind ?? ActivityKind.generic)
        return state.value?.event.noncompetitive == true ? labels.forPerformanceEvent() : labels
    }

    private var canWrite: Bool { seasonState.value != nil }

    private var userId: Int? { authService.currentUser?.id }

    /// Results are saved on this phone first, and sent later, once the server is known to take queued results and the store is on disk. Otherwise every save waits for the server, as before.
    private var savesLocally: Bool {
        store.isDurable && userId != nil && outbox.capability.isSupported
    }

    /// The performances to draw: the phone's own copy when saving locally, the read's otherwise.
    private func localRows(_ response: GetEventDetailResponseDTO) -> [LocalPerformanceRow]? {
        guard savesLocally, let userId else { return nil }
        _ = store.changeCount
        return LocalCompetition.rows(
            store: store,
            eventId: eventId,
            userId: userId,
            event: response.event,
            entries: seasonState.value?.entries.map(\.entry) ?? [],
            serverAppearances: response.appearances
        )
    }

    /// A view-only member of the event's family sees it with no actions, as on the web.
    private var editable: Bool {
        guard let event = state.value?.event else { return false }
        return authService.access.canContribute(event.familyId)
    }

    var body: some View {
        ActivityScreen(state: state, read: { service.eventDetail(eventId: eventId) }, showsUnsyncedNote: !savesLocally) { response in
            content(response)
        }
        .navigationTitle(state.value?.event.name ?? eventName)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: state.value?.season.id) {
            guard let seasonId = state.value?.season.id else { return }
            await seasonState.load(service.seasonOverview(seasonId: seasonId))
        }
        .task(id: state.fetchedAt) {
            guard store.isDurable, let user = authService.currentUser, let response = state.value else { return }
            let readStartedAt = state.readStartedAt ?? .distantPast
            if !state.isShowingCached {
                _ = await outbox.checkSupport(username: user.email)
            }
            guard !Task.isCancelled, savesLocally, userId == user.id else { return }
            try? store.mergeServerPerformances(
                response.appearances, eventId: eventId, userId: user.id, readStartedAt: readStartedAt
            )
        }
        // The page already loads and caches the event and season. Cache the vocabulary too
        // so it is available in the editor even if it is first opened without a connection.
        .task(id: vocabularyToCache) {
            guard let activityId = vocabularyToCache else { return }
            _ = try? await service.vocabulary(activityId: activityId).live()
        }
        .toolbar {
            if let response = state.value, !shownAppearances(response).isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sheet = .share
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Copy.share.action)
                }
            }
            if editable {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            sheet = .record(entryId: nil, local: localSave(for: nil))
                        } label: {
                            Label("Add \(labels.appearance)", systemImage: "plus")
                        }
                        .disabled(!canWrite)

                        Button {
                            sheet = .eventPhotos
                        } label: {
                            Label("\(labels.event) Photos", systemImage: "photo.on.rectangle")
                        }
                        Button {
                            sheet = .editEvent
                        } label: {
                            Label("Edit \(labels.event)", systemImage: "pencil")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("\(labels.event) actions")
                }
            }
        }
        .sheet(item: $sheet) { presented in
            switch presented {
            case .record(let entryId, let local):
                performanceEditor(existing: nil, entryId: entryId, local: local)
            case .performance(let detail, let local):
                performanceEditor(existing: detail, entryId: nil, local: local)
            case .editEvent:
                if let response = state.value {
                    CompetitionEditorView(
                        seasonId: response.season.id,
                        existing: response.event,
                        labels: labels,
                        hostSuggestions: [],
                        onSaved: { await state.reload() },
                        onDeleted: { dismiss() }
                    )
                }
            case .share:
                if let response = state.value {
                    CompetitionShareSheet(
                        event: response.event,
                        seasonName: response.season.name,
                        routines: cards(shownAppearances(response)),
                        rosters: Dictionary(
                            (seasonState.value?.entries ?? []).map { ($0.entry.id, $0.personIds) },
                            uniquingKeysWith: { first, _ in first }
                        ),
                        roles: Dictionary(
                            (seasonState.value?.entries ?? []).compactMap { entry in
                                entry.roles.map { (entry.entry.id, $0) }
                            },
                            uniquingKeysWith: { first, _ in first }
                        ),
                        people: ActivityPeople(people),
                        labels: labels,
                        mayBeIncomplete: state.isShowingCached && !savesLocally,
                        recapLink: editable ? recapLinkContext(response) : nil,
                        media: CompetitionShare.MediaSource(response)
                    )
                }
            case .eventPhotos:
                if let response = state.value {
                    ActivityPhotoPickerView(
                        attachedPhotoIds: response.photoIds,
                        subject: labels.event.lowercased(),
                        save: { photoIds in
                            _ = try await service.setEventPhotos(eventId: response.event.id, photoIds: photoIds)
                        },
                        onSaved: { await state.reload() }
                    )
                }
            }
        }
    }

    private func shownAppearances(_ response: GetEventDetailResponseDTO) -> [AppearanceDetailDTO] {
        localRows(response)?.map(\.detail) ?? response.appearances
    }

    /// A recap link publishes what the server holds, so it waits for a live read and for every result on this phone to sync. The revisions are the server's, which it checks each performance against.
    private func recapLinkContext(_ response: GetEventDetailResponseDTO) -> RecapLinkContext {
        let unsynced = localRows(response)?.contains { $0.syncState != .synced } ?? false
        return RecapLinkContext(
            eventId: response.event.id,
            revisions: Dictionary(
                response.appearances.map { ($0.id, $0.appearance.revision) },
                uniquingKeysWith: { first, _ in first }
            ),
            blocker: state.isShowingCached
                ? Copy.share.recapLink.offline
                : unsynced ? Copy.share.recapLink.waitingForSync : nil
        )
    }

    private var vocabularyToCache: Int? {
        guard savesLocally, !state.isShowingCached else { return nil }
        return seasonState.value?.activity.id
    }

    private func performanceEditor(
        existing: AppearanceDetailDTO?, entryId: Int?, local: PerformanceEditorView.LocalSave?
    ) -> some View {
        PerformanceEditorView(
            eventId: eventId,
            existing: existing,
            entryId: entryId,
            entries: seasonState.value?.entries ?? [],
            activityId: seasonState.value?.activity.id,
            activityKind: state.value?.season.kind ?? ActivityKind.generic,
            noncompetitive: state.value?.event.noncompetitive == true,
            labels: labels,
            local: local,
            onChange: { change in
                let entries = seasonState.value?.entries.map(\.entry) ?? []
                state.apply { EventPerformances.applying(change, to: $0, entries: entries) }
                // The editor closes on the save's own response; this read only confirms it, and nothing waits on it.
                Task { await state.reload() }
            }
        )
    }

    /// The editor's local save for `existing` (or a new performance), when saving locally. A sync pass is asked for after each commit; nothing waits on it.
    private func localSave(for row: LocalPerformanceRow?) -> PerformanceEditorView.LocalSave? {
        guard savesLocally, let userId, let response = state.value else { return nil }
        let scope = ActivityScope(userId: userId, familyId: response.event.familyId)
        let eventId = self.eventId
        let store = self.store
        let syncService = self.syncService
        let expectedRevision: @MainActor () throws -> Int? = {
            guard let row else { return nil }
            if row.syncState == .synced { return row.serverRevision }
            return try store.revisionForPendingEdit(row.localId, openingSnapshot: row.snapshot)
        }
        return PerformanceEditorView.LocalSave(
            snapshot: row?.snapshot,
            save: { snapshot, entryId in
                try store.save(
                    snapshot, localId: row?.localId, scope: scope, eventId: eventId, entryId: entryId,
                    expectedRevision: expectedRevision()
                )
                Task { await syncService.processQueue() }
            },
            delete: row.map { row in
                { @MainActor in
                    try store.delete(row.localId, userId: userId, expectedRevision: expectedRevision())
                    Task { await syncService.processQueue() }
                }
            }
        )
    }

    private func edit(_ detail: AppearanceDetailDTO) {
        if let response = state.value,
           let row = localRows(response)?.first(where: { $0.detail.id == detail.id }) {
            sheet = .performance(row.detail, local: localSave(for: row))
        } else if !savesLocally {
            sheet = .performance(detail, local: nil)
        }
    }

    private static func rowsById(_ rows: [LocalPerformanceRow]?) -> [Int: LocalPerformanceRow] {
        var byId: [Int: LocalPerformanceRow] = [:]
        for row in rows ?? [] { byId[row.detail.id] = row }
        return byId
    }

    /// Keep mine / try again, or take the website's copy / discard, for a performance whose sync is stuck.
    private func resolve(_ row: LocalPerformanceRow, keepingMine: Bool) {
        guard let userId else { return }
        do {
            if keepingMine {
                try store.resend(row.localId, userId: userId)
            } else {
                try store.discardChanges(row.localId, userId: userId)
            }
            resolveError = nil
        } catch {
            resolveError = error.localizedDescription
        }
        Task {
            await syncService.processQueue()
            await state.reload()
        }
    }

    @ViewBuilder
    private func content(_ response: GetEventDetailResponseDTO) -> some View {
        // The season summary carries the activity's kind; without it the screen renders "Event", the one word the label map exists to avoid.
        let baseLabels = ActivityLabels.forKind(response.season.kind)
        let noncompetitive = response.event.noncompetitive == true
        let labels = noncompetitive ? baseLabels.forPerformanceEvent() : baseLabels
        let people = ActivityPeople(self.people)
        let rows = localRows(response)
        let appearances = rows?.map(\.detail) ?? response.appearances
        let localById = Self.rowsById(rows)

        VStack(spacing: 16) {
            header(response, labels: labels)

            if let resolveError {
                Text(resolveError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !response.appearances.isEmpty {
                EventHighlightsSection(
                    eventId: eventId, eventWord: labels.event,
                    editable: editable, refreshedAt: state.fetchedAt
                )
            }

            ForEach(cards(appearances)) { card in
                routineCard(card, labels: labels, noncompetitive: noncompetitive, people: people, localById: localById)
            }

            if appearances.isEmpty && (!editable || cards(appearances).isEmpty) {
                Text("No \(labels.appearancePlural.lowercased()) recorded yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal)
    }

    private func cards(_ appearances: [AppearanceDetailDTO]) -> [CompetitionRoutine] {
        CompetitionRoutine.list(entries: seasonState.value?.entries.map(\.entry) ?? [], appearances: appearances)
    }

    @ViewBuilder
    private func routineCard(
        _ card: CompetitionRoutine, labels: ActivityLabels, noncompetitive: Bool,
        people: ActivityPeople, localById: [Int: LocalPerformanceRow]
    ) -> some View {
        if card.appearances.isEmpty {
            if editable {
                Button {
                    sheet = .record(entryId: card.entryId, local: localSave(for: nil))
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.name)
                                .font(.headline)
                            Text("Not recorded yet")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Label(noncompetitive ? "Add performance" : "Record results", systemImage: "plus.circle")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                            .foregroundStyle(.secondary)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } else {
            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    // An entry's rounds stay together, under how its run went.
                    let summary = card.appearances.count > 1 ? Matchups.runSummary(card.appearances.map { Matchup($0.appearance) }) : ""
                    if !summary.isEmpty {
                        Text(summary)
                            .font(.subheadline.weight(.semibold))
                    }
                    ForEach(card.appearances) { detail in
                        appearanceRow(detail, people: people, local: localById[detail.id])
                        if detail.id != card.appearances.last?.id {
                            Divider()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
        }
    }

    private func appearanceRow(_ detail: AppearanceDetailDTO, people: ActivityPeople, local: LocalPerformanceRow?) -> some View {
        let syncState = local?.syncState ?? .synced
        return VStack(alignment: .leading, spacing: 8) {
            if let label = syncState.label {
                HStack(spacing: 8) {
                    Label(label, systemImage: syncState.systemImage)
                        .font(.caption)
                        .foregroundStyle(syncState.needsAttention ? Color.orange : Color.secondary)
                    if let local, syncState.needsAttention, editable {
                        Spacer(minLength: 0)
                        Menu("Fix") {
                            Button(syncState == .needsReview ? "Keep mine" : "Try again") {
                                resolve(local, keepingMine: true)
                            }
                            Button(syncState == .needsReview ? "Use the website's" : "Discard my changes", role: .destructive) {
                                resolve(local, keepingMine: false)
                            }
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            }
            HStack(alignment: .top, spacing: 8) {
                NavigationLink {
                    RoutineView(entryId: detail.entry.id, entryName: detail.entry.name)
                } label: {
                    AppearanceDetailRow(
                        detail: detail,
                        people: people,
                        title: .entry,
                        showsChevron: true,
                        showsPhotos: false
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if editable {
                    Button {
                        edit(detail)
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit \(labels.appearance.lowercased()) for \(detail.entry.name)")
                }
            }

            ActivityPhotoStrip(photoIds: detail.photoIds)
        }
    }

    private func header(_ response: GetEventDetailResponseDTO, labels: ActivityLabels) -> some View {
        GroupBox(response.season.name) {
            VStack(alignment: .leading, spacing: 6) {
                if !response.event.host.isEmpty {
                    Label(response.event.host, systemImage: "building.2")
                        .font(.subheadline)
                }
                if !response.event.location.isEmpty {
                    Label(response.event.location, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                }
                if let dates = ActivityDateText.range(from: response.event.startDate, to: response.event.endDate) {
                    Label(dates, systemImage: "calendar")
                        .font(.subheadline)
                }
                if !response.event.notes.isEmpty {
                    Text(response.event.notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ActivityPhotoStrip(photoIds: response.photoIds)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }
}
