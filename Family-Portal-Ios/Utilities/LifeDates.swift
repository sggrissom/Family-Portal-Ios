import Foundation

/// When someone was born and, if they have died, when — the port of the death rules in frontend/lib/statedDate.ts and lifeDates.ts.
/// Anything that words or counts an age on a day goes through here, so it stops at the death.
nonisolated struct LifeDates: Equatable, Hashable, Sendable {
    /// For an expected baby, the due date.
    var birth: StatedDate = .unknown
    var isPregnancy = false
    /// `nil` for the living; `unknown` for someone who has died, nobody has said when.
    var death: StatedDate?

    var hasDied: Bool { death != nil }

    /// What an age counts from: nothing for an expected baby or an unknown birth date.
    var anchorBirth: StatedDate? {
        isPregnancy || birth.kind == .unknown ? nil : birth
    }

    /// The exact birthday that charts, comparisons and reminders count from.
    var fullBirthday: Date? {
        isPregnancy ? nil : birth.fullDate
    }

    /// Whether a record date is certainly after the death, so they have no age on it — `diedBefore`.
    func isAfterDeath(_ day: Date) -> Bool {
        guard let last = death?.days?.last else { return false }
        return Civil(day) > last
    }

    /// The full birthday to count an age on `day` from; `nil` when there is none or they had died by then — `agedOn`.
    func birthday(on day: Date) -> Date? {
        isAfterDeath(day) ? nil : fullBirthday
    }

    /// Today, or the day their age stopped.
    func lastAgedDay(_ today: Date = Date().localRecordDay()) -> Date {
        guard isAfterDeath(today), let last = death?.days?.last else { return today }
        return last.recordDate
    }

    /// The last day they are known to have been alive, up to a limit: the earliest day the death allows, or `nil` when nobody knows when they died — `lastKnownDay`.
    func lastKnownDay(_ limit: Date) -> Date? {
        guard let death else { return limit }
        return death.days.map { min($0.first.recordDate, limit) }
    }

    /// Under eighteen today, or when they died.
    func isChild(_ today: Date = Date().localRecordDay()) -> Bool {
        guard let birthday = fullBirthday else { return false }
        return Civil(birthday).wholeMonths(to: Civil(lastAgedDay(today))) < 18 * 12
    }

    /// The years known for someone who has died, like "1931–2004".
    var years: String {
        func year(_ date: StatedDate?) -> String { (date?.days?.first.year).map(String.init) ?? "" }
        return Copy.death.years(born: year(birth), died: year(death))
    }

    /// The dates of someone who has died, where they say more than the years do — `lifeDetails`.
    var details: [String] {
        guard let death else { return [] }
        func exact(_ date: StatedDate) -> String { date.label.replacingOccurrences(of: "Around", with: "around") }
        let bornOn = birth.kind == .year ? "" : exact(birth)
        let diedOn = death.kind == .year && bornOn.isEmpty ? "" : exact(death)
        let age = ageAtDeath.contains("month") ? ageAtDeath : ageAtDeath.replacingOccurrences(of: " years?$", with: "", options: .regularExpression)
        let born = Copy.person.born(bornOn)
        return [
            bornOn.isEmpty ? "" : born.prefix(1).uppercased() + born.dropFirst(),
            diedOn.isEmpty ? "" : Copy.death.died(diedOn, age: age == Self.underOneMonth ? "" : age),
        ].filter { !$0.isEmpty }
    }

    /// "73 years", "about 73 years" when the dates leave a year's doubt, or empty when they don't say — `ageAtDeath` in backend/death.go.
    var ageAtDeath: String {
        guard let born = birth.days, let died = death?.days, died.first >= born.last else { return "" }
        let most = born.first.wholeMonths(to: died.last)
        let oldest = Self.ageText(months: most)
        if oldest == Self.ageText(months: born.last.wholeMonths(to: died.first)) { return oldest }
        return most < 24 ? "" : "about \(oldest)"
    }

    private static let underOneMonth = "< 1 month"

    private static func ageText(months: Int) -> String {
        if months <= 0 { return underOneMonth }
        if months < 12 { return months == 1 ? "1 month" : "\(months) months" }
        return months < 24 ? "1 year" : "\(months / 12) years"
    }
}

/// What someone enters into `DeathSection`.
nonisolated struct DeathForm: Equatable, Sendable {
    var died: Bool
    var date: StatedDateForm

    init(_ death: StatedDate? = nil) {
        died = death != nil
        date = StatedDateForm(death ?? .unknown)
    }

    /// What to save. An expected baby is never saved as having died, whatever was ticked before.
    func death(isPregnancy: Bool) -> StatedDate? {
        died && !isPregnancy ? date.stated : nil
    }

    /// What the server would refuse, caught here since a queued save would only fail later.
    func problem(birth: StatedDate, now: Date = Date()) -> String? {
        guard died else { return nil }
        if date.isInFuture(now: now) { return Copy.death.inFuture }
        if let born = birth.days?.first, let last = date.stated.days?.last, last < born { return Copy.death.beforeBirth }
        return nil
    }

    func canSave(birth: StatedDate, isPregnancy: Bool, now: Date = Date()) -> Bool {
        guard died, !isPregnancy else { return true }
        return date.stated.isValid && problem(birth: birth, now: now) == nil
    }

    /// Whether to ask about a new person: only someone who could be 18 or over, going by the form so far — `mayBeAdult`.
    static func isOffered(birth: StatedDate, isPregnancy: Bool, today: Date = Date().localRecordDay()) -> Bool {
        if isPregnancy { return false }
        guard let born = birth.days?.first else { return birth.kind != .day }
        return born.wholeMonths(to: Civil(today)) >= 18 * 12
    }
}
