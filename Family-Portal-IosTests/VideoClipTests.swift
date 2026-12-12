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
}
