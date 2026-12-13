import Foundation
import Testing
@testable import Family_Portal_Ios

@MainActor
@Suite("Video clips")
struct VideoClipTests {

    // MARK: - Decoding

    private static func clip(id: Int, startMs: Int, endMs: Int, title: String = "", thumbUrl: String = "") -> [String: Any] {
        [
            "id": id, "familyId": 7, "sourceImageId": 42,
            "startMs": startMs, "endMs": endMs, "posterMs": (startMs + endMs) / 2,
            "title": title, "createdBy": 3, "createdByName": "Sam",
            "createdAt": "2026-12-01T10:00:00.123456Z", "updatedAt": "2026-12-01T10:00:00Z",
            "revision": 2, "thumbUrl": thumbUrl,
        ]
    }

    private static func decodeList(_ object: Any) throws -> ListVideoClipsResponseDTO {
        try APIClient.decode(ListVideoClipsResponseDTO.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @Test("A clip decodes every field the server sends")
    func decodesClip() throws {
        let list = try Self.decodeList(["clips": [Self.clip(id: 5, startMs: 24_000, endMs: 29_500, title: "The joke", thumbUrl: "/api/photo/42/clip/5/26750")]])
        let clip = try #require(list.clips.first)
        #expect(clip.id == 5)
        #expect(clip.sourceImageId == 42)
        #expect(clip.bounds == ClipBounds(startMs: 24_000, endMs: 29_500))
        #expect(clip.posterMs == 26_750)
        #expect(clip.title == "The joke")
        #expect(clip.createdByName == "Sam")
        #expect(clip.revision == 2)
        #expect(clip.thumbUrl == "/api/photo/42/clip/5/26750")
        #expect(clip.createdAt != nil)
        #expect(clip.label == "The joke")
    }

    @Test("Missing optional fields and a null list read as empty")
    func decodesSparse() throws {
        #expect(try Self.decodeList(["clips": NSNull()]).clips.isEmpty)
        #expect(try Self.decodeList([String: Any]()).clips.isEmpty)
        let list = try Self.decodeList(["clips": [["id": 1, "sourceImageId": 42, "startMs": 0, "endMs": 500]]])
        let clip = try #require(list.clips.first)
        #expect(clip.title.isEmpty)
        #expect(clip.personIds.isEmpty)
        #expect(clip.people.isEmpty)
        #expect(clip.peopleText.isEmpty)
        #expect(list.people.isEmpty)
        #expect(clip.thumbUrl.isEmpty)
        #expect(clip.createdByName.isEmpty)
        #expect(clip.label == "0:00–0:01")
    }

    // MARK: - Clip times

    @Test("An untitled clip shows its time range; a title is trimmed", arguments: [
        ("", 24_000, 29_000, "0:24–0:29"),
        ("   ", 64_000, 70_400, "1:04–1:10"),
        ("  The joke ", 0, 1000, "The joke"),
        ("", 3_600_000, 3_605_000, "1:00:00–1:00:05"),
    ])
    func label(title: String, startMs: Int, endMs: Int, expected: String) {
        #expect(ClipTimes.label(title: title, bounds: ClipBounds(startMs: startMs, endMs: endMs)) == expected)
    }

    private let stretch = ClipBounds(startMs: 2_000, endMs: 7_000)

    @Test("Clip time and video time map both ways, kept inside the clip")
    func mapping() {
        #expect(ClipTimes.length(stretch) == 5_000)
        #expect(ClipTimes.toVideoMs(stretch, clipMs: 1_500) == 3_500)
        #expect(ClipTimes.toVideoMs(stretch, clipMs: -10) == 2_000)
        #expect(ClipTimes.toVideoMs(stretch, clipMs: 9_000) == 7_000)
        #expect(ClipTimes.toClipMs(stretch, videoMs: 3_500) == 1_500)
        #expect(ClipTimes.toClipMs(stretch, videoMs: 500) == 0)
        #expect(ClipTimes.toClipMs(stretch, videoMs: 9_000) == 5_000)
    }

    @Test("Playing starts inside the clip, and over from the start at its end", arguments: [
        (4_000.0, 4_000),
        (2_000.0, 2_000),
        (1_999.0, 2_000),
        (0.0, 2_000),
        (6_899.0, 6_899),
        (6_950.0, 2_000),
        (7_000.0, 2_000),
        (12_000.0, 2_000),
    ])
    func playFrom(videoMs: Double, expected: Int) {
        #expect(ClipTimes.playFrom(stretch, videoMs: videoMs) == expected)
    }

    @Test("The player is held inside the clip")
    func hold() {
        #expect(ClipTimes.hold(stretch, videoMs: 4_000, loop: false, playing: true) == .stay)
        #expect(ClipTimes.hold(stretch, videoMs: 1_999, loop: false, playing: true) == .stay)
        #expect(ClipTimes.hold(stretch, videoMs: 500, loop: false, playing: false) == .seek(ms: 2_000))
        #expect(ClipTimes.hold(stretch, videoMs: 7_000, loop: false, playing: true) == .stop(atMs: 7_000))
        #expect(ClipTimes.hold(stretch, videoMs: 7_100, loop: true, playing: true) == .seek(ms: 2_000))
        #expect(ClipTimes.hold(stretch, videoMs: 7_100, loop: true, playing: false) == .stop(atMs: 7_000))
    }

    // MARK: - The list and links

    private static func clips(_ objects: [[String: Any]]) throws -> [VideoClipDTO] {
        try decodeList(["clips": objects]).clips
    }

    @Test("A linked clip is selected when the list arrives")
    func linkedClipSelected() throws {
        let model = VideoClipsModel(videoId: 42, linkedId: 6)
        #expect(model.awaitingLink)
        model.apply(try Self.clips([Self.clip(id: 5, startMs: 0, endMs: 1000), Self.clip(id: 6, startMs: 2000, endMs: 4000)]))
        #expect(!model.awaitingLink)
        #expect(!model.linkMissing)
        #expect(model.selected?.id == 6)
        #expect(model.selected?.bounds == ClipBounds(startMs: 2000, endMs: 4000))
    }

    @Test("A link to a clip the video doesn't have is not found")
    func linkedClipMissing() throws {
        let model = VideoClipsModel(videoId: 42, linkedId: 99)
        model.apply(try Self.clips([Self.clip(id: 5, startMs: 0, endMs: 1000)]))
        #expect(model.linkMissing)
        #expect(model.selected == nil)
    }

    @Test("Without a link nothing is selected, and Watch full video clears the selection")
    func selection() throws {
        let model = VideoClipsModel(videoId: 42)
        #expect(!model.awaitingLink)
        model.apply(try Self.clips([Self.clip(id: 5, startMs: 0, endMs: 1000)]))
        #expect(model.selected == nil)
        #expect(!model.linkMissing)
        model.select(5)
        #expect(model.selected?.id == 5)
        model.select(nil)
        #expect(model.selected == nil)
    }

    @Test("A fresh list without the selected clip drops the selection")
    func reloadDropsVanished() throws {
        let model = VideoClipsModel(videoId: 42, linkedId: 5)
        model.apply(try Self.clips([Self.clip(id: 5, startMs: 0, endMs: 1000)]))
        model.apply(try Self.clips([Self.clip(id: 6, startMs: 0, endMs: 1000)]))
        #expect(model.selected == nil)
        #expect(!model.linkMissing)
    }

    @Test("The list is asked for by video id")
    func loadsList() async throws {
        let server = FakeHTTPServer()
        server.route("rpc/ListVideoClips", respond: .json(["clips": [Self.clip(id: 5, startMs: 0, endMs: 1000)]]))
        let model = VideoClipsModel(videoId: 42, linkedId: 5, apiClient: server.apiClient())
        await model.load()
        #expect(model.phase == .loaded)
        #expect(model.selected?.id == 5)
        let request = try #require(server.requests(for: "rpc/ListVideoClips").first)
        let body = try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        #expect(body["videoId"] as? Int == 42)
    }

    @Test("A linked clip the server refuses is not found; a dropped connection is not")
    func loadFailures() async {
        let refused = FakeHTTPServer()
        refused.route("rpc/ListVideoClips", respond: .status(400, message: VideoClipRefusal.notFound))
        let notFound = VideoClipsModel(videoId: 42, linkedId: 5, apiClient: refused.apiClient())
        await notFound.load()
        #expect(notFound.phase == .failed)
        #expect(notFound.linkMissing)

        let offline = FakeHTTPServer()
        offline.route("rpc/ListVideoClips", respond: .offline())
        let dropped = VideoClipsModel(videoId: 42, linkedId: 5, apiClient: offline.apiClient())
        await dropped.load()
        #expect(dropped.phase == .failed)
        #expect(!dropped.linkMissing)
        #expect(dropped.awaitingLink)
    }

    @Test("A linked clip survives a transient list failure and retry")
    func linkedRetry() async throws {
        let server = FakeHTTPServer()
        server.routeSequence("rpc/ListVideoClips", [
            .offline(), .json(["clips": [Self.clip(id: 6, startMs: 2000, endMs: 4000)]])
        ])
        let model = VideoClipsModel(videoId: 42, linkedId: 6, apiClient: server.apiClient())
        await model.load()
        #expect(model.awaitingLink)
        await model.load()
        #expect(model.selected?.id == 6)
        #expect(!model.awaitingLink)
    }

    @Test("Every tap on the selected clip requests playback again")
    func repeatedSelection() throws {
        let model = VideoClipsModel(videoId: 42)
        model.apply(try Self.clips([Self.clip(id: 5, startMs: 0, endMs: 1000)]))
        model.select(5)
        let first = model.playRequest
        model.select(5)
        #expect(model.playRequest == first + 1)
        #expect(model.selected?.id == 5)
    }

    @Test("A shortened, unplayable clip remains listed but cannot select playback")
    func shortenedClip() throws {
        var record = Self.clip(id: 5, startMs: 1000, endMs: 1100)
        record["unplayable"] = true
        let model = VideoClipsModel(videoId: 42, linkedId: 5)
        model.apply(try Self.clips([record]))
        #expect(model.clips.count == 1)
        #expect(model.selected == nil)
        model.select(5)
        #expect(model.selected == nil)
    }

    @Test("A clip link opens the video with the clip selected")
    func clipLink() throws {
        let url = try #require(DeepLink.clipURL(videoId: 42, clipId: 6))
        #expect(url.absoluteString == AppConstants.defaultServerURL + "/view-photo/42?clip=6")
        #expect(DeepLink.parse(url: url) == .photo(remoteId: 42, clipId: 6))
    }
    @Test("Editor seeds cover short videos, both ends, and the last ten seconds")
    func editorSeeds() {
        #expect(ClipTimes.seed(playheadMs: 0, durationMs: 499) == nil)
        #expect(ClipTimes.seed(playheadMs: 0, durationMs: 3000) == ClipBounds(startMs: 0, endMs: 3000))
        #expect(ClipTimes.seed(playheadMs: 20_000, durationMs: 20_000) == ClipBounds(startMs: 10_000, endMs: 20_000))
        #expect(ClipTimes.lastSeconds(playheadMs: 0) == nil)
        #expect(ClipTimes.lastSeconds(playheadMs: 3000) == ClipBounds(startMs: 0, endMs: 3000))
        #expect(ClipTimes.lastSeconds(playheadMs: 12_000) == ClipBounds(startMs: 2000, endMs: 12_000))
    }

    @Test("Nudges respect the minimum and poster follows excluded boundaries")
    func editorBounds() {
        let bounds = ClipBounds(startMs: 1000, endMs: 1500)
        #expect(ClipTimes.nudge(bounds, edge: .start, direction: 1, durationMs: 3000) == bounds)
        #expect(ClipTimes.nudge(bounds, edge: .end, direction: -1, durationMs: 3000) == bounds)
        #expect(ClipTimes.nudge(bounds, edge: .end, direction: 1, durationMs: 1500) == bounds)
        #expect(ClipTimes.keepPosterInside(bounds, posterMs: 1500) == 1250)
        #expect(ClipTimes.choosePoster(bounds, videoMs: 2000) == 1499)
        let model = VideoClipsModel(videoId: 42)
        model.startDraft(ClipBounds(startMs: 0, endMs: 4000))
        model.movePoster(videoMs: 500)
        model.setEdge(.start, videoMs: 1000, durationMs: 4000)
        #expect(model.draft?.posterMs == 2500)
    }

    @Test("Create and update send exact fields and select the saved clip")
    func savesDrafts() async throws {
        let server = FakeHTTPServer()
        server.route("rpc/CreateVideoClip", respond: .json(["clip": Self.clip(id: 5, startMs: 2000, endMs: 4000, title: "Pick")]))
        server.route("rpc/UpdateVideoClip", respond: .json(["clip": Self.clip(id: 5, startMs: 2100, endMs: 4000, title: "Edited")]))
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        model.startDraft(ClipBounds(startMs: 2000, endMs: 4000))
        model.setTitle("Pick")
        model.movePoster(videoMs: 2500)
        #expect(server.allRequests.isEmpty)
        await model.save()
        #expect(model.draft == nil)
        #expect(model.selected?.id == 5)
        let create = try #require(server.requests(for: "rpc/CreateVideoClip").first)
        let payload = try #require(try JSONSerialization.jsonObject(with: create.body) as? [String: Any])
        #expect(payload["videoId"] as? Int == 42)
        #expect(payload["startMs"] as? Int == 2000)
        #expect(payload["endMs"] as? Int == 4000)
        #expect(payload["posterMs"] as? Int == 2500)
        #expect(payload["title"] as? String == "Pick")
        #expect(payload["personIds"] as? [Int] == [])
        let saved = try #require(model.selected)
        model.startEdit(saved, durationMs: 10_000)
        model.nudge(.start, direction: 1, durationMs: 10_000)
        model.setTitle("Edited")
        await model.save()
        #expect(model.selected?.id == saved.id)
        #expect(model.selected?.startMs == 2100)
        let update = try #require(server.requests(for: "rpc/UpdateVideoClip").first)
        let updated = try #require(try JSONSerialization.jsonObject(with: update.body) as? [String: Any])
        #expect(updated["id"] as? Int == saved.id)
        #expect(updated["revision"] as? Int == saved.revision)
    }

    @Test("Failed saves retain the draft for retry; stale reload fetches fresh clips")
    func saveFailureAndReload() async throws {
        let server = FakeHTTPServer()
        server.routeSequence("rpc/CreateVideoClip", [.offline(), .json(["clip": Self.clip(id: 5, startMs: 0, endMs: 1000)])])
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        model.startDraft(ClipBounds(startMs: 0, endMs: 1000))
        model.setTitle("Retain this")
        await model.save()
        #expect(model.draft?.title == "Retain this")
        #expect(model.error != nil)
        await model.save()
        let saved = try #require(model.selected)
        model.startEdit(saved, durationMs: 4000)
        server.route("rpc/UpdateVideoClip", respond: .status(400, message: VideoClipRefusal.changed))
        await model.save()
        #expect(model.stale)
        #expect(model.draft != nil)
        server.route("rpc/ListVideoClips", respond: .json(["clips": [Self.clip(id: 5, startMs: 100, endMs: 1100)]]))
        await model.reload()
        #expect(model.draft == nil)
        #expect(!model.stale)
        #expect(model.clips.first?.startMs == 100)
    }

    @Test("Cancel never writes, and delete sends the revision and preserves siblings")
    func cancelsAndDeletes() async throws {
        let server = FakeHTTPServer()
        server.route("rpc/DeleteVideoClip", respond: .json([:]))
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        model.apply(try Self.clips([Self.clip(id: 5, startMs: 0, endMs: 1000), Self.clip(id: 6, startMs: 500, endMs: 1500)]))
        let first = try #require(model.clips.first)
        model.startEdit(first, durationMs: 3000)
        model.setTitle("Cancelled")
        model.cancel()
        #expect(model.clips.first == first)
        #expect(server.allRequests.isEmpty)
        model.select(first.id)
        await model.delete(first)
        #expect(model.selected == nil)
        #expect(model.clips.map(\.id) == [6])
        let request = try #require(server.requests(for: "rpc/DeleteVideoClip").first)
        let body = try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        #expect(body["id"] as? Int == first.id)
        #expect(body["revision"] as? Int == first.revision)
    }

    @Test("An in-flight save cannot be cancelled or replaced by another draft")
    func savingKeepsDraft() async throws {
        let server = FakeHTTPServer()
        let gate = DispatchSemaphore(value: 0)
        let response = FakeHTTPServer.Response.json(["clip": Self.clip(id: 5, startMs: 0, endMs: 1000)])
        server.route("rpc/CreateVideoClip") { _ in
            _ = gate.wait(timeout: .now() + 5)
            return response
        }
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        model.startDraft(ClipBounds(startMs: 0, endMs: 1000))
        model.setTitle("Saving")
        let pending = Task { await model.save() }
        while !model.saving { await Task.yield() }
        model.cancel()
        model.startDraft(ClipBounds(startMs: 2000, endMs: 3000))
        #expect(model.draft?.title == "Saving")
        gate.signal()
        await pending.value
        #expect(model.draft == nil)
        #expect(model.selected?.id == 5)
    }

    // MARK: - People

    private static let choices: [[String: Any]] = [
        ["id": 2, "name": "Ben", "inCast": true],
        ["id": 1, "name": "Ava", "inCast": true],
        ["id": 9, "name": "Grandma"],
    ]

    private static func tagged(_ record: [String: Any], _ people: [(Int, String)]) -> [String: Any] {
        var record = record
        record["personIds"] = people.map(\.0)
        record["people"] = people.map { ["id": $0.0, "name": $0.1] }
        return record
    }

    @Test("A clip's people and the tagging choices decode, cast first as sent")
    func decodesPeople() throws {
        let list = try Self.decodeList([
            "clips": [Self.tagged(Self.clip(id: 5, startMs: 0, endMs: 1000), [(2, "Ben"), (1, "Ava")])],
            "people": Self.choices,
        ])
        let clip = try #require(list.clips.first)
        #expect(clip.personIds == [2, 1])
        #expect(clip.people.map(\.name) == ["Ben", "Ava"])
        #expect(clip.peopleText == "Ben, Ava")
        #expect(list.people.map(\.id) == [2, 1, 9])
        #expect(list.people.map(\.inCast) == [true, true, false])
    }

    @Test("Toggling a person tags them at the end or untags them")
    func togglePerson() {
        #expect(ClipTimes.togglePerson([3], 5) == [3, 5])
        #expect(ClipTimes.togglePerson([3, 5], 3) == [5])
        #expect(ClipTimes.peopleText([]) == "")
    }

    @Test("Loading keeps the tagging choices; a list without them keeps the ones known")
    func loadsChoices() async throws {
        let server = FakeHTTPServer()
        server.route("rpc/ListVideoClips", respond: .json(["clips": [Self.clip(id: 5, startMs: 0, endMs: 1000)], "people": Self.choices]))
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        await model.load()
        #expect(model.people.map(\.id) == [2, 1, 9])
        model.apply(try Self.clips([Self.clip(id: 6, startMs: 0, endMs: 1000)]))
        #expect(model.people.map(\.id) == [2, 1, 9])
    }

    @Test("A new clip is saved with the people picked")
    func createsTagged() async throws {
        let server = FakeHTTPServer()
        server.route("rpc/CreateVideoClip", respond: .json(["clip": Self.tagged(Self.clip(id: 5, startMs: 0, endMs: 1000), [(1, "Ava"), (9, "Grandma")])]))
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        model.startDraft(ClipBounds(startMs: 0, endMs: 1000))
        #expect(model.draft?.personIds == [])
        model.togglePerson(1)
        model.togglePerson(2)
        model.togglePerson(9)
        model.togglePerson(2)
        await model.save()
        let request = try #require(server.requests(for: "rpc/CreateVideoClip").first)
        let body = try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        #expect(body["personIds"] as? [Int] == [1, 9])
        #expect(model.selected?.peopleText == "Ava, Grandma")
    }

    @Test("Editing starts from the clip's people, and clearing them sends an empty list")
    func editsAndClearsPeople() async throws {
        let server = FakeHTTPServer()
        server.route("rpc/UpdateVideoClip", respond: .json(["clip": Self.clip(id: 5, startMs: 0, endMs: 1000)]))
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        model.apply(try Self.clips([Self.tagged(Self.clip(id: 5, startMs: 0, endMs: 1000), [(2, "Ben")])]), people: try Self.decodeList(["people": Self.choices]).people)
        let clip = try #require(model.clips.first)
        model.startEdit(clip, durationMs: 4000)
        #expect(model.draft?.personIds == [2])
        model.togglePerson(2)
        await model.save()
        let request = try #require(server.requests(for: "rpc/UpdateVideoClip").first)
        let body = try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        #expect(body["personIds"] as? [Int] == [])
        #expect(body["revision"] as? Int == clip.revision)
        #expect(model.clips.first?.people.isEmpty == true)
    }

    @Test("A tag edit that raced another is refused with Reload, which brings back their people")
    func staleTagEdit() async throws {
        let server = FakeHTTPServer()
        server.route("rpc/UpdateVideoClip", respond: .status(400, message: VideoClipRefusal.changed))
        server.route("rpc/ListVideoClips", respond: .json([
            "clips": [Self.tagged(Self.clip(id: 5, startMs: 0, endMs: 1000), [(1, "Ava")])],
            "people": Self.choices,
        ]))
        let model = VideoClipsModel(videoId: 42, apiClient: server.apiClient())
        model.apply(try Self.clips([Self.clip(id: 5, startMs: 0, endMs: 1000)]))
        model.startEdit(try #require(model.clips.first), durationMs: 4000)
        model.togglePerson(2)
        await model.save()
        #expect(model.stale)
        #expect(model.draft?.personIds == [2])
        await model.reload()
        #expect(model.draft == nil)
        #expect(model.clips.first?.personIds == [1])
        #expect(model.people.count == 3)
    }
}
