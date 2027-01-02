import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

/// "2004", "~2004", "2004-06", "2004-06-09" or "" for unknown.
private nonisolated func stated(_ value: String) -> StatedDate {
    if value.hasPrefix("~") { return StatedDate(kind: .around, value: String(value.dropFirst())) }
    let kinds: [StatedDate.Kind] = [.unknown, .year, .month, .day]
    return StatedDate(kind: kinds[value.isEmpty ? 0 : value.split(separator: "-").count], value: value)
}

private nonisolated func life(_ born: String, _ died: String) -> LifeDates {
    LifeDates(birth: stated(born), death: stated(died))
}

private nonisolated func day(_ value: String) -> Date {
    stated(value).fullDate!
}

/// The cases about someone who has died from frontend/lib/statedDate.test.ts and recordAge.test.ts.
@Suite("Life dates")
struct LifeDatesTests {

    @Test("The years known stand in place of an age", arguments: [
        ("1931-03-04", "2004-06", "1931–2004"),
        ("~1931", "2004", "1931–2004"),
        ("2001-03-04", "2001-08-20", "2001"),
        ("1931", "", "Born 1931, has died"),
        ("", "2004", "Died 2004"),
        ("", "", "Has died"),
    ])
    func years(_ born: String, _ died: String, _ expected: String) {
        #expect(PersonAge.note(life(born, died), today: day("2026-09-27")) == expected)
        #expect(PersonAge.profileLine(life(born, died), today: day("2026-09-27")) == expected)
    }

    @Test("The dates show only where they add to the years", arguments: [
        ("1931", "2004", ""),
        ("1931-03-04", "2004-06", "Born Mar 4, 1931 · Died June 2004, aged 73"),
        ("1931", "~2004", "Died around 2004, aged about 73"),
        ("2001-03-04", "2001-08-20", "Born Mar 4, 2001 · Died Aug 20, 2001, aged 5 months"),
        ("", "", ""),
    ])
    func details(_ born: String, _ died: String, _ expected: String) {
        #expect(life(born, died).details.joined(separator: " · ") == expected)
    }

    @Test("Ages stop only on days certainly after the death")
    func stops() {
        #expect(!life("1931", "2004-06").isAfterDeath(day("2004-06-30")))
        #expect(life("1931", "2004-06").isAfterDeath(day("2004-07-01")))
        #expect(!life("1931", "").isAfterDeath(day("2026-01-01")))
        #expect(!LifeDates(birth: stated("1931")).isAfterDeath(day("2026-01-01")))
        #expect(life("1931", "2004").lastAgedDay(day("2026-09-27")) == day("2004-12-31"))
        #expect(LifeDates(birth: stated("1931")).lastAgedDay(day("2026-09-27")) == day("2026-09-27"))
    }

    @Test("The last day known alive is the earliest the death allows")
    func lastKnown() {
        let today = day("2026-09-27")
        #expect(life("1931", "2004-06").lastKnownDay(today) == day("2004-06-01"))
        #expect(life("1931", "2027").lastKnownDay(today) == today)
        #expect(life("1931", "").lastKnownDay(today) == nil)
        #expect(LifeDates(birth: stated("1931")).lastKnownDay(today) == today)
    }

    @Test("A record after the death has no age")
    func recordAge() {
        func age(_ died: String, on value: String) -> String {
            RecordAge.text(life("1931-03-04", died), recordTime: .exact(day: value), date: day(value), style: .years)
        }
        #expect(age("2004-06", on: "2004-06-30") == "73 yr")
        #expect(age("2004-06", on: "2004-07-01") == "")
        #expect(age("", on: "2004-07-01") == "73 yr")
    }

    @Test("A child who has died stays one")
    func child() {
        #expect(life("2001-03-04", "2001-08-20").isChild(day("2026-09-27")))
        #expect(!LifeDates(birth: stated("2001-03-04")).isChild(day("2026-09-27")))
        #expect(!life("2001", "2001").isChild(day("2026-09-27")))
    }

    // MARK: - Entering

