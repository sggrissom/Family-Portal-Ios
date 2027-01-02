import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

/// Editing a person from a device whose copy may be out of date: only what was changed in the form may reach the server.
@MainActor
@Suite("Person edits")
struct PersonEditTests {

    nonisolated fileprivate static let undated = "0001-01-01T00:00:00Z"
    private static let year1950 = StatedDate(kind: .year, value: "1950")
    private static let may1950 = StatedDate(kind: .month, value: "1950-05")
    private static let full1950 = StatedDate(kind: .day, value: "1950-05-03")
    private static let died2004 = StatedDate(kind: .year, value: "2004")

    nonisolated fileprivate static func fixture(_ birth: StatedDate, name: String = "Nana", death: StatedDate? = nil, isPregnancy: Bool = false) -> [String: Any] {
        Fixture.person(
            id: 12,
            name: name,
            birthday: birth.kind == .day ? "\(birth.value)T00:00:00Z" : undated,
            isPregnancy: isPregnancy,
            statedBirth: ["kind": birth.kind.rawValue, "value": birth.value],
            died: death != nil,
            statedDeath: ["kind": (death ?? .unknown).kind.rawValue, "value": (death ?? .unknown).value]
        )
    }

    private static func sync(_ fixture: [String: Any], to person: Person) throws {
        applyPersonDTO(try APIClient.decode(PersonDTO.self, from: Fixture.data(fixture)), to: person)
    }

    /// Offline, with one person as the server last described them.
    private static func offline(_ fixture: [String: Any]) throws -> (TestSync.Harness, Person) {
        let harness = try TestSync.harness(connected: false)
        let person = Person(name: "", gender: .other)
        try sync(fixture, to: person)
        harness.context.insert(person)
        try harness.context.save()
        harness.server.route("rpc/UpdatePerson", respond: .json(["person": fixture]))
        return (harness, person)
    }

    private static func edit(_ person: Person, in harness: TestSync.Harness, syncing fixture: [String: Any]? = nil, _ change: (inout PersonForm) -> Void) async throws {
        let opened = PersonForm(person)
        var form = opened
        change(&form)
        if let fixture { try sync(fixture, to: person) }
        let changed = form.save(to: person, opened: opened)
        try await harness.service.updatePerson(person, birthChanged: changed.birth, deathChanged: changed.death)
    }

    private static func sent(_ harness: TestSync.Harness, _ path: String = "rpc/UpdatePerson") async throws -> [[String: Any]] {
        harness.monitor.isConnected = true
        await harness.service.processQueue()
        return try harness.server.requests(for: path).map {
            try #require(try JSONSerialization.jsonObject(with: $0.body) as? [String: Any])
        }
    }

    private static func expect(
        _ body: [String: Any]?,
        name: String,
        birthdate: String,
        birth: StatedDate?,
        died: Bool?,
        death: StatedDate?,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        func stated(_ date: StatedDate?) -> [String: String]? { date.map { ["kind": $0.kind.rawValue, "value": $0.value] } }
        #expect(body?["name"] as? String == name, sourceLocation: sourceLocation)
        #expect(body?["birthdate"] as? String == birthdate, sourceLocation: sourceLocation)
        #expect(body?["statedBirth"] as? [String: String] == stated(birth), sourceLocation: sourceLocation)
        #expect(body?["died"] as? Bool == died, sourceLocation: sourceLocation)
        #expect(body?["statedDeath"] as? [String: String] == stated(death), sourceLocation: sourceLocation)
    }

    // MARK: - One edit

    @Test("A rename states neither the birth date nor the death this device holds")
    func rename() async throws {
        for (birth, birthdate) in [(Self.year1950, ""), (Self.full1950, "1950-05-03")] {
            for death in [nil, Self.died2004] {
                let (harness, person) = try Self.offline(Self.fixture(birth, death: death))
                try await Self.edit(person, in: harness) { $0.name = "Nan" }
                let bodies = try await Self.sent(harness)
                #expect(bodies.count == 1)
                Self.expect(bodies.first, name: "Nan", birthdate: birthdate, birth: nil, died: nil, death: nil)
            }
        }
    }

