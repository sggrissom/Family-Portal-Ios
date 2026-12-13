import Foundation

/// A stretch of a video in milliseconds: `startMs` inclusive, `endMs` exclusive.
nonisolated struct ClipBounds: Equatable, Hashable, Sendable {
    var startMs: Int
    var endMs: Int
}

nonisolated enum ClipEdge: Sendable {
    case start
    case end
}

/// A port of frontend/lib/clipTimes.ts and the clip rules of frontend/components/VideoPlayer.tsx, so both clients bound a clip the same way.
nonisolated enum ClipTimes {
    /// A play pressed this close to the end starts the clip over rather than playing a sliver.
    static let replaySlackMs = 100
    /// How long a new clip is, when the video allows (`CLIP_SEED_MS`).
    static let seedMs = 10_000
    /// The shortest clip the server takes (`MIN_CLIP_MS`).
    static let minLengthMs = 500
    /// One tap of a nudge button (`NUDGE_MS`).
    static let nudgeMs = 100
    /// The server trims a title and keeps at most this many characters, counted as Unicode scalars.
    static let maxTitleLength = 120

    /// A new clip from the playhead: ten seconds, or to the end of the video, or the last ten seconds when the playhead is too near the end (`seedClip`). Nil for a video under half a second.
    static func seed(playheadMs: Double, durationMs: Int) -> ClipBounds? {
        guard durationMs >= minLengthMs else { return nil }
        let start = clamp(roundMs(playheadMs), 0, durationMs)
        if durationMs - start < minLengthMs {
            return ClipBounds(startMs: max(0, durationMs - seedMs), endMs: durationMs)
        }
        return ClipBounds(startMs: start, endMs: min(start + seedMs, durationMs))
    }

    /// The ten seconds up to the playhead (`clipLastSeconds`). Nil before half a second in, so the button is disabled there.
    static func lastSeconds(playheadMs: Double) -> ClipBounds? {
        let end = roundMs(playheadMs)
        guard end >= minLengthMs else { return nil }
        return ClipBounds(startMs: max(0, end - seedMs), endMs: end)
    }

    /// Moves one edge to `videoMs`, never past the other edge's half second or outside the video (`setBoundary`).
    static func setBoundary(_ clip: ClipBounds, edge: ClipEdge, videoMs: Double, durationMs: Int) -> ClipBounds {
        let ms = roundMs(videoMs)
        switch edge {
        case .start:
            return ClipBounds(startMs: clamp(ms, 0, clip.endMs - minLengthMs), endMs: clip.endMs)
        case .end:
            return ClipBounds(startMs: clip.startMs, endMs: clamp(ms, clip.startMs + minLengthMs, durationMs))
        }
    }

    /// One edge a tenth of a second earlier (`direction` -1) or later (1) (`nudge`). Returns the clip unchanged at a limit, which is when the button is disabled.
    static func nudge(_ clip: ClipBounds, edge: ClipEdge, direction: Int, durationMs: Int) -> ClipBounds {
        let current = edge == .start ? clip.startMs : clip.endMs
        return setBoundary(clip, edge: edge, videoMs: Double(current + direction * nudgeMs), durationMs: durationMs)
    }

    /// The middle of the clip (`defaultPosterMs`).
    static func defaultPoster(_ clip: ClipBounds) -> Int {
        clip.startMs + length(clip) / 2
    }

    /// The poster where it is while it stays inside the clip, else back to the middle (`keepPosterInside`).
    static func keepPosterInside(_ clip: ClipBounds, posterMs: Int) -> Int {
        posterMs >= clip.startMs && posterMs < clip.endMs ? posterMs : defaultPoster(clip)
    }

    /// A poster at `videoMs`, kept inside the clip (`choosePoster`).
    static func choosePoster(_ clip: ClipBounds, videoMs: Double) -> Int {
        clamp(roundMs(videoMs), clip.startMs, clip.endMs - 1)
    }

    /// The editor's readout: `m:ss.t`, or `h:mm:ss.t` from an hour, to the nearest tenth (`clipTime`).
    static func time(_ ms: Int) -> String {
        let tenths = Int((Double(ms) / 100).rounded())
        let seconds = tenths / 10
        let hours = seconds / 3600
        let minutes = (seconds / 60) % 60
        let rest = String(format: "%02d.%d", seconds % 60, tenths % 10)
        return hours > 0 ? String(format: "%d:%02d:", hours, minutes) + rest : "\(minutes):" + rest
    }

    /// "1 clip", "3 clips" (`clipCountText`).
    static func countText(_ count: Int) -> String {
        count == 1 ? "1 clip" : "\(count) clips"
    }

    /// The title as typed, cut at the server's limit.
    static func limitTitle(_ title: String) -> String {
        let scalars = title.unicodeScalars
        guard scalars.count > maxTitleLength else { return title }
        return String(String.UnicodeScalarView(scalars.prefix(maxTitleLength)))
    }

    static func length(_ clip: ClipBounds) -> Int {
        clip.endMs - clip.startMs
    }

    /// Clip time to video time, kept inside the clip (`toVideoMs`).
    static func toVideoMs(_ clip: ClipBounds, clipMs: Double) -> Double {
        clamp(Double(clip.startMs) + clipMs, Double(clip.startMs), Double(clip.endMs))
    }

    /// Video time to clip time, kept inside the clip (`toClipMs`).
    static func toClipMs(_ clip: ClipBounds, videoMs: Double) -> Double {
        clamp(videoMs - Double(clip.startMs), 0, Double(length(clip)))
    }

    /// The title, or the time range when there is none (`clipLabel`).
    static func label(title: String, bounds: ClipBounds) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return "\(VideoDuration.format(milliseconds: bounds.startMs))–\(VideoDuration.format(milliseconds: bounds.endMs))"
    }

    /// The names of the people in a clip, in the order they were tagged (`clipPeopleText`).
    static func peopleText(_ names: [String]) -> String {
        names.joined(separator: ", ")
    }

    /// Tags a person who isn't tagged, untags one who is (`toggleClipPerson`).
    static func togglePerson(_ personIds: [Int], _ personId: Int) -> [Int] {
        personIds.contains(personId) ? personIds.filter { $0 != personId } : personIds + [personId]
    }

    /// Where playback goes when asked to play or seek to `videoMs`: there if it is inside the clip, else the clip's start (`insideClip`). The last `replaySlackMs` count as the end, so play at the end replays.
    static func playFrom(_ clip: ClipBounds, videoMs: Double) -> Int {
        let lastPlayable = max(clip.startMs, clip.endMs - replaySlackMs)
        guard videoMs >= Double(clip.startMs), videoMs < Double(lastPlayable) else { return clip.startMs }
        return Int(videoMs.rounded())
    }

    /// What the player must do to stay inside the clip, seen at `videoMs` (`holdInside`).
    enum Hold: Equatable {
        case stay
        case seek(ms: Int)
        case stop(atMs: Int)
    }

    static func hold(_ clip: ClipBounds, videoMs: Double, loop: Bool, playing: Bool) -> Hold {
        // A frame's worth of slack: a seek to the start can land a hair before it.
        if videoMs < Double(clip.startMs) - 2 { return .seek(ms: clip.startMs) }
        if videoMs >= Double(clip.endMs) {
            return loop && playing ? .seek(ms: clip.startMs) : .stop(atMs: clip.endMs)
        }
        return .stay
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(max(value, low), high)
    }

    private static func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        min(max(value, low), high)
    }

    private static func roundMs(_ ms: Double) -> Int {
        Int(ms.rounded())
    }
}