    @Test("The mark and date survive the form", arguments: ["", "2004", "~2004", "2004-06", "2004-06-09"])
    func formRoundTrip(_ died: String) {
        #expect(DeathForm(stated(died)).death(isPregnancy: false) == stated(died))
    }

    @Test("The mark can be taken off, and an expected baby never has it")
    func formRemoval() {
        var form = DeathForm(stated("2004"))
        #expect(form.death(isPregnancy: true) == nil)
        form.died = false
        #expect(form.death(isPregnancy: false) == nil)
        #expect(DeathForm().death(isPregnancy: false) == nil)
    }

    @Test("It is only asked about someone who could be an adult", arguments: [
        (stated("2008-09-27"), true),
        (stated("2008-09-28"), false),
        (stated("~1950"), true),
        (stated(""), true),
        (StatedDate(kind: .year, value: ""), true),
        (StatedDate(kind: .day, value: ""), false),
    ])
    func offered(_ birth: StatedDate, _ expected: Bool) {
        #expect(DeathForm.isOffered(birth: birth, isPregnancy: false, today: day("2026-09-27")) == expected)
        #expect(!DeathForm.isOffered(birth: birth, isPregnancy: true, today: day("2026-09-27")))
    }

    @Test("What the server would refuse is caught before saving")
    func problems() {
        let now = day("2026-09-27").addingTimeInterval(12 * 3600)
        func problem(_ born: String, _ died: String) -> String? {
            DeathForm(stated(died)).problem(birth: stated(born), now: now)
        }
        #expect(problem("1931", "2004") == nil)
        #expect(problem("1931", "1931") == nil)
        #expect(problem("1931", "") == nil)
        #expect(problem("1931-03-04", "1931-02") == Copy.death.beforeBirth)
        #expect(problem("1931", "2027") == Copy.death.inFuture)
        #expect(!DeathForm(stated("1930")).canSave(birth: stated("1931"), isPregnancy: false, now: now))
        #expect(!DeathForm(StatedDate(kind: .year, value: "20")).canSave(birth: stated("1931"), isPregnancy: false, now: now))
        #expect(DeathForm(stated("")).canSave(birth: stated("1931"), isPregnancy: false, now: now))
    }
}

/// Deaths from the server to the store and back, and the places that stop at one.
@MainActor
@Suite("Deaths")
struct DeathTests {

    private static func dto(died: Bool?, statedDeath: [String: String]?) throws -> PersonDTO {
        try APIClient.decode(PersonDTO.self, from: Fixture.data(
            Fixture.person(id: 12, birthday: "1931-03-04T00:00:00Z", died: died, statedDeath: statedDeath)
        ))
    }

