import Foundation

/// A routine's card on the results page: every routine in the season, recorded or not, then any routine the season no longer lists that still has performances here.
struct CompetitionRoutine: Identifiable {
    let entry: ActivityEntryDTO?
    let entryId: Int
    let name: String
    let appearances: [AppearanceDetailDTO]
    var id: Int { entryId }

    static func list(entries: [ActivityEntryDTO], appearances: [AppearanceDetailDTO]) -> [CompetitionRoutine] {
        let byEntry = Dictionary(grouping: appearances) { $0.entry.id }
        var routines = entries.map { entry in
            CompetitionRoutine(entry: entry, entryId: entry.id, name: entry.name, appearances: byEntry[entry.id] ?? [])
        }
        let listed = Set(routines.map(\.entryId))
        for run in Matchups.group(appearances, by: { $0.entry.id }) {
            guard let first = run.first, !listed.contains(first.entry.id) else { continue }
            routines.append(CompetitionRoutine(entry: first.entry, entryId: first.entry.id, name: first.entry.name, appearances: run))
        }
        return routines
    }
}

/// What a competition's shared recap carries: the event, then each included routine's performances and results in the page's order. Notes stay out.
struct CompetitionShare: Equatable {

    struct Result: Equatable {
        let kind: ActivityResultKind?
        let text: String
        let detail: String?
    }

    struct Performance: Identifiable, Equatable {
        var noncompetitive: Bool = false
        let id: Int
        let when: String?
        let matchup: String?
        let results: [Result]
        var media: [Media] = []
        var clips: [Clip] = []
    }

    /// A photo or video a recap link can carry. Ticked unless the sender unticked it; one the server doesn't have yet is listed but can't go.
    struct Media: Identifiable, Equatable {
        let id: Int
        let kind: MediaKind
        /// A video is ready once it has a poster; a photo counts as ready whatever the server says, as it can be the preview while still processing.
        let isReady: Bool
        let isUploading: Bool
        let included: Bool
    }

    /// A clip of one of the performance's videos. Ticked unless the sender unticked it, apart from whether its whole video goes.
    struct Clip: Identifiable, Equatable {
        let id: Int
        let videoId: Int
        let thumbUrl: String
        let label: String
        let lengthMs: Int
        /// Its video is ready, so its poster can be the preview picture.
        let isReady: Bool
        let included: Bool
    }

    /// A clip the sender unticked, on the performance it was listed under.
    nonisolated struct ClipPick: Hashable {
        let performanceId: Int
        let clipId: Int
    }

    /// The preview picture the sender chose for the link.
    nonisolated enum PreviewChoice: Hashable {
        /// The first ticked photo, else the first ticked ready video, else the first ticked clip poster, else none.
        case automatic
        case noImage
        case media(Int)
        case clip(Int)
    }

    /// A picture that can be the preview: a ticked photo, ready video or clip poster.
    struct PreviewOption: Identifiable, Equatable {
        /// `.media` or `.clip`.
        let id: PreviewChoice
        let isPhoto: Bool
        /// The clip's poster; empty for a photo or video, shown by its id.
        var thumbUrl: String = ""
    }

    /// What the server holds for this event: the event's own media and each performance's, by the server's performance id. Only these can go in a link.
    nonisolated struct MediaSource {
        var eventPhotoIds: [Int] = []
        var event: [MediaRefDTO] = []
        var performances: [Int: [MediaRefDTO]] = [:]
        /// Clips by video id, for the videos on the performances.
        var clips: [Int: [VideoClipDTO]] = [:]

        init() {}

        /// The performances' videos whose clips the sheet offers.
        var clipVideoIds: [Int] {
            Set(performances.values.flatMap { $0 }.filter { $0.mediaKind == MediaKind.video.rawValue && $0.status != 2 }.map(\.id)).sorted()
        }

        init(_ response: GetEventDetailResponseDTO) {
            eventPhotoIds = response.photoIds
            event = response.media
            performances = Dictionary(
                response.appearances.map { ($0.id, $0.media) },
                uniquingKeysWith: { first, _ in first }
            )
        }
    }