    @Test("A changed birth date is stated, without the death")
    func birth() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950, death: Self.died2004))
        try await Self.edit(person, in: harness) { $0.born = StatedDateForm(Self.may1950) }
        Self.expect(try await Self.sent(harness).first, name: "Nana", birthdate: "", birth: Self.may1950, died: nil, death: nil)
    }

    @Test("A changed death is stated, without the birth date")
    func death() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950))
        try await Self.edit(person, in: harness) { $0.death = DeathForm(Self.died2004) }
        Self.expect(try await Self.sent(harness).first, name: "Nana", birthdate: "", birth: nil, died: true, death: Self.died2004)
    }

    @Test("A mark taken off is stated as false")
    func markRemoved() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950, death: Self.died2004))
        try await Self.edit(person, in: harness) { $0.death.died = false }
        Self.expect(try await Self.sent(harness).first, name: "Nana", birthdate: "", birth: nil, died: false, death: nil)
    }

    @Test("A due date that became a birth date is stated with its flag")
    func born() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.full1950, isPregnancy: true))
        try await Self.edit(person, in: harness) { $0.isPregnancy = false }
        let body = try await Self.sent(harness).first
        Self.expect(body, name: "Nana", birthdate: "1950-05-03", birth: Self.full1950, died: nil, death: nil)
        #expect(body?["isPregnancy"] as? Bool == false)
    }

    // MARK: - A server that has moved on

    @Test("A rename still lands when the server has since been given a full birthday")
    func renameOverFullBirthday() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950))
        harness.server.routeSequence("rpc/UpdatePerson", [
            .status(400, message: "Birthdate is required"),
            .json(["person": Self.fixture(Self.full1950, name: "Nan", death: Self.died2004)]),
        ])
        harness.server.route("rpc/GetPerson", respond: .json(["person": Self.fixture(Self.full1950, death: Self.died2004)]))

        try await Self.edit(person, in: harness) { $0.name = "Nan" }
        let bodies = try await Self.sent(harness)

        #expect(bodies.count == 2)
        Self.expect(bodies.last, name: "Nan", birthdate: "1950-05-03", birth: nil, died: nil, death: nil)
        #expect(await harness.service.syncQueue.count() == 0)
        #expect(person.name == "Nan")
        #expect(person.birth == Self.full1950)
        #expect(person.death == Self.died2004)
    }

    @Test("Any other refusal is left to the queue")
    func otherRefusal() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950))
        harness.server.route("rpc/UpdatePerson", respond: .status(503, message: "unavailable"))

        try await Self.edit(person, in: harness) { $0.name = "Nan" }
        #expect(try await Self.sent(harness).count == 1)
        #expect(await harness.service.syncQueue.allOperations().first?.retryCount == 1)
        #expect(harness.server.requests(for: "rpc/GetPerson").isEmpty)
    }

    private nonisolated static func day(_ value: String) -> StatedDate { StatedDate(kind: .day, value: value) }

    private static let phones: [(what: String, birth: StatedDate, isPregnancy: Bool)] = [
        ("expected", day("2026-11-08"), true),
        ("born", day("2026-11-02"), false),
        ("incomplete", StatedDate(kind: .month, value: "2026-11"), false),
    ]

    private static let servers: [(what: String, held: PersonServer.Held)] = [
        ("expected", .init(birth: day("2026-11-15"), isPregnancy: true)),
        ("born", .init(birth: day("2026-10-28"))),
        ("born, died", .init(birth: day("2026-10-28"), death: day("2026-10-30"))),
        ("incomplete", .init(birth: StatedDate(kind: .month, value: "2026-10"))),
        ("incomplete, died", .init(birth: StatedDate(kind: .month, value: "2026-10"), death: day("2026-10-30"))),
    ]

    /// The server takes these as a change of birth date, as it always has from a device that is behind.
    private static let overwritten: Set<String> = ["expected/expected", "expected/born", "born/expected", "born/born"]

    @Test("A rename lands whatever the phone and the server each hold, alone or merged into a queued edit", arguments: [false, true])
    func renameMatrix(merged: Bool) async throws {
        for phone in Self.phones {
            for server in Self.servers {
                let pair = "\(phone.what)/\(server.what)"
                let (harness, person) = try Self.offline(Self.fixture(phone.birth, isPregnancy: phone.isPregnancy))
                let fake = PersonServer(server.held, on: harness.server)
                if merged { try await Self.edit(person, in: harness) { $0.gender = .female } }
                try await Self.edit(person, in: harness) { $0.name = "Nan" }
                let requests = try await Self.sent(harness).count

                var expected = server.held
                expected.name = "Nan"
                if Self.overwritten.contains(pair) {
                    expected.birth = phone.birth
                    expected.isPregnancy = phone.isPregnancy
                }
                #expect(fake.held == expected, "\(pair)")
                #expect(requests <= 2, "\(pair)")
                #expect(await harness.service.syncQueue.count() == 0, "\(pair)")
                #expect(person.birth == expected.birth, "\(pair)")
                #expect(person.death == expected.death, "\(pair)")
            }
        }
    }

    @Test("A refused birth date the user did change is not replaced by the server's", arguments: [false, true])
    func refusedBirth(merged: Bool) async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.day("2026-11-08"), isPregnancy: true))
        let held = PersonServer.Held(birth: StatedDate(kind: .month, value: "2026-10"), death: Self.day("2026-10-30"))
        let fake = PersonServer(held, on: harness.server)
        try await Self.edit(person, in: harness) { $0.born = StatedDateForm(Self.day("2026-11-20")) }
        if merged { try await Self.edit(person, in: harness) { $0.name = "Nan" } }

        #expect(try await Self.sent(harness).count == 1)
        #expect(harness.server.requests(for: "rpc/GetPerson").isEmpty)
        #expect(fake.held == held)
        #expect(await harness.service.syncQueue.allOperations().first?.retryCount == 1)
    }

    @Test("A refused death stays refused after one more try with the server's birth date", arguments: [false, true])
    func refusedDeath(merged: Bool) async throws {
        let (harness, person) = try Self.offline(Self.fixture(StatedDate(kind: .month, value: "2026-11")))
        let held = PersonServer.Held(birth: Self.day("2026-11-15"), isPregnancy: true)
        let fake = PersonServer(held, on: harness.server)
        try await Self.edit(person, in: harness) { $0.death = DeathForm(Self.day("2026-11-30")) }
        if merged { try await Self.edit(person, in: harness) { $0.name = "Nan" } }

        #expect(try await Self.sent(harness).count == 2)
        #expect(fake.held == held)
        #expect(await harness.service.syncQueue.allOperations().first?.retryCount == 1)
    }

    // MARK: - A sync while the form is open

    @Test("Saying a baby is born states the date the form showed, not one a sync moved it to", arguments: [false, true])
    func flagWithShownDate(merged: Bool) async throws {
        let shown = Self.day("2026-11-01")
        let (harness, person) = try Self.offline(Self.fixture(shown, isPregnancy: true))
        if merged { try await Self.edit(person, in: harness) { $0.gender = .female } }
        let moved = Self.fixture(Self.day("2099-01-30"), isPregnancy: true)
        try await Self.edit(person, in: harness, syncing: moved) { $0.isPregnancy = false }

        let bodies = try await Self.sent(harness)
        #expect(bodies.count == 1)
        Self.expect(bodies.first, name: "Nana", birthdate: "2026-11-01", birth: shown, died: nil, death: nil)
        #expect(bodies.first?["isPregnancy"] as? Bool == false)
    }

    @Test("A sync that lands while the form is open is kept")
    func syncWhileOpen() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950))
        let synced = Self.fixture(Self.full1950, name: "Nana Ruth", death: Self.died2004)
        try await Self.edit(person, in: harness, syncing: synced) { $0.gender = .female }

        #expect(person.birth == Self.full1950)
        #expect(person.death == Self.died2004)
        let body = try await Self.sent(harness).first
        Self.expect(body, name: "Nana Ruth", birthdate: "1950-05-03", birth: nil, died: nil, death: nil)
        #expect(body?["gender"] as? Int == 1)
    }

    @Test("What was changed in the form still wins over the sync")
    func changeWinsOverSync() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950))
        let synced = Self.fixture(Self.full1950, death: Self.died2004)
        try await Self.edit(person, in: harness, syncing: synced) { $0.born = StatedDateForm(Self.may1950) }
        Self.expect(try await Self.sent(harness).first, name: "Nana", birthdate: "", birth: Self.may1950, died: nil, death: nil)
        #expect(!harness.server.requests(for: "rpc/GetFamilyTimeline").isEmpty)
    }

    @Test("A birth that arrives while a due date is being changed doesn't turn the due date into a birthday")
    func bornWhileOpen() async throws {
        let (harness, person) = try Self.offline(Self.fixture(StatedDate(kind: .day, value: "2026-11-01"), isPregnancy: true))
        let due = StatedDate(kind: .day, value: "2026-11-08")
        let born = Self.fixture(StatedDate(kind: .day, value: "2026-10-28"))
        try await Self.edit(person, in: harness, syncing: born) { $0.born = StatedDateForm(due) }
        #expect(person.birth == due)
        #expect(person.isPregnancy)
    }

    // MARK: - Several edits before a sync

    @Test("Edits of different fields go as one, with every change")
    func editsCombine() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.full1950))
        try await Self.edit(person, in: harness) { $0.born = StatedDateForm(Self.may1950) }
        try await Self.edit(person, in: harness) { $0.death = DeathForm(Self.died2004) }
        try await Self.edit(person, in: harness) { $0.name = "Nan" }

        let bodies = try await Self.sent(harness)
        #expect(bodies.count == 1)
        Self.expect(bodies.first, name: "Nan", birthdate: "", birth: Self.may1950, died: true, death: Self.died2004)
        #expect(harness.server.requests(for: "rpc/GetFamilyTimeline").count == 1)
    }

    @Test("The latest change of the same field wins")
    func latestWins() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.year1950))
        try await Self.edit(person, in: harness) { $0.born = StatedDateForm(Self.may1950); $0.death = DeathForm(Self.died2004) }
        try await Self.edit(person, in: harness) { $0.born = StatedDateForm(Self.full1950); $0.death.died = false }
        Self.expect(try await Self.sent(harness).first, name: "Nana", birthdate: "1950-05-03", birth: Self.full1950, died: false, death: nil)
    }

    @Test("A later rename keeps a queued birth and its flag, even if the local copy was put back meanwhile")
    func renameAfterLocalCopyPutBack() async throws {
        let expected = Self.fixture(StatedDate(kind: .day, value: "2026-11-01"), isPregnancy: true)
        let (harness, person) = try Self.offline(expected)
        let born = StatedDate(kind: .day, value: "2026-10-28")
        try await Self.edit(person, in: harness) { $0.born = StatedDateForm(born); $0.isPregnancy = false }
        // As the answer to a profile photo does.
        try Self.sync(expected, to: person)
        try await Self.edit(person, in: harness) { $0.name = "June" }

        let body = try await Self.sent(harness).first
        Self.expect(body, name: "June", birthdate: "2026-10-28", birth: born, died: nil, death: nil)
        #expect(body?["isPregnancy"] as? Bool == false)
    }

    @Test("Someone added and then edited before the first sync arrives with both")
    func addThenEdit() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = Person(name: "Nana", gender: .other)
        person.birth = Self.year1950
        person.death = Self.died2004
        harness.context.insert(person)
        try harness.context.save()
        harness.server.route("rpc/AddPerson", respond: .json(["person": Self.fixture(Self.year1950, death: Self.died2004)]))
        harness.server.route("rpc/UpdatePerson", respond: .json(["person": Self.fixture(Self.may1950, name: "Nan", death: Self.died2004)]))

        try await harness.service.addPerson(person)
        try await Self.edit(person, in: harness) { $0.born = StatedDateForm(Self.may1950) }
        try await Self.edit(person, in: harness) { $0.name = "Nan" }

        let updates = try await Self.sent(harness)
        let adds = try await Self.sent(harness, "rpc/AddPerson")
        #expect(adds.count == 1)
        Self.expect(adds.first, name: "Nana", birthdate: "", birth: Self.year1950, died: true, death: Self.died2004)
        #expect(updates.count == 1)
        Self.expect(updates.first, name: "Nan", birthdate: "", birth: Self.may1950, died: nil, death: nil)
        #expect(person.birth == Self.may1950)
        #expect(person.death == Self.died2004)
    }

    // MARK: - Operations queued by other builds

    /// As each build wrote it: before stated dates, with stated births, and with deaths.
    nonisolated private static let olderPayloads = [
        #"{"name":"Nana","gender":1,"birthdate":"1950-05-03"}"#,
        #"{"name":"Nana","gender":1,"birthdate":"1950-05-03","isPregnancy":false}"#,
        #"{"name":"Nana","gender":1,"birthdate":"","isPregnancy":false,"statedBirth":{"kind":"year","value":"1950"},"birthChanged":true}"#,
        #"{"name":"Nana","gender":1,"birthdate":"","isPregnancy":false,"statedBirth":{"kind":"year","value":"1950"},"died":true,"statedDeath":{"kind":"year","value":"2004"},"birthChanged":false}"#,
    ]

    private static func queued(_ payload: String, for person: Person, in harness: TestSync.Harness) async {
        await harness.service.syncQueue.enqueue(PendingOperation(type: .updatePerson, localId: person.id.uuidString, payload: Data(payload.utf8)))
    }

    @Test("An edit queued by an older build is sent as it was written")
    func olderEditsAreSent() async throws {
        let expected: [(birthdate: String, birth: StatedDate?, died: Bool?, death: StatedDate?)] = [
            ("1950-05-03", nil, nil, nil),
            ("1950-05-03", nil, nil, nil),
            ("", Self.year1950, nil, nil),
            ("", Self.year1950, true, Self.died2004),
        ]
        for (payload, want) in zip(Self.olderPayloads, expected) {
            let (harness, person) = try Self.offline(Self.fixture(Self.full1950))
            await Self.queued(payload, for: person, in: harness)
            let bodies = try await Self.sent(harness)
            #expect(bodies.count == 1)
            Self.expect(bodies.first, name: "Nana", birthdate: want.birthdate, birth: want.birth, died: want.died, death: want.death)
        }
    }

    @Test("A rename on top of an older build's edit keeps what that one stated")
    func renameOverOlderEdit() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.full1950))
        await Self.queued(Self.olderPayloads[3], for: person, in: harness)
        try await Self.edit(person, in: harness) { $0.name = "Nan" }
        let bodies = try await Self.sent(harness)
        #expect(bodies.count == 1)
        Self.expect(bodies.first, name: "Nan", birthdate: "", birth: Self.year1950, died: true, death: Self.died2004)
    }

    @Test("A rename on top of an edit from before stated dates adds nothing to it")
    func renameOverOldestEdit() async throws {
        let (harness, person) = try Self.offline(Self.fixture(Self.full1950, death: Self.died2004))
        await Self.queued(Self.olderPayloads[0], for: person, in: harness)
        try await Self.edit(person, in: harness) { $0.name = "Nan" }
        Self.expect(try await Self.sent(harness).first, name: "Nan", birthdate: "1950-05-03", birth: nil, died: nil, death: nil)
    }
}