    private static func body(_ harness: TestSync.Harness, _ path: String) throws -> [String: Any] {
        let request = try #require(harness.server.requests(for: path).first)
        return try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: Any])
    }

    // MARK: - Reading the server

    @Test("A death is stored as stated")
    func reads() throws {
        let person = applied(try Self.dto(died: true, statedDeath: ["kind": "month", "value": "2004-06"]))
        #expect(person.death == stated("2004-06"))
        #expect(person.hasDied)

        applyPersonDTO(try Self.dto(died: true, statedDeath: ["kind": "unknown", "value": ""]), to: person)
        #expect(person.death == .unknown)

        applyPersonDTO(try Self.dto(died: false, statedDeath: ["kind": "unknown", "value": ""]), to: person)
        #expect(person.death == nil)
        #expect(Person.recordsDeaths([person]))
    }

    @Test("An older server says nothing about deaths, so they aren't offered")
    func olderServer() throws {
        let person = applied(try Self.dto(died: nil, statedDeath: nil))
        #expect(person.died == nil)
        #expect(!person.hasDied)
        #expect(!Person.recordsDeaths([person]))
        #expect(Person.recordsDeaths([]))
    }

    // MARK: - Sending

    @Test("A death entered offline is sent with the new person")
    func adds() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = Person(name: "Nana", gender: .female)
        person.birth = stated("1931")
        person.death = stated("2004-06")
        harness.context.insert(person)
        try harness.context.save()
        harness.server.route("rpc/AddPerson", respond: .json([
            "person": Fixture.person(id: 12, statedBirth: ["kind": "year", "value": "1931"], died: true, statedDeath: ["kind": "month", "value": "2004-06"])
        ]))

        try await harness.service.addPerson(person)
        harness.monitor.isConnected = true
        await harness.service.processQueue()

        let body = try Self.body(harness, "rpc/AddPerson")
        #expect(body["died"] as? Bool == true)
        #expect(body["statedDeath"] as? [String: String] == ["kind": "month", "value": "2004-06"])
        #expect(person.death == stated("2004-06"))
    }

    private static func edited(died: Bool?, statedDeath: [String: String]? = nil, deathChanged: Bool = false, _ change: (Person) -> Void) async throws -> [String: Any] {
        let harness = try TestSync.harness(connected: false)
        let person = applied(try dto(died: died, statedDeath: statedDeath))
        person.remoteId = "12"
        harness.context.insert(person)
        try harness.context.save()
        harness.server.route("rpc/UpdatePerson", respond: .json(["person": Fixture.person(id: 12)]))

        change(person)
        try await harness.service.updatePerson(person, deathChanged: deathChanged)
        harness.monitor.isConnected = true
        await harness.service.processQueue()
        return try body(harness, "rpc/UpdatePerson")
    }

    @Test("Taking the mark off is sent")
    func clears() async throws {
        let body = try await Self.edited(died: true, statedDeath: ["kind": "year", "value": "2004"], deathChanged: true) { $0.death = nil }
        #expect(body["died"] as? Bool == false)
        #expect(body["statedDeath"] == nil)
    }

    @Test("Renaming someone says nothing about a death, whatever this device holds", arguments: [
        (nil, nil),
        (false, ["kind": "unknown", "value": ""]),
        (true, ["kind": "year", "value": "2004"]),
        (true, ["kind": "season", "value": "2004-spring"]),
    ] as [(Bool?, [String: String]?)])
    func renames(_ died: Bool?, _ statedDeath: [String: String]?) async throws {
        let body = try await Self.edited(died: died, statedDeath: statedDeath) { $0.name = "Nan" }
        #expect(body["name"] as? String == "Nan")
        #expect(body["died"] == nil)
        #expect(body["statedDeath"] == nil)
    }

    @Test("Operations queued by an earlier build still decode")
    func olderPayloads() throws {
        let create = try JSONDecoder().decode(CreatePersonPayload.self, from: Data(#"{"name":"Rowan","gender":0,"birthdate":"2019-08-04","stated":0}"#.utf8))
        #expect(create.died == nil)
        let update = try JSONDecoder().decode(UpdatePersonPayload.self, from: Data(#"{"name":"Rowan","gender":0,"birthdate":"2019-08-04"}"#.utf8))
        #expect(update.died == nil)
        #expect(update.statedDeath == nil)
    }

    // MARK: - Where ages stop

    @Test("Birthdays stop at the death")
    func birthdays() {
        let kid = DaySummaryTests.person("Kid", born: "2010-05-02T00:00:00Z")
        kid.death = stated("2013-08")
        let days = DaySummaries.birthdaysBetween([kid], from: "2010-01-01", to: "2026-09-27")
        #expect(days.keys.sorted() == ["2011-05-02", "2012-05-02", "2013-05-02"])
    }

    @Test("A measurement entered from after the death has no age, and isn't charted")
    func measurements() {
        let kid = DaySummaryTests.person("Kid", born: "2010-05-02T00:00:00Z")
        kid.death = stated("2013-08")
        let before = DaySummaryTests.growth(kid, .weight, 30, "2013-05-02T00:00:00Z")
        let after = DaySummaryTests.growth(kid, .weight, 31, "2013-09-01T00:00:00Z")

        #expect(kid.age(on: before.date) == "3 years")
        #expect(kid.age(on: after.date) == nil)
        #expect(MeasurementConversion.ageMonths(of: before) != nil)
        #expect(MeasurementConversion.ageMonths(of: after) == nil)
        #expect(AgeChart.chartPoints([before, after], life: kid.life, type: .weight).map(\.id) == [before.id])
        #expect(GrowthComparison.Candidate(kid, type: .weight).samples.map(\.date) == [before.date])
    }

    @Test("An interview typed in from after the death is titled without an age")
    func interviews() throws {
        let person = try Self.dto(died: true, statedDeath: ["kind": "year", "value": "2004"])
        func title(on value: String) -> String {
            Interviews.fallbackTitle(personName: "Nana", birthday: person.life.birthday(on: day(value)), date: day(value))
        }
        #expect(title(on: "2004-06-01") == "Nana's interview at 73")
        #expect(title(on: "2005-06-01") == "Nana's interview")
    }

    @Test("Offline search finds no age after the death")
    func search() {
        let nana = SearchLocal.Person(id: UUID(), serverId: 1, name: "Nana", birthday: day("1931-03-04"), death: stated("2004-06"))
        func found(_ recordTime: RecordTime?, on value: String) -> Bool {
            var parsed = ParsedSearch()
            parsed.ageFromMonth = 73 * 12
            parsed.ageToMonth = 74 * 12
            let moment = SearchLocal.Moment(id: UUID(), personServerId: 1, date: day(value), category: .other, text: "Tea", recordTime: recordTime)
            return !SearchLocal.search(parsed, people: [nana], moments: [moment], photos: []).moments.isEmpty
        }
        #expect(found(nil, on: "2004-06-30"))
        #expect(!found(nil, on: "2004-07-01"))

        var autumn = RecordTime()
        autumn.precision = "month"
        autumn.from = "2004-10"
        autumn.start = "2004-10-01"
        autumn.end = "2004-11-01"
        autumn.resolved = true
        #expect(!found(autumn, on: "2004-10-01"))
    }

    @Test("A book words no age after the death")
    func books() throws {
        let theo = BookPersonDTO(id: 2, name: "Theo", birthday: "2001-06-01T00:00:00Z")
        func ages(from start: String, to end: String, moment: String, died: String) -> String? {
            let nana = BookPersonDTO(id: 1, name: "Nana", birthday: "1931-03-04T00:00:00Z", died: true, statedDeath: stated(died))
            let sources = BookSourcesDTO(
                people: [nana, theo],
                milestones: [BookMilestoneDTO(id: 30, personId: 1, description: "Tea", milestoneDate: "\(moment)T00:00:00Z")],
                photos: [],
                photoPeople: [:]
            )
            let book = BookDTO(
                personIds: [1, 2],
                preset: BookPreset.familyYear,
                title: "Us",
                startDate: "\(start)T00:00:00Z",
                endDate: "\(end)T00:00:00Z",
                showGrowth: false,
                items: [BookItemDTO(kind: .milestone, sourceId: 30)]
            )
            return BookAssembler(book: book, sources: sources).assemble().chapters.first { $0.title == "Nana" }?.dates
        }
        #expect(ages(from: "2004-01-01", to: "2006-01-01", moment: "2004-02-01", died: "2004-06-20") == "Age 72 to 73")
        #expect(ages(from: "2004-01-01", to: "2006-01-01", moment: "2004-02-01", died: "2004-06") == "1931–2004")
        #expect(ages(from: "2004-01-01", to: "2006-01-01", moment: "2004-02-01", died: "") == "Born 1931, has died")
        #expect(ages(from: "2005-01-01", to: "2006-01-01", moment: "2005-02-01", died: "2004-06-20") == "1931–2004")
    }

    @Test("Spotlight gives the years, not just the birth")
    func spotlight() throws {
        let context = try TestStore.makeContext()
        let nana = Person(remoteId: "7", name: "Nana", gender: .female)
        nana.birth = stated("1931")
        nana.death = stated("2004")
        context.insert(nana)
        try context.save()
        #expect(SpotlightIndexer.entries(in: context).map(\.text) == ["1931–2004"])
    }

    @Test("Nobody is asked for the full birthday of someone who has died")
    func fullBirthday() {
        let nana = Person(name: "Nana", gender: .female)
        nana.birth = stated("1931")
        #expect(nana.lacksFullBirthday)
        nana.death = .unknown
        #expect(!nana.lacksFullBirthday)
    }
}
