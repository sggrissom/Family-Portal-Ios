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
        shown: [[String: Any]]? = nil
    ) throws -> CompetitionShare {
        let response = try response()
        let entries = try [Self.group, Self.solo].map { try decode(ActivityEntryDTO.self, $0) }
        let appearances = try shown.map { try $0.map { try decode(AppearanceDetailDTO.self, $0) } } ?? response.appearances
        return CompetitionShare(
            event: response.event,
            seasonName: response.season.name,
            routines: CompetitionRoutine.list(entries: entries, appearances: appearances),
            rosters: [:],
            people: ActivityPeople([]),
            options: options,
            media: CompetitionShare.MediaSource(response)
        )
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
        #expect(share.previewChoices.map(\.id) == [50, 60, 61, 70])
        #expect(share.preview == 50)
        #expect(share.recapInput(revisions: [:]).previewMediaId == 50)

        #expect(try self.share(.init(unpicked: [50])).preview == 61)
        #expect(try self.share(.init(unpicked: [50, 61, 70])).preview == 60)

        let nothing = try self.share(.init(unpicked: [50, 60, 61, 70]))
        #expect(nothing.previewChoices.isEmpty)
        #expect(nothing.preview == nil)
        #expect(nothing.recapInput(revisions: [:]).previewMediaId == 0)
    }

    @Test("The sender can choose the preview picture or no image; a choice no longer offered falls back to the default")
    func previewChoice() throws {
        #expect(try share(.init(preview: .media(70))).preview == 70)
        #expect(try share(.init(preview: .media(70))).recapInput(revisions: [:]).previewMediaId == 70)

        let noImage = try share(.init(preview: .noImage))
        #expect(noImage.preview == nil)
        #expect(noImage.recapInput(revisions: [:]).previewMediaId == 0)

        #expect(try share(.init(unpicked: [70], preview: .media(70))).preview == 50)
        // A video still processing has no poster yet.
        #expect(try share(.init(preview: .media(51))).preview == 50)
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

        #expect(!share.previewChoices.contains { $0.id == 63 })
        #expect(share.preview == 50)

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
