import Foundation
import OSLog

nonisolated struct ActivityRead<Value: Sendable>: Sendable {
    let cached: @Sendable () async -> ActivitySnapshot<Value>?
    let live: @Sendable () async throws -> Value
}

/// Online-first with a snapshot cache, deliberately outside SwiftData and `SyncQueue`: the joins are already done server-side, every write is a whole-set replace with cross-record validation the device cannot predict, and there is no delta protocol to reconcile a queued write against.
@Observable
@MainActor
final class ActivityService {

    private let apiClient: APIClient
    private let cache: ActivitySnapshotCache

    init(apiClient: APIClient = .shared, cache: ActivitySnapshotCache = .shared) {
        self.apiClient = apiClient
        self.cache = cache
    }

    // MARK: - Reads

    /// Every activity appearance, for History's event cards. Appearances are not in SwiftData and are not added to the sync pull; this is fetched on its own and cached next to the activity snapshots, so History still shows events offline.
    /// Milestones and photos are skipped; the growth data the proc always returns is ignored, since the store already holds it.
    func timelineAppearances() -> ActivityRead<GetFamilyTimelineResponseDTO> {
        read(
            .getFamilyTimeline,
            payload: GetFamilyTimelineRequestDTO(skipMilestones: true, skipPhotos: true, includeActivities: true),
            key: ActivitySnapshotKey(.getFamilyTimeline)
        )
    }

    /// Home. Cached like every activity read: the last good dashboard shows at once, marked stale when offline, and is replaced when a fetch lands.
    func dashboard(today: String) -> ActivityRead<GetDashboardResponseDTO> {
        read(
            .getDashboard,
            payload: TodayRequestDTO(today: today),
            key: ActivitySnapshotKey(.getDashboard)
        )
    }

    /// Memories to resurface. The last good answer is cached per person, so Home and a profile still have something to show offline; a fresh answer for this visit's seed replaces it.
    func memories(_ request: GetMemoriesRequestDTO) -> ActivityRead<GetMemoriesResponseDTO> {
        read(
            .getMemories,
            payload: request,
            key: request.home
                ? .homeMemories
                : ActivitySnapshotKey(.getMemories, request.personId, request.kinds.isEmpty ? 0 : 1)
        )
    }

    /// Events whose results can be entered now, for the add sheet's Result rows. `today` is the device's day.
    func openEvents(today: String) -> ActivityRead<ListOpenEventsResponseDTO> {
        read(
            .listOpenEvents,
            payload: TodayRequestDTO(today: today),
            key: ActivitySnapshotKey(.listOpenEvents)
        )
    }

    func activities(familyId: Int = 0) -> ActivityRead<ListActivitiesResponseDTO> {
        read(
            .listActivities,
            payload: ListActivitiesRequestDTO(familyId: familyId),
            key: ActivitySnapshotKey(.listActivities, familyId)
        )
    }

    func activitiesHome(familyId: Int = 0) -> ActivityRead<GetActivitiesHomeResponseDTO> {
        read(
            .getActivitiesHome,
            payload: ListActivitiesRequestDTO(familyId: familyId),
            key: ActivitySnapshotKey(.getActivitiesHome, familyId)
        )
    }

    func seasonOverview(seasonId: Int) -> ActivityRead<GetSeasonOverviewResponseDTO> {
        read(
            .getSeasonOverview,
            payload: GetSeasonOverviewRequestDTO(seasonId: seasonId),
            key: ActivitySnapshotKey(.getSeasonOverview, seasonId)
        )
    }

    func eventDetail(eventId: Int) -> ActivityRead<GetEventDetailResponseDTO> {
        read(
            .getEventDetail,
            payload: GetEventDetailRequestDTO(eventId: eventId),
            key: ActivitySnapshotKey(.getEventDetail, eventId)
        )
    }

    func entryHistory(entryId: Int) -> ActivityRead<GetEntryHistoryResponseDTO> {
        read(
            .getEntryHistory,
            payload: GetEntryHistoryRequestDTO(entryId: entryId),
            key: ActivitySnapshotKey(.getEntryHistory, entryId)
        )
    }

    func personSeason(personId: Int, seasonId: Int = 0) -> ActivityRead<GetPersonSeasonResponseDTO> {
        read(
            .getPersonSeason,
            payload: GetPersonSeasonRequestDTO(personId: personId, seasonId: seasonId),
            key: ActivitySnapshotKey(.getPersonSeason, personId, seasonId)
        )
    }