    struct Routine: Identifiable, Equatable {
        let id: Int
        let name: String
        let descriptors: String?
        let roster: String?
        let summary: String?
        let performances: [Performance]
    }

    nonisolated struct Options: Equatable {
        var omitted: Set<Int> = []
        var showsNames = false
        var isSnapshot = false
        /// Media ids the sender unticked; everything else goes.
        var unpicked: Set<Int> = []
        var unpickedClips: Set<ClipPick> = []
        var preview: PreviewChoice = .automatic
    }

    let eventName: String
    let seasonName: String
    let dates: String?
    let place: String?
    let routines: [Routine]
    /// "Results so far, as of Nov 21, 2026" while results are still coming in.
    let snapshotLabel: String?
    /// The event's own photos and videos, shown above the routines.
    var media: [Media] = []
    var previewChoice: PreviewChoice = .automatic

    /// Ticked photos and ready videos in link order, the event's then each performance's, then the posters of ticked clips of ready videos.
    var previewChoices: [PreviewOption] {
        let performances = routines.flatMap(\.performances)
        let media = (media + performances.flatMap(\.media))
            .filter { $0.included && $0.isReady }
            .map { PreviewOption(id: .media($0.id), isPhoto: $0.kind == .photo) }
        let clips = performances.flatMap(\.clips)
            .filter { $0.included && $0.isReady && !$0.thumbUrl.isEmpty }
            .map { PreviewOption(id: .clip($0.id), isPhoto: false, thumbUrl: $0.thumbUrl) }
        return media + clips
    }

    /// The picture shown when the link is posted, `.media` or `.clip`, or nil for no image. A chosen picture that is no longer offered goes back to the default.
    var preview: PreviewChoice? {
        let choices = previewChoices
        switch previewChoice {
        case .noImage:
            return nil
        case let chosen where choices.contains(where: { $0.id == chosen }):
            return chosen
        default:
            return (choices.first { $0.isPhoto } ?? choices.first)?.id
        }
    }

    /// How many clips the link will carry.
    var clipCount: Int {
        routines.flatMap(\.performances).flatMap(\.clips).filter(\.included).count
    }

    var text: String {
        var lines = [eventName]
        let facts = [dates, place].compactMap { $0 }
        if !facts.isEmpty { lines.append(facts.joined(separator: " · ")) }
        if let snapshotLabel { lines.append(snapshotLabel) }
        for routine in routines {
            lines.append("")
            lines.append(routine.name)
            if let descriptors = routine.descriptors { lines.append(descriptors) }
            if let roster = routine.roster { lines.append(roster) }
            if let summary = routine.summary { lines.append(summary) }
            for performance in routine.performances {
                let heading = [performance.when, performance.matchup].compactMap { $0 }.joined(separator: " · ")
                let indent = heading.isEmpty ? "" : "  "
                if !heading.isEmpty { lines.append("• \(heading)") }
                if !performance.noncompetitive && performance.results.isEmpty && performance.matchup == nil {
                    lines.append("\(indent)• No results recorded")
                }
                for result in performance.results {
                    let detail = result.detail.map { " (\($0))" } ?? ""
                    lines.append("\(indent)• \(result.text)\(detail)")
                }
            }
        }
        return lines.joined(separator: "\n")
    }
}

extension CompetitionShare {

    /// While the event is on or yet to come, or a performance has nothing recorded, the recap starts labelled as results so far.
    static func looksUnfinished(event: ActivityEventDTO, appearances: [AppearanceDetailDTO], today: String) -> Bool {
        if event.noncompetitive == true { return false }
        let status = ActivityHome.eventStatus(
            start: ActivityHome.dayKey(event.startDate),
            end: ActivityHome.dayKey(event.endDate),
            today: today
        )
        if status != .done { return true }
        return appearances.contains { $0.results.isEmpty && !Matchup($0.appearance).isRecorded }
    }

