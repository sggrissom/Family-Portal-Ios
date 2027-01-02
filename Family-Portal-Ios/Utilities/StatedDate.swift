import Foundation

/// A date as exactly as the family knows it — the port of backend/stated_date.go and frontend/lib/statedDate.ts.
/// Only a `day` is a full date; nothing may read a day out of the others.
nonisolated struct StatedDate: Codable, Equatable, Hashable, Sendable {
    nonisolated enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case day, month, year, around, unknown

        var id: String { rawValue }
    }

    var kind: Kind
    /// `YYYY-MM-DD`, `YYYY-MM` or `YYYY` by kind, and empty for `unknown`.
    var value: String

    static let unknown = StatedDate(kind: .unknown, value: "")

    private static let minYear = 1000

    init(kind: Kind, value: String) {
        self.kind = kind
        self.value = value
    }

    /// A full date, from a record date.
    init(day: Date) {
        self.init(kind: .day, value: day.recordDayKey)
    }

    /// A kind this build doesn't know decodes as an invalid date, so it is never mistaken for one the family left unknown.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? ""
        let value = try c.decodeIfPresent(String.self, forKey: .value) ?? ""
        if let known = Kind(rawValue: kind) {
            self.init(kind: known, value: value)
        } else {
            self.init(kind: .unknown, value: "\(kind) \(value)")
        }
    }

    /// The earliest and latest days the date allows, or `nil` when it is unknown or invalid.
    var days: (first: Civil, last: Civil)? {
        guard let parsed = Civil.parse(value),
              parsed.precision == (kind == .around ? Kind.year : kind).rawValue,
              parsed.start.year >= Self.minYear else { return nil }
        return (parsed.start, parsed.end.subtractingDay())
    }

    var isValid: Bool { kind == .unknown ? value.isEmpty : days != nil }

    var isYearOnly: Bool { kind == .year || kind == .around }

    /// The record date of a full date; `nil` for anything less exact.
    var fullDate: Date? {
        kind == .day ? days?.first.recordDate : nil
    }

    /// "May 3, 1950", "February 2020", "1950", "Around 1950", or nothing when unknown.
    var label: String {
        guard days != nil else { return "" }
        let label = RecordTime.civilLabel(value)
        return kind == .around ? "Around \(label)" : label
    }

    /// Whole months old on a day, counted from the earliest birth day allowed. `about` marks an age too uncertain to state plainly.
    func age(on day: Civil) -> (months: Int, about: Bool)? {
        guard let born = days?.first, born <= day else { return nil }
        let months = (day.year - born.year) * 12 + day.month - born.month - (day.day < born.day ? 1 : 0)
        return (months, isYearOnly || (kind == .month && months < 24))
    }

    /// Birth order by the earliest day each date allows, unknown last; `nil` when the dates don't decide.
    static func isEarlier(_ left: StatedDate, _ right: StatedDate) -> Bool? {
        switch (left.days?.first, right.days?.first) {
        case let (a?, b?): return a == b ? nil : a < b
        case (nil, nil): return nil
        case (nil, _): return false
        case (_, nil): return true
        }
    }
}

/// What someone types into `StatedDateFields`. It keeps what was entered for the other kinds, so only the chosen kind's fields count.
nonisolated struct StatedDateForm: Equatable, Sendable {
    private(set) var kind: StatedDate.Kind = .day
    /// A `DatePicker` selection in the device's zone. `nil` until someone picks a day: a date that isn't known is never shown as one.
    var day: Date?
    /// 1–12, or 0 until chosen.
    var month = 0
    var year = ""

    /// A new person's form, which opens on a full date.
    init(day: Date) {
        self.day = day
    }

    init(_ date: StatedDate) {
        kind = date.kind
        day = date.fullDate?.displayDay()
        if let first = date.days?.first {
            year = String(first.year)
            month = date.kind == .day || date.kind == .month ? first.month : 0
        }
    }

    var stated: StatedDate {
        let year = year.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .day: return day.map { StatedDate(day: $0.localRecordDay()) } ?? StatedDate(kind: .day, value: "")
        case .month: return StatedDate(kind: .month, value: "\(year)-\(String(format: "%02d", month))")
        case .year, .around: return StatedDate(kind: kind, value: year)
        case .unknown: return .unknown
        }
    }

    /// Carries a full date's month and year over to a less exact one.
    mutating func setKind(_ next: StatedDate.Kind) {
        if kind == .day, let day = day?.localRecordDay().recordDay {
            year = day.year.map(String.init) ?? ""
            month = day.month ?? 0
        }
        kind = next
    }

    /// Where the day picker opens once someone asks to choose a day: the start of what is known, otherwise today.
    func suggestedDay(now: Date = Date()) -> Date {
        for kind in [StatedDate.Kind.month, .year] {
            var known = self
            known.kind = kind
            if let first = known.stated.days?.first { return min(first.recordDate.displayDay(), now) }
        }
        return now
    }

    func isInFuture(now: Date = Date()) -> Bool {
        guard let first = stated.days?.first else { return false }
        return first > Civil(now.localRecordDay())
    }
}
