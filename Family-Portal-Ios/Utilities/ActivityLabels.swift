import Foundation

/// Vocabulary for the activities UI, keyed by `Activity.kind`. A port of `frontend/pages/activities/labels.ts`.
/// Nothing in `backend/` knows the word "routine" or "competition", so this map is the only place the domain word comes back. The view layer must never hardcode one.
nonisolated struct ActivityLabels: Equatable, Sendable {
    let event: String
    let eventPlural: String
    let entry: String
    let entryPlural: String
    let appearance: String
    let appearancePlural: String
    let roster: String

    static let dance = ActivityLabels(
        event: "Competition",
        eventPlural: "Competitions",
        entry: "Routine",
        entryPlural: "Routines",
        appearance: "Performance",
        appearancePlural: "Performances",
        roster: "Dancers"
    )

    /// The event is the weekend tournament and the appearance is one game in it, so they can't share a word.
    static let sport = ActivityLabels(
        event: "Event",
        eventPlural: "Events",
        entry: "Team",
        entryPlural: "Teams",
        appearance: "Game",
        appearancePlural: "Games",
        roster: "Players"
    )

    static let generic = ActivityLabels(
        event: "Event",
        eventPlural: "Events",
        entry: "Entry",
        entryPlural: "Entries",
        appearance: "Appearance",
        appearancePlural: "Appearances",
        roster: "Members"
    )

    static let theater = ActivityLabels(
        event: "Event",
        eventPlural: "Events",
        entry: "Production",
        entryPlural: "Productions",
        appearance: "Showing",
        appearancePlural: "Showings",
        roster: "Cast and crew"
    )

    func forPerformanceEvent() -> ActivityLabels {
        ActivityLabels(event: "Performance", eventPlural: "Performances", entry: entry,
                       entryPlural: entryPlural, appearance: appearance,
                       appearancePlural: appearancePlural, roster: roster)
    }

    /// Unknown kinds fall to generic, the same fallback `normalizeActivityKind` applies on write.
    static func forKind(_ kind: String) -> ActivityLabels {
        switch kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case ActivityKind.dance: return .dance
        case ActivityKind.sport: return .sport
        case ActivityKind.theater: return .theater
        default: return .generic
        }
    }
}

/// The `Activity.kind` values the backend normalizes to (`normalizeActivityKind`, backend/activity_procs.go).
nonisolated enum ActivityKind {
    static let dance = "dance"
    static let sport = "sport"
    static let generic = "generic"

    static let theater = "theater"

    static let all = [dance, sport, theater, generic]

    static func symbol(_ kind: String) -> String {
        switch kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case dance: return "figure.dance"
        case sport: return "sportscourt"
        case theater: return "theatermasks"
        default: return "star"
        }
    }

    static func displayName(_ kind: String) -> String {
        switch kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case dance: return "Dance"
        case sport: return "Sport"
        case theater: return "Theater"
        default: return "Other"
        }
    }
}
