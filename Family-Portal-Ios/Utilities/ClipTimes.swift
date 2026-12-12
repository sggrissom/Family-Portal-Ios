import Foundation

/// A stretch of a video in milliseconds: `startMs` inclusive, `endMs` exclusive.
nonisolated struct ClipBounds: Equatable, Hashable, Sendable {
    var startMs: Int
    var endMs: Int
}

/// A port of frontend/lib/clipTimes.ts and the clip rules of frontend/components/VideoPlayer.tsx, so both clients bound a clip the same way.
nonisolated enum ClipTimes {
    /// A play pressed this close to the end starts the clip over rather than playing a sliver.
    static let replaySlackMs = 100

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
}
