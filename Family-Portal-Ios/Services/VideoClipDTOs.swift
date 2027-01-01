import Foundation

// Video clips (backend/video_clips.go; the contract is docs/mobile-api.md § Video clips). Online only, never cached or queued.

/// The server's refusals, worded exactly as backend/video_clips.go words them.
nonisolated enum VideoClipRefusal {
    static let notFound = "Clip not found or access denied"
    static let changed = "Someone else changed this clip after you opened it. Reload to see their changes."
    static let videoNotReady = "Clips can only be made once the video is ready to play"
}

/// A named stretch of one video, played from the video's own link. Times are milliseconds from the start of the video; `endMs` is exclusive and `posterMs` lies inside.
nonisolated struct VideoClipDTO: Decodable, Sendable, Equatable, Identifiable {
    let id: Int
    @OrZero var familyId: Int
    let sourceImageId: Int
    let startMs: Int
    let endMs: Int
    @OrZero var posterMs: Int
    /// Empty means "show the time range".
    @OrZero var title: String
    /// The people in the clip, in the order they were tagged; empty when untagged.
    @OrZero var personIds: [Int]
    @OrZero var people: [VideoClipPersonDTO]
    @OrZero var createdBy: Int
    /// Who added it, for display.
    @OrZero var createdByName: String
    var createdAt: Date? = nil
    var updatedAt: Date? = nil
    @OrZero var revision: Int
    /// The poster frame, relative to the API origin; empty until the server has made it. Changes with the poster, so it caches.
    @OrZero var thumbUrl: String
    /// The video came out shorter after processing again and left this clip under half a second: list it, don't play it.
    @OrZero var unplayable: Bool

    var bounds: ClipBounds { ClipBounds(startMs: startMs, endMs: endMs) }
    var label: String { ClipTimes.label(title: title, bounds: bounds) }
    var peopleText: String { ClipTimes.peopleText(people.map(\.name)) }
}

nonisolated struct VideoClipPersonDTO: Decodable, Sendable, Equatable, Identifiable {
    let id: Int
    @OrZero var name: String
}

/// Someone who can be tagged on a video's clips; `inCast` marks the cast of the performance the video is attached to.
nonisolated struct ClipPersonChoiceDTO: Decodable, Sendable, Equatable, Identifiable {
    let id: Int
    @OrZero var name: String
    @OrZero var inCast: Bool
    @OrZero var extended: Bool = false

    /// The cast is offered first whoever they are to the family.
    var pickable: PickablePerson<Int> {
        PickablePerson(id: id, name: name, isExtended: extended && !inCast)
    }
}

nonisolated struct ListVideoClipsRequestDTO: Encodable, Sendable {
    let videoId: Int
}

/// Clips in start order, ties by id; `people` are the tagging choices, the cast first.
nonisolated struct ListVideoClipsResponseDTO: Decodable, Sendable {
    @OrZero var clips: [VideoClipDTO]
    @OrZero var people: [ClipPersonChoiceDTO]
}

nonisolated struct CreateVideoClipRequestDTO: Encodable, Sendable, Equatable {
    let videoId: Int
    let startMs: Int
    let endMs: Int
    let posterMs: Int
    let title: String
    let personIds: [Int]
}

/// `revision` is the one last read; a stale one is refused with `VideoClipRefusal.changed`.
nonisolated struct UpdateVideoClipRequestDTO: Encodable, Sendable, Equatable {
    let id: Int
    let revision: Int
    let startMs: Int
    let endMs: Int
    let posterMs: Int
    let title: String
    /// Replaces the clip's people; `[]` clears them.
    let personIds: [Int]
}

nonisolated struct DeleteVideoClipRequestDTO: Encodable, Sendable, Equatable {
    let id: Int
    let revision: Int
}

/// What `CreateVideoClip` and `UpdateVideoClip` answer with.
nonisolated struct VideoClipResponseDTO: Decodable, Sendable {
    let clip: VideoClipDTO
}