    func vocabulary(activityId: Int) -> ActivityRead<ListActivityVocabularyResponseDTO> {
        read(
            .listActivityVocabulary,
            payload: ListActivityVocabularyRequestDTO(activityId: activityId),
            key: ActivitySnapshotKey(.listActivityVocabulary, activityId)
        )
    }

    // MARK: - Writes
    // Online only, never queued: the server's cross-record refusals cannot be predicted on-device, and a queued write replayed hours later would report a success that never happened. None of these touch the snapshot cache.
    // Text is clamped here rather than at each call site — over-length text is silently truncated on write, not refused.

    func deleteAppearance(id: Int) async throws {
        let _: ActivityDeleteResponseDTO = try await apiClient.callRPC(
            .deleteAppearance,
            payload: AppearanceIdRequestDTO(id: id)
        )
    }

    /// Uploads a photo straight away, for attaching to a performance or a competition: those writes are online-only and name server ids, so a queued upload would leave nothing to attach yet. Tagged to nobody; the photo's own page can tag it.
    func uploadPhoto(_ data: Data, captureDate: Date?) async throws -> Int {
        let image = try await PhotoSyncService(apiClient: apiClient).uploadPhoto(
            imageData: data,
            title: "",
            description: "",
            photoDate: (captureDate ?? Date()).localWallClock(),
            personIds: []
        )
        return image.id
    }

    /// A whole performance in one call: creates it when `id` is 0, and replaces its results and photos either way. The matchup is always sent, so emptying it clears it; on create an empty one is left out.
    func saveAppearance(
        id: Int,
        eventId: Int,
        entryId: Int,
        occurredAt: Date?,
        notes: String,
        matchup: Matchup,
        results: [ResultInputDTO],
        photoIds: [Int]
    ) async throws -> AppearanceViewDTO {
        let response: AppearanceResponseDTO = try await apiClient.callRPC(
            .saveAppearance,
            payload: SaveAppearanceRequestDTO(
                id: id,
                eventId: eventId,
                entryId: entryId,
                occurredAt: ServerDateFormat.requestString(occurredAt),
                notes: ActivityFieldLimit.notes.clamp(notes),
                matchup: id == 0 && !matchup.isRecorded ? nil : matchup.input,
                results: results,
                photoIds: photoIds
            )
        )
        return response.appearance
    }

    // MARK: - Structure writes

    func createActivity(familyId: Int = 0, name: String, kind: String) async throws -> ActivityDTO {
        let response: ActivityRecordResponseDTO = try await apiClient.callRPC(
            .createActivity,
            payload: CreateActivityRequestDTO(
                familyId: familyId,
                name: ActivityFieldLimit.name.clamp(name),
                kind: kind
            )
        )
        return response.activity
    }

    func updateActivity(id: Int, name: String, kind: String) async throws -> ActivityDTO {
        let response: ActivityRecordResponseDTO = try await apiClient.callRPC(
            .updateActivity,
            payload: UpdateActivityRequestDTO(
                id: id,
                name: ActivityFieldLimit.name.clamp(name),
                kind: kind
            )
        )
        return response.activity
    }

    func deleteActivity(id: Int) async throws {
        let _: ActivityDeleteResponseDTO = try await apiClient.callRPC(
            .deleteActivity,
            payload: ActivityRecordIdRequestDTO(id: id)
        )
    }

    func createSeason(
        activityId: Int,
        name: String,
        startDate: Date?,
        endDate: Date?,
        notes: String
    ) async throws -> SeasonDTO {
        let response: SeasonResponseDTO = try await apiClient.callRPC(
            .createSeason,
            payload: CreateSeasonRequestDTO(
                activityId: activityId,
                name: ActivityFieldLimit.name.clamp(name),
                startDate: ServerDateFormat.requestString(startDate),
                endDate: ServerDateFormat.requestString(endDate),
                notes: ActivityFieldLimit.notes.clamp(notes)
            )
        )
        return response.season
    }

    /// Both dates are always sent: omitting one clears it rather than leaving it alone.
    func updateSeason(
        id: Int,
        name: String,
        startDate: Date?,
        endDate: Date?,
        notes: String
    ) async throws -> SeasonDTO {
        let response: SeasonResponseDTO = try await apiClient.callRPC(
            .updateSeason,
            payload: UpdateSeasonRequestDTO(
                id: id,
                name: ActivityFieldLimit.name.clamp(name),
                startDate: ServerDateFormat.requestString(startDate),
                endDate: ServerDateFormat.requestString(endDate),
                notes: ActivityFieldLimit.notes.clamp(notes)
            )
        )
        return response.season
    }