    init(
        event: ActivityEventDTO,
        seasonName: String,
        routines: [CompetitionRoutine],
        rosters: [Int: [Int]],
        roles: [Int: [Int: String]] = [:],
        people: ActivityPeople,
        options: Options,
        media: MediaSource = .init(),
        today: Date = .now
    ) {
        let start = event.startDate.serverDate
        let end = event.endDate.serverDate
        let spansDays = start != nil && end != nil && start?.recordDayKey != end?.recordDayKey

        let shared = routines.filter { !$0.appearances.isEmpty && !options.omitted.contains($0.entryId) }
        self.init(
            eventName: event.name,
            seasonName: seasonName,
            dates: ActivityDateText.range(from: event.startDate, to: event.endDate),
            place: Self.joined([event.host, event.location]),
            routines: shared.map { routine in
                Routine(
                    id: routine.entryId,
                    name: routine.name,
                    descriptors: routine.entry.map(ActivityEntryText.descriptors).flatMap { $0.isEmpty ? nil : $0 },
                    roster: options.showsNames ? people.rosterText(rosters[routine.entryId] ?? [], roles: roles[routine.entryId]) : nil,
                    summary: routine.appearances.count > 1
                        ? Self.nonEmpty(Matchups.runSummary(routine.appearances.map { Matchup($0.appearance) }))
                        : nil,
                    performances: routine.appearances.map { detail in
                        let matchup = Matchup(detail.appearance)
                        return Performance(
                            noncompetitive: event.noncompetitive == true,
                            id: detail.id,
                            when: spansDays ? ActivityDateText.occurred(detail.appearance, at: detail.event) : nil,
                            matchup: matchup.isRecorded ? matchup.parts.joined(separator: " · ") : nil,
                            results: detail.results.map { Self.result($0, people: people, showsNames: options.showsNames) },
                            media: Self.mediaChoices(detail.photoIds, server: media.performances[detail.id] ?? [], unpicked: options.unpicked),
                            clips: Self.clipChoices(
                                performanceId: detail.id,
                                server: media.performances[detail.id] ?? [],
                                clips: media.clips,
                                unpicked: options.unpickedClips
                            )
                        )
                    }
                )
            },
            snapshotLabel: options.isSnapshot
                ? Copy.share.asOf(today.formatted(date: .abbreviated, time: .omitted))
                : nil,
            media: Self.mediaChoices(media.eventPhotoIds, server: media.event, unpicked: options.unpicked),
            previewChoice: options.preview
        )
    }

    /// Attached ids in their order, as the server describes them. A failed one isn't offered; one the server doesn't list here is still on its way.
    private static func mediaChoices(_ photoIds: [Int], server: [MediaRefDTO], unpicked: Set<Int>) -> [Media] {
        let known = Dictionary(server.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return photoIds.compactMap { id in
            guard let ref = known[id] else {
                return Media(id: id, kind: .photo, isReady: false, isUploading: true, included: false)
            }
            if ref.status == 2 { return nil }
            let kind = MediaKind(rawValue: ref.mediaKind) ?? .photo
            return Media(
                id: id,
                kind: kind,
                isReady: kind == .photo || ref.status == 0,
                isUploading: false,
                included: !unpicked.contains(id)
            )
        }
    }

    /// The clips of the performance's videos as the server lists them; a failed video's and an unplayable clip aren't offered.
    private static func clipChoices(performanceId: Int, server: [MediaRefDTO], clips: [Int: [VideoClipDTO]], unpicked: Set<ClipPick>) -> [Clip] {
        server
            .filter { $0.mediaKind == MediaKind.video.rawValue && $0.status != 2 }
            .flatMap { video in
                (clips[video.id] ?? []).filter { !$0.unplayable }.map { clip in
                    Clip(
                        id: clip.id,
                        videoId: video.id,
                        thumbUrl: clip.thumbUrl,
                        label: clip.label,
                        lengthMs: ClipTimes.length(clip.bounds),
                        isReady: video.status == 0,
                        included: !unpicked.contains(ClipPick(performanceId: performanceId, clipId: clip.id))
                    )
                }
            }
    }

    private static func result(_ result: ActivityResultDTO, people: ActivityPeople, showsNames: Bool) -> Result {
        var detail: [String] = []
        if !result.category.isEmpty { detail.append(result.category) }
        if let personId = result.personId, let name = people.name(personId) {
            detail.append(showsNames ? name : Copy.share.individual)
        }
        return Result(
            kind: ActivityResultKind(rawValue: result.kind),
            text: ActivityResultText.headline(result),
            detail: detail.isEmpty ? nil : detail.joined(separator: " · ")
        )
    }

    private static func joined(_ parts: [String]) -> String? {
        nonEmpty(parts.filter { !$0.isEmpty }.joined(separator: " · "))
    }

    private static func nonEmpty(_ text: String) -> String? {
        text.isEmpty ? nil : text
    }
}

extension CompetitionShare {