/// One person as `UpdatePerson` in backend/person.go keeps and checks them.
private nonisolated final class PersonServer: @unchecked Sendable {
    struct Held: Equatable, Sendable {
        var name = "Nana"
        var birth: StatedDate
        var isPregnancy = false
        var death: StatedDate? = nil
    }

    private struct Edit: Decodable {
        let name: String
        let birthdate: String
        let isPregnancy: Bool
        let statedBirth: StatedDate?
        let died: Bool?
        let statedDeath: StatedDate?
    }

    private let lock = NSLock()
    private var current: Held

    var held: Held { lock.withLock { current } }

    init(_ held: Held, on server: FakeHTTPServer) {
        current = held
        server.route("rpc/GetPerson") { _ in self.answer() }
        server.route("rpc/UpdatePerson") { request in
            if let refusal = self.update(request.body) { return .status(400, message: refusal) }
            return self.answer()
        }
    }

    private func answer() -> FakeHTTPServer.Response {
        let held = self.held
        return .json(["person": PersonEditTests.fixture(held.birth, name: held.name, death: held.death, isPregnancy: held.isPregnancy)])
    }

    private func update(_ body: Data) -> String? {
        guard let edit = try? JSONDecoder().decode(Edit.self, from: body) else { return "Unreadable" }
        return lock.withLock {
            var next = current
            next.name = edit.name
            if let stated = edit.statedBirth {
                next.birth = stated
            } else if current.birth.kind == .day {
                if edit.birthdate.isEmpty { return "Birthdate is required" }
                next.birth = StatedDate(kind: .day, value: edit.birthdate)
            }
            next.isPregnancy = edit.isPregnancy
            if next.isPregnancy && next.birth.kind != .day { return "An expected baby needs a due date" }

            if let died = edit.died { next.death = died ? (edit.statedDeath ?? current.death ?? .unknown) : nil }
            if let death = next.death {
                if next.isPregnancy { return "Enter a birth date before marking that someone has died" }
                if let last = death.days?.last, let first = next.birth.days?.first, last < first {
                    return "The date of death can't be before the birth date"
                }
            }
            current = next
            return nil
        }
    }
}