    func deleteSeason(id: Int) async throws {
        let _: ActivityDeleteResponseDTO = try await apiClient.callRPC(
            .deleteSeason,
            payload: ActivityRecordIdRequestDTO(id: id)
        )
    }

    func createEvent(
        seasonId: Int,
        name: String,
        host: String,
        location: String,
        startDate: Date?,
        endDate: Date?,
        notes: String,
        noncompetitive: Bool? = nil
    ) async throws -> ActivityEventDTO {
        let response: ActivityEventResponseDTO = try await apiClient.callRPC(
            .createEvent,
            payload: CreateActivityEventRequestDTO(
                seasonId: seasonId,
                name: ActivityFieldLimit.name.clamp(name),
                host: ActivityFieldLimit.label.clamp(host),
                location: ActivityFieldLimit.name.clamp(location),
                startDate: ServerDateFormat.requestString(startDate),
                endDate: ServerDateFormat.requestString(endDate),
                notes: ActivityFieldLimit.notes.clamp(notes),
                noncompetitive: noncompetitive
            )
        )
        return response.event
    }

    func updateEvent(
        id: Int,
        name: String,
        host: String,
        location: String,
        startDate: Date?,
        endDate: Date?,
        notes: String,
        noncompetitive: Bool? = nil
    ) async throws -> ActivityEventDTO {
        let response: ActivityEventResponseDTO = try await apiClient.callRPC(
            .updateEvent,
            payload: UpdateActivityEventRequestDTO(
                id: id,
                name: ActivityFieldLimit.name.clamp(name),
                host: ActivityFieldLimit.label.clamp(host),
                location: ActivityFieldLimit.name.clamp(location),
                startDate: ServerDateFormat.requestString(startDate),
                endDate: ServerDateFormat.requestString(endDate),
                notes: ActivityFieldLimit.notes.clamp(notes),
                noncompetitive: noncompetitive
            )
        )
        return response.event
    }

    func deleteEvent(id: Int) async throws {
        let _: ActivityDeleteResponseDTO = try await apiClient.callRPC(
            .deleteEvent,
            payload: ActivityRecordIdRequestDTO(id: id)
        )
    }

    func createEntry(
        seasonId: Int,
        name: String,
        format: String,
        style: String,
        division: String,
        level: String,
        notes: String,
        personIds: [Int],
        roles: [Int: String]? = nil,
        productionRun: ProductionRunInputDTO? = nil
    ) async throws -> EntryViewDTO {
        let response: ActivityEntryResponseDTO = try await apiClient.callRPC(
            .createEntry,
            payload: CreateActivityEntryRequestDTO(
                seasonId: seasonId,
                name: ActivityFieldLimit.name.clamp(name),
                format: ActivityFieldLimit.label.clamp(format),
                style: ActivityFieldLimit.label.clamp(style),
                division: ActivityFieldLimit.label.clamp(division),
                level: ActivityFieldLimit.label.clamp(level),
                notes: ActivityFieldLimit.notes.clamp(notes),
                personIds: personIds,
                roles: roles,
                productionRun: productionRun
            )
        )
        return response.entry
    }

    func updateEntry(
        id: Int,
        name: String,
        format: String,
        style: String,
        division: String,
        level: String,
        notes: String,
        personIds: [Int]? = nil,
        roles: [Int: String]? = nil
    ) async throws -> EntryViewDTO {
        let response: ActivityEntryResponseDTO = try await apiClient.callRPC(
            .updateEntry,
            payload: UpdateActivityEntryRequestDTO(
                id: id,
                name: ActivityFieldLimit.name.clamp(name),
                format: ActivityFieldLimit.label.clamp(format),
                style: ActivityFieldLimit.label.clamp(style),
                division: ActivityFieldLimit.label.clamp(division),
                level: ActivityFieldLimit.label.clamp(level),
                notes: ActivityFieldLimit.notes.clamp(notes),
                personIds: personIds,
                roles: roles
            )
        )
        return response.entry
    }

    /// Replaces the whole roster. Every person must already be on the owning family's roster.
    func setEntryRoster(entryId: Int, personIds: [Int]) async throws -> EntryViewDTO {
        let response: ActivityEntryResponseDTO = try await apiClient.callRPC(
            .setEntryRoster,
            payload: SetEntryRosterRequestDTO(entryId: entryId, personIds: personIds)
        )
        return response.entry
    }

    func deleteEntry(id: Int) async throws {
        let _: ActivityDeleteResponseDTO = try await apiClient.callRPC(
            .deleteEntry,
            payload: ActivityRecordIdRequestDTO(id: id)
        )
    }