    /// The recap as a hosted link stores it, matching the web's fields. `revisions` are the server's, by performance id: the server refuses a performance whose revision has moved on, and keeps neither ids nor revisions.
    func recapInput(revisions: [Int: Int], introduction: String? = nil) -> RecapInputDTO {
        RecapInputDTO(
            eventName: eventName,
            subtitle: [seasonName.isEmpty ? nil : seasonName, dates].compactMap { $0 }.joined(separator: " · "),
            place: place ?? "",
            snapshotLabel: snapshotLabel ?? "",
            routines: routines.map { routine in
                RecapRoutineInputDTO(
                    entryId: routine.id,
                    name: routine.name,
                    descriptors: routine.descriptors ?? "",
                    roster: routine.roster ?? "",
                    summary: routine.summary ?? "",
                    performances: routine.performances.map { performance in
                        RecapPerformanceInputDTO(
                            appearanceId: performance.id,
                            revision: revisions[performance.id] ?? 0,
                            when: performance.when ?? "",
                            matchup: performance.matchup ?? "",
                            results: performance.results.map {
                                RecapResultDTO(kind: $0.kind?.rawValue ?? "", text: $0.text, detail: $0.detail ?? "")
                            },
                            mediaIds: Self.includedIds(performance.media),
                            clipIds: performance.clips.filter(\.included).map(\.id)
                        )
                    }
                )
            },
            mediaIds: Self.includedIds(media),
            previewMediaId: previewIds.media,
            previewClipId: previewIds.clip,
            introduction: introduction
        )
    }

    private var previewIds: (media: Int, clip: Int) {
        switch preview {
        case .media(let id): return (id, 0)
        case .clip(let id): return (0, id)
        default: return (0, 0)
        }
    }

    private static func includedIds(_ media: [Media]) -> [Int] {
        media.filter(\.included).map(\.id)
    }
}

/// How the recap falls onto PDF pages. Each group (the header, then each routine) starts a new page rather than split, unless it is taller than a page on its own; then its items run on across pages.
nonisolated enum SharePagination {
    struct Placement: Equatable, Sendable {
        let group: Int
        let item: Int
    }

    static func pages(groups: [[Double]], pageHeight: Double, spacing: Double) -> [[Placement]] {
        var pages: [[Placement]] = []
        var current: [Placement] = []
        var used = 0.0

        func place(_ placement: Placement, height: Double) {
            let needed = current.isEmpty ? height : used + spacing + height
            if !current.isEmpty && needed > pageHeight {
                pages.append(current)
                current = [placement]
                used = height
            } else {
                current.append(placement)
                used = needed
            }
        }

        for (group, items) in groups.enumerated() {
            let total = items.reduce(0, +) + spacing * Double(max(items.count - 1, 0))
            if !current.isEmpty && total <= pageHeight && used + spacing + total > pageHeight {
                pages.append(current)
                current = []
                used = 0
            }
            for (item, height) in items.enumerated() {
                place(Placement(group: group, item: item), height: height)
            }
        }
        if !current.isEmpty { pages.append(current) }
        return pages
    }
}
