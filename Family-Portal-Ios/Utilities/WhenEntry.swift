import Foundation

/// The four ways a record's date is given — a port of `frontend/lib/when.ts`, so the "Today ▾" control offers the same choices and validates them the same way on both clients.
enum WhenMode: String, CaseIterable, Identifiable, Sendable {
    case today
    case yesterday
    case date
    case age

    var id: String { rawValue }

    var label: String {
        switch self {
        case .today: return Copy.when.today
        case .yesterday: return Copy.when.yesterday
        case .date: return Copy.when.pickDate
        case .age: return Copy.when.byAge
        }
    }
}

/// What the user has chosen so far. `date` and the age fields only mean something in their own mode, and are kept while another mode is showing so switching back does not lose them.
struct WhenEntry: Equatable, Sendable {
    var mode: WhenMode = .today
    var date: Date?
    var ageYears: Int?
    var ageMonths: Int?

    /// Why the entry cannot be saved yet, or `nil`. Mirrors `whenProblem`, including its wording.
    var problem: String? {
        switch mode {
        case .today, .yesterday:
            return nil
        case .date:
            return date == nil ? "Pick a date" : nil
        case .age:
            guard let ageYears, ageYears >= 0 else { return "Enter an age in years" }
            let months = ageMonths ?? 0
            return (0...11).contains(months) ? nil : "Months should be 0 to 11"
        }
    }

    /// `problem`, plus an age with no full birthday to count from, or one that lands after today. The server refuses both.
    func problem(birthday: Date?, now: Date = Date()) -> String? {
        if let problem = self.problem { return problem }
        if mode == .age, birthday == nil { return Copy.when.needsFullBirthday }
        guard mode == .age, let resolved = resolvedDate(birthday: birthday, now: now),
              resolved > now.localRecordDay() else { return nil }
        return Copy.when.ageInFuture
    }

    /// The label on the menu: the mode's own name for Today and Yesterday, the chosen date or age once there is one.
    var menuLabel: String {
        switch mode {
        case .today: return Copy.when.today
        case .yesterday: return Copy.when.yesterday
        case .date:
            return date.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? Copy.when.pickDate
        case .age:
            guard let years = ageYears else { return Copy.when.byAge }
            return AgeSteps.ageTitle((years * 12) + (ageMonths ?? 0))
        }
    }

    /// Mirrors `whenSubmit` for a measurement or interview: Today and Yesterday are the **device's** calendar days, never the server's, and an age is the anchor's own — blank months a whole year of age, typed months month precision.
    func recordTime(now: Date, anchorPersonId: Int, calendar: Calendar = .current) -> RecordTime {
        switch mode {
        case .today:
            return .exact(day: Self.localDateString(now, calendar: calendar))
        case .yesterday:
            let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
            return .exact(day: Self.localDateString(yesterday, calendar: calendar))
        case .date:
            return .exact(day: date.map { Self.localDateString($0, calendar: calendar) } ?? "")
        case .age:
            var rt = RecordTime()
            rt.basis = "age"
            rt.precision = ageMonths == nil ? "year" : "month"
            rt.anchorPersonId = anchorPersonId
            rt.ageYears = ageYears ?? 0
            rt.ageMonths = ageMonths ?? 0
            return rt
        }
    }

    /// The record date (see `Date.recordDay`) to store and send. A measurement's age is resolved here against the birthday and sent as its exact day, because the record has to exist locally before the server answers. Foundation's `Calendar` clamps a short month the way the server does, so both land on the same day.
    /// `nil` when the entry has a problem, or is an age with no birthday to count from.
    func resolvedDate(birthday: Date?, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard problem == nil else { return nil }
        switch mode {
        case .today:
            return now.localRecordDay(in: calendar.timeZone)
        case .yesterday:
            return calendar.date(byAdding: .day, value: -1, to: now)?.localRecordDay(in: calendar.timeZone)
        case .date:
            return date?.localRecordDay(in: calendar.timeZone)
        case .age:
            guard let birthday else { return nil }
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = .gmt
            return utc.date(
                byAdding: DateComponents(year: ageYears ?? 0, month: ageMonths ?? 0),
                to: birthday.recordDate
            )
        }
    }

    /// `localDateString` in when.ts: the calendar day in the device's zone.
    static func localDateString(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