    func setEventPhotos(eventId: Int, photoIds: [Int]) async throws -> [Int] {
        let response: SetEventPhotosResponseDTO = try await apiClient.callRPC(
            .setEventPhotos,
            payload: SetEventPhotosRequestDTO(eventId: eventId, photoIds: photoIds)
        )
        return response.photoIds
    }

    // MARK: - Highlights and recap links (online only, never queued or cached)

    func eventHighlights(eventId: Int) async throws -> EventHighlightsDTO {
        try await apiClient.callRPC(.getEventHighlights, payload: EventHighlightsRequestDTO(eventId: eventId))
    }

    func setHighlights(eventId: Int, set: EventHighlightSetDTO, clipIds: [Int]) async throws -> EventHighlightSetDTO {
        let response: SetHighlightsResponseDTO = try await apiClient.callRPC(
            .setHighlights,
            payload: SetHighlightsRequestDTO(eventId: eventId, personId: set.personId, revision: set.revision, clipIds: clipIds)
        )
        return response.highlights
    }

    func createRecapLink(eventId: Int, expiresInDays: Int, recap: RecapInputDTO) async throws -> CreateRecapLinkResponseDTO {
        try await apiClient.callRPC(
            .createRecapLink,
            payload: CreateRecapLinkRequestDTO(eventId: eventId, expiresInDays: expiresInDays, recap: recap)
        )
    }

    func recapLinks(eventId: Int) async throws -> [RecapLinkDTO] {
        let response: ListRecapLinksResponseDTO = try await apiClient.callRPC(
            .listRecapLinks,
            payload: ListRecapLinksRequestDTO(eventId: eventId)
        )
        return response.links
    }

    func revokeRecapLink(id: Int) async throws {
        let _: ActivityDeleteResponseDTO = try await apiClient.callRPC(
            .revokeRecapLink,
            payload: RevokeRecapLinkRequestDTO(id: id)
        )
    }

    // MARK: - Internals

    private func read<Response: Decodable & Sendable, Request: Encodable & Sendable>(
        _ proc: RPCMethod,
        payload: Request,
        key: ActivitySnapshotKey
    ) -> ActivityRead<Response> {
        cache.read(proc, payload: payload, key: key, apiClient: apiClient)
    }
}

@Observable
@MainActor
final class ActivityScreenState<Value: Sendable> {

    private(set) var value: Value?
    private(set) var isLoading = false
    private(set) var isShowingCached = false
    private(set) var fetchedAt: Date?
    /// When the read behind `value` was sent — earlier than `fetchedAt`. What a merge into `ActivityLocalStore` compares against, since anything the phone heard after this the read may not include.
    private(set) var readStartedAt: Date?
    /// Set only when there is nothing at all to show; a failed refresh over a cached payload is reported by `isShowingCached`.
    private(set) var error: String?

    private var read: ActivityRead<Value>?
    /// Bumped by every `apply`, so a read that began before a local change cannot land on top of it.
    private var localChanges = 0

    /// Shows a write's own result at once, without waiting on a re-read; call `reload` after it to confirm. Does nothing before the first payload arrives.
    func apply(_ change: (Value) -> Value) {
        guard let value else { return }
        self.value = change(value)
        localChanges += 1
    }

    func load(_ read: ActivityRead<Value>) async {
        self.read = read
        await refresh(read, consultingCache: true)
    }

    func reload() async {
        guard let read else { return }
        await refresh(read, consultingCache: false)
    }

    /// Reads again because what the server would answer has changed. A read already out may predate that, so it is sent again when it lands.
    func invalidate() async {
        localChanges += 1
        await reload()
    }

    private func refresh(_ read: ActivityRead<Value>, consultingCache: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        if consultingCache, value == nil, let snapshot = await read.cached() {
            value = snapshot.value
            fetchedAt = snapshot.fetchedAt
            readStartedAt = snapshot.fetchedAt
            isShowingCached = true
        }

        // A `reload` asked for while this read is out returns at once (`isLoading` above), so a read that a local change overtook is sent again here rather than trusted: it may predate the write.
        while true {
            let changesAtStart = localChanges
            let started = Date()
            let live: Value
            do {
                live = try await read.live()
            } catch {
                AppLog.activities.error(
                    "Activities read failed: \(String(describing: error), privacy: .public)"
                )
                if value == nil {
                    self.error = error.localizedDescription
                } else {
                    isShowingCached = true
                }
                return
            }
            guard localChanges == changesAtStart else { continue }

            value = live
            readStartedAt = started
            fetchedAt = Date()
            isShowingCached = false
            error = nil
            return
        }
    }
}
