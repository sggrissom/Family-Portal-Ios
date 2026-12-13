import Foundation
import Testing
@testable import Family_Portal_Ios

@MainActor
@Suite("Recap link")
struct RecapLinkTests {

    private static func share(roster: String? = nil) -> CompetitionShare {
        CompetitionShare(
            eventName: "Nuvo Nashville",
            seasonName: "2025-26",
            dates: "Nov 8, 2025",
            place: "Nuvo · Nashville, TN",
            routines: [
                .init(
                    id: 1,
                    name: "Rise Up",
                    descriptors: "Group · Jazz",
                    roster: roster,
                    summary: nil,
                    performances: [
                        .init(id: 10, when: nil, matchup: nil, results: [
                            .init(kind: .placement, text: "1st of 14", detail: nil),
                            .init(kind: .award, text: "Judges' Choice", detail: "Technique · Individual"),
                        ]),
                    ]
                ),
            ],
            snapshotLabel: nil
        )
    }

    @Test("Sends what the preview holds, with the server's revision for each performance")
    func input() {
        let input = Self.share().recapInput(revisions: [10: 4])
        #expect(input == RecapInputDTO(
            eventName: "Nuvo Nashville",
            subtitle: "2025-26 · Nov 8, 2025",
            place: "Nuvo · Nashville, TN",
            snapshotLabel: "",
            routines: [
                RecapRoutineInputDTO(
                    entryId: 1,
                    name: "Rise Up",
                    descriptors: "Group · Jazz",
                    roster: "",
                    summary: "",
                    performances: [
                        RecapPerformanceInputDTO(
                            appearanceId: 10,
                            revision: 4,
                            when: "",
                            matchup: "",
                            results: [
                                RecapResultDTO(kind: "placement", text: "1st of 14", detail: ""),
                                RecapResultDTO(kind: "award", text: "Judges' Choice", detail: "Technique · Individual"),
                            ]
                        ),
                    ]
                ),
            ]
        ))
    }

    @Test("Names go only when the preview shows them")
    func names() throws {
        let hidden = try JSONEncoder().encode(Self.share().recapInput(revisions: [:]))
        #expect(!String(decoding: hidden, as: UTF8.self).contains("Clara"))

        let shown = Self.share(roster: "Clara, Ada").recapInput(revisions: [:])
        #expect(shown.routines.first?.roster == "Clara, Ada")
    }

    @Test("A link decodes with and without an expiry")
    func decodesLinks() throws {
        let json = """
        {"links":[
          {"id":2,"createdAt":"2026-11-21T20:17:10Z","expiresAt":"2026-12-21T20:17:10Z","expired":false,"createdByName":"Sam","canRevoke":true,"routineCount":3,"snapshotLabel":""},
          {"id":1,"createdAt":"2026-11-20T08:00:00Z","expired":true,"createdByName":"","canRevoke":false,"routineCount":1,"snapshotLabel":"Results so far, as of Nov 20, 2026"}
        ]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let links = try decoder.decode(ListRecapLinksResponseDTO.self, from: Data(json.utf8)).links
        #expect(links.map(\.id) == [2, 1])
        #expect(links[0].expiresAt != nil)
        #expect(links[1].expiresAt == nil)
        #expect(links[1].expired)
        #expect(links[1].snapshotLabel.hasPrefix("Results so far"))
    }
}

@MainActor
@Suite("Recap link media")
struct RecapLinkMediaTests {

    private nonisolated static let held = "2025-11-08T00:00:00Z"

    private func decode<T: Decodable>(_ type: T.Type, _ object: Any) throws -> T {
        try APIClient.decode(T.self, from: Fixture.data(object))
    }

    private static let group = Fixture.activityEntry(id: 1, name: "Rise Up")
    private static let solo = Fixture.activityEntry(id: 2, name: "Firework", format: "solo", style: "Jazz", division: "Junior", level: "")
    private static let summary = Fixture.eventSummary(id: 3, startDate: held, endDate: held)

    /// The event has a photo and a video still processing; the group's performance a ready video, a photo and a failed photo; the solo's a photo still processing.
    private static func groupPerformance(photoIds: [Int] = [60, 61, 62], media: [[String: Any]]? = nil) -> [String: Any] {
        Fixture.appearanceDetail(
            Fixture.appearance(id: 10, eventId: 3, entryId: 1),
            results: [Fixture.activityResult(id: 20, appearanceId: 10, kind: "adjudication", label: "High Gold")],
            photoIds: photoIds,
            media: media ?? [
                Fixture.mediaRef(id: 60, mediaKind: 1),
                Fixture.mediaRef(id: 61),
                Fixture.mediaRef(id: 62, status: 2),
            ],
            entry: group,
            event: summary
        )
    }

    private static let soloPerformance = Fixture.appearanceDetail(
        Fixture.appearance(id: 11, eventId: 3, entryId: 2),
        results: [Fixture.activityResult(id: 21, appearanceId: 11, kind: "placement", label: "", rank: 1, outOf: 14)],
        photoIds: [70],
        media: [Fixture.mediaRef(id: 70, status: 1)],
        entry: solo,
        event: summary
    )

    private func response() throws -> GetEventDetailResponseDTO {
        try decode(GetEventDetailResponseDTO.self, Fixture.eventDetail(
            event: Fixture.activityEvent(id: 3, startDate: Self.held, endDate: Self.held),
            season: Fixture.seasonSummary(id: 41),
            photoIds: [50, 51],
            media: [Fixture.mediaRef(id: 50), Fixture.mediaRef(id: 51, mediaKind: 1, status: 1)],
            appearances: [Self.groupPerformance(), Self.soloPerformance]
        ))
    }

    /// The share as the sheet builds it: the routines from what the phone shows, the media checked against the server's read.
    private func share(
        _ options: CompetitionShare.Options = .init(),
        shown: [[String: Any]]? = nil,
        clips: [Int: [[String: Any]]] = [:],
        server: ((inout CompetitionShare.MediaSource) -> Void)? = nil
    ) throws -> CompetitionShare {
        let response = try response()
        let entries = try [Self.group, Self.solo].map { try decode(ActivityEntryDTO.self, $0) }
        let appearances = try shown.map { try $0.map { try decode(AppearanceDetailDTO.self, $0) } } ?? response.appearances
        var source = CompetitionShare.MediaSource(response)
        source.clips = try clips.mapValues { try $0.map { try decode(VideoClipDTO.self, $0) } }
        server?(&source)
        return CompetitionShare(
            event: response.event,
            seasonName: response.season.name,
            routines: CompetitionRoutine.list(entries: entries, appearances: appearances),
            rosters: [:],
            people: ActivityPeople([]),
            options: options,
            media: source
        )
    }

    private static func clip(id: Int, videoId: Int = 60, startMs: Int = 0, endMs: Int = 5_000, title: String = "", thumbUrl: String? = nil, unplayable: Bool = false) -> [String: Any] {
        [
            "id": id, "sourceImageId": videoId, "startMs": startMs, "endMs": endMs,
            "title": title, "thumbUrl": thumbUrl ?? "/api/photo/\(videoId)/clip/\(id)/1000", "unplayable": unplayable,
        ]
    }

    /// The group's ready video 60 has three clips, one of them no longer playable.
    private static let groupClips: [Int: [[String: Any]]] = [
        60: [
            clip(id: 101, startMs: 2_000, endMs: 8_000, title: "Opening"),
            clip(id: 102, startMs: 30_000, endMs: 41_000),
            clip(id: 103, startMs: 50_000, endMs: 50_200, unplayable: true),
        ],
    ]

    @Test("A performance's clips are listed under it and all ticked to start; an unplayable one isn't offered")
    func clipsTickedByDefault() throws {
        let share = try share(clips: Self.groupClips)
        let clips = share.routines[0].performances[0].clips
        #expect(clips.map(\.id) == [101, 102])
        #expect(clips.map(\.videoId) == [60, 60])
        #expect(clips.map(\.label) == ["Opening", "0:30–0:41"])
        #expect(clips.allSatisfy { $0.included })
        #expect(share.routines[1].performances[0].clips.isEmpty)
        #expect(share.clipCount == 2)

        let input = share.recapInput(revisions: [:])
        #expect(input.routines.map { $0.performances.map(\.clipIds) } == [[[101, 102]], [[]]])
    }

    @Test("Clips are ticked apart from their whole video, and an unticked clip is left out")
    func clipsIndependentOfVideo() throws {
        let videoOff = try share(.init(unpicked: [60]), clips: Self.groupClips)
        #expect(videoOff.routines[0].performances[0].clips.allSatisfy { $0.included })
        let input = videoOff.recapInput(revisions: [:])
        #expect(input.routines[0].performances[0].mediaIds == [61])
        #expect(input.routines[0].performances[0].clipIds == [101, 102])

        let clipOff = try share(.init(unpickedClips: [.init(performanceId: 10, clipId: 101)]), clips: Self.groupClips)
        #expect(clipOff.routines[0].performances[0].clips.map(\.included) == [false, true])
        #expect(clipOff.clipCount == 1)
        #expect(clipOff.recapInput(revisions: [:]).routines[0].performances[0].clipIds == [102])
        #expect(clipOff.recapInput(revisions: [:]).routines[0].performances[0].mediaIds == [60, 61])
    }

    @Test("Leaving a routine out drops its clips")
    func omittedRoutineDropsClips() throws {
        let share = try share(.init(omitted: [1]), clips: Self.groupClips)
        #expect(share.routines.map(\.name) == ["Firework"])
        #expect(share.clipCount == 0)
        #expect(share.recapInput(revisions: [:]).routines.flatMap(\.performances).allSatisfy { $0.clipIds.isEmpty })
    }

    @Test("Only clips of the performance's own videos that haven't failed are offered")
    func clipsOfAttachedVideosOnly() throws {
        let share = try share(clips: [99: [Self.clip(id: 201, videoId: 99)], 70: [Self.clip(id: 202, videoId: 70)]]) { source in
            source.performances[11] = [MediaRefDTO(id: 70, mediaKind: 1, status: 2)]
        }
        #expect(share.routines.flatMap(\.performances).allSatisfy { $0.clips.isEmpty })
    }

    @Test("A ticked clip's poster is offered as the preview picture after the photos and videos, and goes as previewClipId")
    func clipPreview() throws {
        let clips: [Int: [[String: Any]]] = [60: Self.groupClips[60]! + [Self.clip(id: 104, thumbUrl: "")]]
        let share = try share(.init(preview: .clip(102)), clips: clips)
        #expect(share.previewChoices.map(\.id) == [.media(50), .media(60), .media(61), .media(70), .clip(101), .clip(102)])
        #expect(share.previewChoices.last?.thumbUrl == "/api/photo/60/clip/102/1000")
        #expect(share.preview == .clip(102))
        let input = share.recapInput(revisions: [:])
        #expect(input.previewClipId == 102)
        #expect(input.previewMediaId == 0)

        let photo = try self.share(clips: clips).recapInput(revisions: [:])
        #expect(photo.previewMediaId == 50)
        #expect(photo.previewClipId == 0)

        let unticked = try self.share(
            .init(unpickedClips: [.init(performanceId: 10, clipId: 102)], preview: .clip(102)),
            clips: clips
        )
        #expect(unticked.preview == .media(50))
        #expect(unticked.recapInput(revisions: [:]).previewClipId == 0)

        let onlyClips = try self.share(.init(unpicked: [50, 60, 61, 70]), clips: clips)
        #expect(onlyClips.preview == .clip(101))
    }

    @Test("A clip of a video still processing is ticked but can't be the preview")
    func clipOfProcessingVideo() throws {
        let share = try share(.init(preview: .clip(101)), clips: Self.groupClips) { source in
            source.performances[10] = [MediaRefDTO(id: 60, mediaKind: 1, status: 1), MediaRefDTO(id: 61, mediaKind: 0, status: 0)]
        }
        #expect(share.routines[0].performances[0].clips.map(\.id) == [101, 102])
        #expect(!share.previewChoices.contains { $0.id == .clip(101) })
        #expect(share.preview == .media(50))
    }

    @Test("The share sheet asks for the clips of each performance's videos, once each, skipping failed ones")
    func clipVideoIds() throws {
        var source = CompetitionShare.MediaSource(try response())
        source.performances[12] = [MediaRefDTO(id: 60, mediaKind: 1, status: 0), MediaRefDTO(id: 80, mediaKind: 1, status: 2), MediaRefDTO(id: 81, mediaKind: 1, status: 1)]
        #expect(source.clipVideoIds == [60, 81])
    }

    @Test("The create request encodes clip ids per performance and the clip preview")
    func encodesClips() throws {
        let share = try share(.init(preview: .clip(101)), clips: Self.groupClips)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(share.recapInput(revisions: [:]))) as? [String: Any]
        #expect(json?["previewClipId"] as? Int == 101)
        #expect(json?["previewMediaId"] as? Int == 0)
        let routines = json?["routines"] as? [[String: Any]]
        let performance = (routines?.first?["performances"] as? [[String: Any]])?.first
        #expect(performance?["clipIds"] as? [Int] == [101, 102])
    }

    @Test("Every photo and video is ticked by default, the event's first; a failed one isn't offered")
    func tickedByDefault() throws {
        let share = try share()
        #expect(share.media.map(\.id) == [50, 51])
        #expect(share.media.map(\.kind) == [.photo, .video])
        #expect(share.routines.map(\.name) == ["Rise Up", "Firework"])
        #expect(share.routines[0].performances[0].media.map(\.id) == [60, 61])
        #expect(share.routines[0].performances[0].media.map(\.kind) == [.video, .photo])
        #expect(share.routines[1].performances[0].media.map(\.id) == [70])
        let all = share.media + share.routines.flatMap(\.performances).flatMap(\.media)
        #expect(all.allSatisfy { $0.included && !$0.isUploading })

        let input = share.recapInput(revisions: [:])
        #expect(input.mediaIds == [50, 51])
        #expect(input.routines.map { $0.performances.map(\.mediaIds) } == [[[60, 61]], [[70]]])
    }

    @Test("An unticked photo or video stays listed but is left out of the link")
    func unticking() throws {
        let share = try share(.init(unpicked: [51, 61]))
        #expect(share.media.map(\.included) == [true, false])
        #expect(share.routines[0].performances[0].media.map(\.included) == [true, false])

        let input = share.recapInput(revisions: [:])
        #expect(input.mediaIds == [50])
        #expect(input.routines[0].performances[0].mediaIds == [60])
        #expect(input.routines[1].performances[0].mediaIds == [70])
    }

    @Test("The preview picture defaults to the first ticked photo, then the first ready video, then none")
    func previewDefault() throws {
        let share = try share()
        #expect(share.previewChoices.map(\.id) == [.media(50), .media(60), .media(61), .media(70)])
        #expect(share.preview == .media(50))
        #expect(share.recapInput(revisions: [:]).previewMediaId == 50)

        #expect(try self.share(.init(unpicked: [50])).preview == .media(61))
        #expect(try self.share(.init(unpicked: [50, 61, 70])).preview == .media(60))

        let nothing = try self.share(.init(unpicked: [50, 60, 61, 70]))
        #expect(nothing.previewChoices.isEmpty)
        #expect(nothing.preview == nil)
        #expect(nothing.recapInput(revisions: [:]).previewMediaId == 0)
    }

    @Test("The sender can choose the preview picture or no image; a choice no longer offered falls back to the default")
    func previewChoice() throws {
        #expect(try share(.init(preview: .media(70))).preview == .media(70))
        #expect(try share(.init(preview: .media(70))).recapInput(revisions: [:]).previewMediaId == 70)

        let noImage = try share(.init(preview: .noImage))
        #expect(noImage.preview == nil)
        #expect(noImage.recapInput(revisions: [:]).previewMediaId == 0)

        #expect(try share(.init(unpicked: [70], preview: .media(70))).preview == .media(50))
        // A video still processing has no poster yet.
        #expect(try share(.init(preview: .media(51))).preview == .media(50))
    }

    @Test("Media the server doesn't have yet shows as still uploading and can't go in the link")
    func stillUploading() throws {
        let unacknowledged = Fixture.appearanceDetail(
            Fixture.appearance(id: -5, eventId: 3, entryId: 2),
            photoIds: [70],
            entry: Self.solo,
            event: Self.summary
        )
        let share = try share(
            .init(preview: .media(63)),
            shown: [Self.groupPerformance(photoIds: [60, 61, 63], media: []), unacknowledged]
        )

        let group = share.routines[0].performances[0].media
        #expect(group.map(\.id) == [60, 61, 63])
        #expect(group.map(\.isUploading) == [false, false, true])
        #expect(group.map(\.included) == [true, true, false])
        #expect(share.routines[1].performances[0].media.map(\.isUploading) == [true])

        #expect(!share.previewChoices.contains { $0.id == .media(63) })
        #expect(share.preview == .media(50))

        let input = share.recapInput(revisions: [:])
        #expect(input.routines[0].performances[0].mediaIds == [60, 61])
        #expect(input.routines[1].performances[0].mediaIds == [])
    }

    @Test("Attached media decodes with its kind and status, and reads as none from a server that doesn't send it")
    func decodesMedia() throws {
        let detail = try decode(AppearanceDetailDTO.self, Self.groupPerformance())
        #expect(detail.media == [
            MediaRefDTO(id: 60, mediaKind: 1, status: 0),
            MediaRefDTO(id: 61, mediaKind: 0, status: 0),
            MediaRefDTO(id: 62, mediaKind: 0, status: 2),
        ])

        var older = Self.groupPerformance()
        older.removeValue(forKey: "media")
        #expect(try decode(AppearanceDetailDTO.self, older).media.isEmpty)
        #expect(try response().media.map(\.id) == [50, 51])
    }
}
