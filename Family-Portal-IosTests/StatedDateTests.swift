import Foundation
import Testing
@testable import Family_Portal_Ios

nonisolated private final class StatedDateFixtureBundle {}

/// The golden cases in StatedDateFixtures.json, copied verbatim from the web repo's frontend/lib/statedDateFixtures.json, which the Go and web tests also run, and the cases from statedDate.test.ts.
@Suite("Stated date")
struct StatedDateTests {

    nonisolated struct Age: Decodable {
        let at: String
        let months: Int?
        let about: Bool
    }

    nonisolated struct Case: Decodable {
        let date: StatedDate
        let label: String
        let first: String
        let last: String
        let ages: [Age]
    }

    nonisolated struct Fixtures: Decodable {
        let valid: [Case]
        let invalid: [StatedDate]
    }

    nonisolated static let fixtures: Fixtures = {
        let url = Bundle(for: StatedDateFixtureBundle.self).url(forResource: "StatedDateFixtures", withExtension: "json")!
        return try! JSONDecoder().decode(Fixtures.self, from: Data(contentsOf: url))
    }()

    nonisolated static func day(_ key: String) -> Date {
        ISO8601DateFormatter().date(from: "\(key)T00:00:00Z")!
    }

    @Test("Matches the shared fixtures", arguments: fixtures.valid.indices)
    func fixture(_ index: Int) throws {
        let f = Self.fixtures.valid[index]
        #expect(f.date.isValid)
        #expect(f.date.label == f.label)
        #expect(f.date.days?.first.key ?? "" == f.first)
        #expect(f.date.days?.last.key ?? "" == f.last)
        for age in f.ages {
            let got = f.date.age(on: Civil(Self.day(age.at)))
            #expect(got?.months == age.months)
            #expect(got?.about ?? false == age.about)
        }
    }

    @Test("Refuses dates that don't match their kind", arguments: fixtures.invalid.indices)
    func invalid(_ index: Int) {
        #expect(!Self.fixtures.invalid[index].isValid)
    }

    @Test("Only a full date has a day")
    func fullDate() {
        #expect(StatedDate(kind: .day, value: "1950-05-03").fullDate == Self.day("1950-05-03"))
        #expect(StatedDate(kind: .month, value: "1950-05").fullDate == nil)
        #expect(StatedDate(kind: .year, value: "1950").fullDate == nil)
    }

    @Test("Birth order goes by the earliest day, unknown last")
    func order() {
        let year = StatedDate(kind: .year, value: "1950")
        let day = StatedDate(kind: .day, value: "1950-01-01")
        let month = StatedDate(kind: .month, value: "1950-02")
        #expect(StatedDate.isEarlier(year, month) == true)
        #expect(StatedDate.isEarlier(month, day) == false)
        #expect(StatedDate.isEarlier(year, day) == nil)
        #expect(StatedDate.isEarlier(.unknown, year) == false)
        #expect(StatedDate.isEarlier(year, .unknown) == true)
        #expect(StatedDate.isEarlier(.unknown, .unknown) == nil)
    }

    // MARK: - Form

    @Test("A form reopens as it was saved", arguments: fixtures.valid.indices)
    func formRoundTrip(_ index: Int) {
        let date = Self.fixtures.valid[index].date
        #expect(StatedDateForm(date).stated == date)
    }

    @Test("A full date's month and year carry over when made less exact")
    func carriesOver() {
        var form = StatedDateForm(StatedDate(kind: .day, value: "1950-05-03"))
        form.setKind(.month)
        #expect(form.stated == StatedDate(kind: .month, value: "1950-05"))
        form.setKind(.around)
        #expect(form.stated == StatedDate(kind: .around, value: "1950"))
        form.setKind(.unknown)
        #expect(form.stated == .unknown)
    }

    @Test("Opening an incomplete date on a full one never fills in today")
    func neverFillsInToday() {
        var form = StatedDateForm(StatedDate(kind: .month, value: "1950-05"))
        form.setKind(.day)
        #expect(form.day == nil)
        #expect(!form.stated.isValid)
        #expect(form.suggestedDay().localRecordDay().recordDayKey == "1950-05-01")
    }

    @Test("A date that starts after today is in the future")
    func future() {
        let now = Self.day("2026-09-27").displayDay()
        func isFuture(_ kind: StatedDate.Kind, _ value: String) -> Bool {
            StatedDateForm(StatedDate(kind: kind, value: value)).isInFuture(now: now)
        }
        #expect(!isFuture(.day, "2026-09-27"))
        #expect(isFuture(.day, "2026-09-28"))
        #expect(!isFuture(.month, "2026-09"))
        #expect(isFuture(.month, "2026-10"))
        #expect(!isFuture(.year, "2026"))
        #expect(isFuture(.year, "2027"))
        #expect(!isFuture(.unknown, ""))
    }

