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
            snapshotLabel: nil,
            showsNames: roster != nil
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
          {"id":2,"createdAt":"2026-11-21T20:17:10Z","expiresAt":"2026-12-21T20:17:10Z","expired":false,"createdByName":"Sam","canRevoke":true,"routineCount":3,"snapshotLabel":"","allowsDownloads":true},
          {"id":1,"createdAt":"2026-11-20T08:00:00Z","expired":true,"createdByName":"","canRevoke":false,"routineCount":1,"snapshotLabel":"Results so far, as of Nov 20, 2026"}
        ]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let links = try decoder.decode(ListRecapLinksResponseDTO.self, from: Data(json.utf8)).links
        #expect(links.map(\.id) == [2, 1])
        #expect(links[0].expiresAt != nil)
        #expect(links[0].allowsDownloads)
        #expect(!links[1].allowsDownloads)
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
        server: ((inout CompetitionShare.MediaSource) -> Void)? = nil
    ) throws -> CompetitionShare {
        let response = try response()
        let entries = try [Self.group, Self.solo].map { try decode(ActivityEntryDTO.self, $0) }
        let appearances = try shown.map { try $0.map { try decode(AppearanceDetailDTO.self, $0) } } ?? response.appearances
        var source = CompetitionShare.MediaSource(response)
        server?(&source)
        return CompetitionShare(
            event: response.event,
            seasonName: response.season.name,
            routines: CompetitionRoutine.list(entries: entries, appearances: appearances),
            rosters: [1: [11], 2: [11, 12]],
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

    private func highlights() throws -> EventHighlightsDTO {
        let opening = Self.clip(id: 101, title: "Opening")
        let reprise = Self.clip(id: 102, startMs: 30_000, endMs: 41_000)
        let unreadied = Self.clip(id: 103, thumbUrl: "")
        let omitted = Self.clip(id: 201, videoId: 90)
        return try decode(EventHighlightsDTO.self, [
            "eventId": 3,
            "show": ["personId": 0, "revision": 1, "clips": [reprise, opening, unreadied]],
            "people": [
                ["personId": 11, "name": "Ada", "revision": 2, "clips": [opening, omitted]],
                ["personId": 12, "name": "Clara", "revision": 0, "clips": NSNull()],
            ],
            "clips": [opening, reprise, unreadied, omitted],
        ])
    }

    @Test("The event set uses its curated order and is independent of the whole video toggle")
    func curatedShow() throws {
        let data = try highlights()
        let share = try share(.init(unpicked: [60])).addingHighlights(data, selections: [:])
        #expect(share.highlightChoices.map(\.id) == [0])
        #expect(share.includedHighlightClips.map(\.id) == [102, 101, 103])
        let input = share.recapInput(revisions: [:])
        #expect(input.includesShowHighlights)
        #expect(input.routines[0].performances[0].mediaIds == [61])
        #expect(input.highlightPersonIds.isEmpty)
        #expect(data.showSuggestion == [101, 201])
    }

    @Test("A person's set with clips from omitted routines needs an explicit opt-in")
    func namedSetWithOmittedClips() throws {
        let source = try share(.init(showsNames: true))
        let data = try highlights()
        let defaults = source.addingHighlights(data, selections: [:])
        #expect(defaults.highlightChoices.map(\.id) == [0, 11])
        #expect(defaults.highlightChoices.map(\.included) == [true, false])

        let selected = source.addingHighlights(data, selections: [11: true])
        #expect(selected.includedHighlightClips.map(\.id) == [102, 101, 103, 201])
        #expect(selected.recapInput(revisions: [:]).highlightPersonIds == [11])

        let filtered = try share(.init(omitted: [1], showsNames: true)).addingHighlights(data, selections: [11: true])
        #expect(filtered.includedHighlightClips.map(\.id) == [101, 201])
        #expect(!filtered.recapInput(revisions: [:]).includesShowHighlights)
    }

    @Test("A cover clip must have a poster and be in an included set")
    func clipPreview() throws {
        let source = try share(.init(preview: .clip(102)))
        let data = try highlights()
        let share = source.addingHighlights(data, selections: [:])
        #expect(share.previewChoices.map(\.id) == [.media(50), .media(60), .media(61), .media(70), .clip(102), .clip(101)])
        #expect(share.previewChoices.last?.thumbUrl == "/api/photo/60/clip/101/1000")
        #expect(share.recapInput(revisions: [:]).previewClipId == 102)
        #expect(source.addingHighlights(data, selections: [0: false]).preview == .media(50))
    }

    @Test("The recap wire request carries selected sets, privacy flags and the clip cover")
    func encodesHighlights() throws {
        let data = try highlights()
        let share = try share(.init(showsNames: true, preview: .clip(201)))
            .addingHighlights(data, selections: [0: false, 11: true])
        let input = share.recapInput(revisions: [:], showsPortraits: true, allowsDownloads: true)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(input)) as? [String: Any]
        #expect(json?["includesShowHighlights"] as? Bool == false)
        #expect(json?["highlightPersonIds"] as? [Int] == [11])
        #expect(json?["previewClipId"] as? Int == 201)
        #expect(json?["previewMediaId"] as? Int == 0)
        #expect(json?["showsNames"] as? Bool == true)
        #expect(json?["showsPortraits"] as? Bool == true)
        #expect(json?["allowsDownloads"] as? Bool == true)

        let hidden = try self.share(.init(preview: .clip(201))).addingHighlights(data, selections: [11: true])
        let hiddenInput = hidden.recapInput(revisions: [:], showsPortraits: true)
        #expect(hiddenInput.previewClipId == 0)
        #expect(hiddenInput.highlightPersonIds.isEmpty)
        #expect(!hiddenInput.showsPortraits)
        #expect(!hiddenInput.allowsDownloads)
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
