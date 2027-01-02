import Foundation
import Testing
@testable import Family_Portal_Ios

/// The cases from frontend/lib/when.test.ts.
@Suite("When entry")
struct WhenEntryTests {

    private static let chicago = TimeZone(identifier: "America/Chicago")!

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = chicago
        return calendar
    }

    private static func local(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private static let now = local(2026, 9, 27, hour: 9, minute: 30)

    @Test("Today is sent as the local date, not the server's")
    func todayIsLocal() {
        #expect(WhenEntry().recordTime(now: Self.now, anchorPersonId: 7, calendar: Self.calendar) == .exact(day: "2026-09-27"))
    }

    @Test("A late evening is still today, even where UTC has moved on")
    func lateEveningIsStillToday() {
        let evening = Self.local(2026, 9, 27, hour: 22, minute: 45)
        #expect(WhenEntry().recordTime(now: evening, anchorPersonId: 7, calendar: Self.calendar).from == "2026-09-27")
    }

    @Test("Yesterday is a local date, across a month end")
    func yesterdayIsLocal() {
        let entry = WhenEntry(mode: .yesterday)
        #expect(entry.recordTime(now: Self.now, anchorPersonId: 7, calendar: Self.calendar).from == "2026-09-26")
        #expect(entry.recordTime(now: Self.local(2026, 3, 1), anchorPersonId: 7, calendar: Self.calendar).from == "2026-02-28")
    }

    @Test("A picked date is sent as is")
    func pickedDate() {
        let entry = WhenEntry(mode: .date, date: Self.local(2025, 12, 24))
        let rt = entry.recordTime(now: Self.now, anchorPersonId: 7, calendar: Self.calendar)
        #expect(rt.isExactDay)
        #expect(rt.from == "2025-12-24")
    }

    @Test("An age is the anchor's own: blank months a whole year of age, typed months month precision")
    func ageIsAnchored() {
        let year = WhenEntry(mode: .age, ageYears: 3).recordTime(now: Self.now, anchorPersonId: 7, calendar: Self.calendar)
        #expect([year.basis, year.precision] == ["age", "year"])
        #expect(year.anchorPersonId == 7 && year.ageYears == 3 && year.ageMonths == 0)
        let month = WhenEntry(mode: .age, ageYears: 3, ageMonths: 0).recordTime(now: Self.now, anchorPersonId: 7, calendar: Self.calendar)
        #expect(month.precision == "month")
    }

    @Test("A date or an age is needed when those are chosen")
    func problems() {
        #expect(WhenEntry().problem == nil)
        #expect(WhenEntry(mode: .date).problem == "Pick a date")
        #expect(WhenEntry(mode: .age).problem == "Enter an age in years")
        #expect(WhenEntry(mode: .age, ageYears: 2, ageMonths: 12).problem == "Months should be 0 to 11")
    }

    private static func record(_ year: Int, _ month: Int, _ day: Int) -> Date {
        ISO8601DateFormatter().date(from: String(format: "%04d-%02d-%02dT00:00:00Z", year, month, day))!
    }

    @Test("Today, yesterday and a picked date resolve to record dates of the local day")
    func resolvesToRecordDates() {
        let evening = Self.local(2026, 9, 27, hour: 22, minute: 45)
        #expect(WhenEntry().resolvedDate(birthday: nil, now: evening, calendar: Self.calendar) == Self.record(2026, 9, 27))
        #expect(WhenEntry(mode: .yesterday).resolvedDate(birthday: nil, now: evening, calendar: Self.calendar) == Self.record(2026, 9, 26))
        let picked = WhenEntry(mode: .date, date: Self.local(2025, 12, 24))
        #expect(picked.resolvedDate(birthday: nil, now: Self.now, calendar: Self.calendar) == Self.record(2025, 12, 24))
    }

    @Test("An age resolves against the birthday, and needs one")
    func ageResolves() {
        let birthday = Self.record(2020, 6, 15)
        let entry = WhenEntry(mode: .age, ageYears: 3, ageMonths: 2)

        #expect(entry.resolvedDate(birthday: birthday, now: Self.now, calendar: Self.calendar) == Self.record(2023, 8, 15))
        #expect(entry.resolvedDate(birthday: nil, now: Self.now, calendar: Self.calendar) == nil)
    }

    @Test("An entry with a problem resolves to nothing")
    func problemResolvesToNothing() {
        #expect(WhenEntry(mode: .date).resolvedDate(birthday: nil, now: Self.now) == nil)
    }

    @Test("An age that hasn't happened yet is refused, as the server does")
    func futureAge() {
        let born = ISO8601DateFormatter().date(from: "2022-06-15T00:00:00Z")!
        let now = ISO8601DateFormatter().date(from: "2026-09-27T18:00:00Z")!
        var entry = WhenEntry()
        entry.mode = .age
        entry.ageYears = 4
        entry.ageMonths = 0
        #expect(entry.problem(birthday: born, now: now) == nil)
        entry.ageYears = 5
        #expect(entry.problem(birthday: born, now: now) == "That age hasn't happened yet")
        #expect(entry.problem(birthday: nil, now: now) == "Add a full birthday to date this by age")
    }
}