    // MARK: - Ages today

    nonisolated static let notes: [(StatedDate, String)] = [
        (StatedDate(kind: .day, value: "2019-09-27"), "7y"),
        (StatedDate(kind: .month, value: "2023-05"), "3y 4m"),
        (StatedDate(kind: .month, value: "1950-05"), "76y"),
        (StatedDate(kind: .month, value: "2026-01"), "about 8m"),
        (StatedDate(kind: .month, value: "2026-09"), "< 1m"),
        (StatedDate(kind: .year, value: "1950"), "Born 1950"),
        (StatedDate(kind: .around, value: "1950"), "Born 1950"),
        (.unknown, ""),
    ]

    @Test("A list says what the family knows and no more", arguments: notes.indices)
    func note(_ index: Int) {
        let (birth, expected) = Self.notes[index]
        #expect(PersonAge.note(LifeDates(birth: birth), today: Self.day("2026-09-27")) == expected)
    }

    @Test("A due date counts down")
    func dueDate() {
        let due = LifeDates(birth: StatedDate(kind: .day, value: "2026-11-01"), isPregnancy: true)
        #expect(PersonAge.note(due, today: Self.day("2026-09-27")) == "Due in 5w")
        #expect(PersonAge.profileLine(due, today: Self.day("2026-09-27")) == "Due in 5w")
    }

    @Test("A profile gives the age and the birth date as known")
    func profileLine() {
        func line(_ kind: StatedDate.Kind, _ value: String) -> String {
            PersonAge.profileLine(LifeDates(birth: StatedDate(kind: kind, value: value)), today: Self.day("2026-09-27"))
        }
        let full = line(.day, "2023-05-02")
        #expect(full.hasPrefix("3 years 4 months · born "))
        #expect(full.contains("2023"))
        #expect(line(.month, "2026-01") == "About 8 months · born January 2026")
        #expect(line(.month, "2026-09") == "Newborn · born September 2026")
        #expect(line(.month, "1950-05") == "76 years · born May 1950")
        #expect(line(.year, "1950") == "Born 1950")
        #expect(line(.around, "1950") == "Born 1950")
        #expect(line(.unknown, "") == "")
    }
}

/// The cases from frontend/lib/recordAge.test.ts.
@Suite("Record age")
struct RecordAgeTests {

    private func age(_ kind: StatedDate.Kind, _ value: String, on day: String, _ style: RecordAge.Style = .short) -> String {
        RecordAge.text(LifeDates(birth: StatedDate(kind: kind, value: value)), recordTime: .exact(day: day), date: StatedDateTests.day(day), style: style)
    }

    @Test("Exact for a full birthday")
    func full() {
        #expect(age(.day, "2014-03-02", on: "2019-05-20") == "5 yr 2 mo")
        #expect(age(.day, "2014-03-02", on: "2019-05-20", .long) == "5 years 2 months")
        #expect(age(.day, "2014-03-02", on: "2014-09-10", .long) == "6 months, 8 days")
        #expect(age(.day, "2014-03-02", on: "2019-05-20", .years) == "5 yr")
        #expect(age(.day, "2014-03-02", on: "2015-05-20", .years) == "14 mo")
    }

    @Test("About a number of years when only a year is known")
    func year() {
        for kind in [StatedDate.Kind.year, .around] {
            for style in RecordAge.Style.allCases {
                #expect(age(kind, "1950", on: "1957-07-04", style) == "about 7")
            }
            #expect(age(kind, "1950", on: "1950-07-04") == "under 1")
        }
    }

    @Test("About for a month of birth only below two years")
    func month() {
        #expect(age(.month, "2020-02", on: "2020-02-20") == "under 1 mo")
        #expect(age(.month, "2020-02", on: "2020-02-20", .long) == "under 1 month")
        #expect(age(.month, "2020-02", on: "2021-05-20") == "about 15 mo")
        #expect(age(.month, "2020-02", on: "2021-05-20", .long) == "about 1 year 3 months")
        #expect(age(.month, "2020-02", on: "2022-05-20") == "2 yr 3 mo")
        #expect(age(.month, "2020-02", on: "2022-05-20", .long) == "2 years 3 months")
    }

    @Test("Nothing when it can't be known")
    func nothing() {
        #expect(age(.unknown, "", on: "1957-07-04") == "")
        #expect(age(.year, "1950", on: "1949-07-04") == "")
        #expect(RecordAge.text(nil, recordTime: nil, date: StatedDateTests.day("1957-07-04")) == "")
    }

    @Test("An approximate record keeps its own wording")
    func approximate() {
        var sometime = RecordTime()
        sometime.precision = "year"
        sometime.from = "1957"
        #expect(RecordAge.text(LifeDates(birth: StatedDate(kind: .year, value: "1950")), recordTime: sometime, date: StatedDateTests.day("1957-01-01")) == "")
    }
}
