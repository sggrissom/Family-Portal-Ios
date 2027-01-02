import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

/// Birth dates the family doesn't know in full, from the server to the store and back.
@MainActor
@Suite("Birth dates")
struct BirthDateTests {

    nonisolated private static let undated = "0001-01-01T00:00:00Z"

    private static func dto(birthday: String = undated, statedBirth: [String: String]?, isPregnancy: Bool = false) throws -> PersonDTO {
        try APIClient.decode(PersonDTO.self, from: Fixture.data(
            Fixture.person(id: 12, birthday: birthday, isPregnancy: isPregnancy, statedBirth: statedBirth)
        ))
    }

    private static func person(_ birth: StatedDate, name: String = "Nana", isPregnancy: Bool = false) -> Person {
        let person = Person(name: name, gender: .other, isPregnancy: isPregnancy)
        person.birth = birth
        return person
    }

    nonisolated static let all = [
        StatedDate(kind: .day, value: "1950-05-03"),
        StatedDate(kind: .month, value: "1950-05"),
        StatedDate(kind: .year, value: "1950"),
        StatedDate(kind: .around, value: "1950"),
        .unknown,
    ]

    // MARK: - Reading the server

    @Test("Each form is stored as stated, and only a full one has a birthday", arguments: all)
    func storesEachForm(_ birth: StatedDate) throws {
        let birthday = birth.kind == .day ? "1950-05-03T00:00:00Z" : Self.undated
        let person = applied(try Self.dto(birthday: birthday, statedBirth: ["kind": birth.kind.rawValue, "value": birth.value]))
        #expect(person.birth == birth)
        #expect(person.birthday?.recordDayKey == (birth.kind == .day ? "1950-05-03" : nil))
        #expect(person.lacksFullBirthday == (birth.kind != .day))
    }

    @Test("An older server's birthday reads as a full date")
    func olderServer() throws {
        let person = applied(try Self.dto(birthday: "2019-08-04T00:00:00Z", statedBirth: nil))
        #expect(person.birth == StatedDate(kind: .day, value: "2019-08-04"))
        #expect(person.statedBirthKind == nil)
        #expect(!Person.acceptsIncompleteBirths([person]))
    }

    @Test("A missing date is unknown, not year one")
    func zeroDate() throws {
        let person = applied(try Self.dto(statedBirth: nil))
        #expect(person.birth == .unknown)
        #expect(person.birthday == nil)

        // What earlier builds stored for it.
        person.birthday = ISO8601DateFormatter().date(from: Self.undated)
        #expect(person.birth == .unknown)
        #expect(person.fullBirthday == nil)
    }

    @Test("A due date isn't a birthday")
    func dueDate() {
        let baby = Self.person(StatedDate(kind: .day, value: "2026-11-01"), isPregnancy: true)
        #expect(baby.birth.fullDate != nil)
        #expect(baby.fullBirthday == nil)
        #expect(baby.anchorBirth == nil)
        #expect(!baby.lacksFullBirthday)
    }

    // MARK: - Sending

    private static func body(_ request: FakeHTTPServer.Request?) throws -> [String: Any] {
        let data = try #require(request).body
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("Each form is queued offline and sent as entered", arguments: all)
    func addsEachForm(_ birth: StatedDate) async throws {
        let harness = try TestSync.harness(connected: false)
        let person = Self.person(birth)
        harness.context.insert(person)
        try harness.context.save()
        let stated = ["kind": birth.kind.rawValue, "value": birth.value]
        harness.server.route("rpc/AddPerson", respond: .json([
            "person": Fixture.person(id: 12, birthday: birth.kind == .day ? "1950-05-03T00:00:00Z" : Self.undated, statedBirth: stated)
        ]))

        try await harness.service.addPerson(person)
        #expect(await harness.service.syncQueue.count() == 1)
        harness.monitor.isConnected = true
        await harness.service.processQueue()

        let body = try Self.body(harness.server.requests(for: "rpc/AddPerson").first)
        #expect(body["statedBirth"] as? [String: String] == stated)
        #expect(body["birthdate"] as? String == (birth.kind == .day ? "1950-05-03" : ""))
        #expect(person.birth == birth)
        #expect(person.remoteId == "12")
    }

    @Test("An edit states the birth date, and a changed one pulls the records it re-dates")
    func editSendsStatedBirth() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = Self.person(StatedDate(kind: .year, value: "1950"))
        person.remoteId = "12"
        harness.context.insert(person)
        try harness.context.save()
        harness.server.route("rpc/UpdatePerson", respond: .json([
            "person": Fixture.person(id: 12, birthday: Self.undated, statedBirth: ["kind": "month", "value": "1950-05"])
        ]))

        person.birth = StatedDate(kind: .month, value: "1950-05")
        try await harness.service.updatePerson(person, birthChanged: true)
        harness.monitor.isConnected = true
        await harness.service.processQueue()

        let body = try Self.body(harness.server.requests(for: "rpc/UpdatePerson").first)
        #expect(body["statedBirth"] as? [String: String] == ["kind": "month", "value": "1950-05"])
        #expect(person.birth == StatedDate(kind: .month, value: "1950-05"))
        #expect(harness.server.requests(for: "rpc/GetFamilyTimeline").count == 1)
    }

    @Test("Renaming someone whose stated date hasn't arrived leaves it to the server")
    func editBeforeFirstPull() async throws {
        let harness = try TestSync.harness(connected: false)
        let person = Person(name: "Nana", gender: .other, birthday: ISO8601DateFormatter().date(from: Self.undated))
        person.remoteId = "12"
        harness.context.insert(person)
        try harness.context.save()
        harness.server.route("rpc/UpdatePerson", respond: .json([
            "person": Fixture.person(id: 12, birthday: Self.undated, statedBirth: ["kind": "year", "value": "1950"])
        ]))

        try await harness.service.updatePerson(person)
        harness.monitor.isConnected = true
        await harness.service.processQueue()

        let body = try Self.body(harness.server.requests(for: "rpc/UpdatePerson").first)
        #expect(body["statedBirth"] == nil)
        #expect(body["birthdate"] as? String == "")
        #expect(person.birth == StatedDate(kind: .year, value: "1950"))
        #expect(harness.server.requests(for: "rpc/GetFamilyTimeline").isEmpty)
    }

    @Test("Operations queued by an earlier build still decode")
    func olderPayloads() throws {
        let create = try JSONDecoder().decode(CreatePersonPayload.self, from: Data(#"{"name":"Rowan","gender":0,"birthdate":"2019-08-04","stated":0}"#.utf8))
        #expect(create.statedBirth == nil)
        let update = try JSONDecoder().decode(UpdatePersonPayload.self, from: Data(#"{"name":"Rowan","gender":0,"birthdate":"2019-08-04"}"#.utf8))
        #expect(update.statedBirth == nil)
        #expect(!update.birthChanged)
    }

    // MARK: - Entering

    @Test("A birth date saves when complete and not in the future")
    func canSave() {
        #expect(BirthDateSection.canSave(StatedDateForm(StatedDate(kind: .around, value: "1950")), isPregnancy: false))
        #expect(BirthDateSection.canSave(StatedDateForm(.unknown), isPregnancy: false))
        #expect(!BirthDateSection.canSave(StatedDateForm(StatedDate(kind: .year, value: "19")), isPregnancy: false))
        #expect(!BirthDateSection.canSave(StatedDateForm(StatedDate(kind: .year, value: "2999")), isPregnancy: false))
        #expect(BirthDateSection.canSave(StatedDateForm(StatedDate(kind: .day, value: "2999-01-01")), isPregnancy: true))
        #expect(!BirthDateSection.canSave(StatedDateForm(StatedDate(kind: .year, value: "1950")), isPregnancy: true))
    }

    // MARK: - Where a full birthday is needed

    @Test("The note names who to fix, and who only has to be known about")
    func note() {
        func text(_ editable: [String], _ others: [String]) -> String {
            String(FullBirthdayNote.text(editable: editable.map { ($0, nil) }, others: others).characters)
        }
        #expect(text(["Ada"], []) == "This goes by exact age. Add a full birthday for Ada.")
        #expect(text(["Ada", "Ben", "Cy"], []) == "This goes by exact age. Add a full birthday for Ada, Ben and Cy.")
        #expect(text([], ["Dee"]) == "This goes by exact age. Dee has no full birthday.")
        #expect(text(["Ada"], ["Dee", "Eli"]) == "This goes by exact age. Add a full birthday for Ada. Dee and Eli have no full birthday.")
    }

    @Test("Same age names extended people once it would show them")
    func notCompared() {
        let ada = Self.person(StatedDate(kind: .year, value: "1950"), name: "Ada")
        let ben = Self.person(.unknown, name: "Ben")
        ben.isExtended = true
        ben.remoteId = "9"
        let cy = Self.person(StatedDate(kind: .day, value: "1950-05-03"), name: "Cy")
        func names(everyone: Bool, from: Int) -> [String] {
            SameAgeView.notCompared([ada, ben, cy], everyone: everyone, fromPersonId: from).map(\.name)
        }
        #expect(names(everyone: false, from: 0) == ["Ada"])
        #expect(names(everyone: true, from: 0) == ["Ada", "Ben"])
        #expect(names(everyone: false, from: 9) == ["Ada", "Ben"])
    }

    // MARK: - Upgrading a store

    @Test("A store from before stated birth dates opens with its birthdays")
    func migrates() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("BirthDateTests.\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("family.store")
        let birthday = try #require(ISO8601DateFormatter().date(from: "2019-08-04T00:00:00Z"))

        do {
            let schema = Schema([EarlierStore.Person.self])
            let context = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)]))
            context.insert(EarlierStore.Person(name: "Rowan", birthday: birthday))
            try context.save()
        }

        let schema = DataStore.makeSchema()
        let context = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)]))
        let person = try #require(try context.fetch(FetchDescriptor<Person>()).first)
        #expect(person.name == "Rowan")
        #expect(person.birth == StatedDate(day: birthday))
        #expect(person.statedBirthKind == nil)
        #expect(person.died == nil)
    }
}

/// `Person` as builds before stated birth dates stored it, without its relationships.
private enum EarlierStore {
    @Model
    final class Person {
        var id: UUID = UUID()
        var remoteId: String? = nil
        var name: String
        var gender: Gender
        var birthday: Date? = nil
        var isPregnancy: Bool = false

        init(name: String, birthday: Date) {
            self.name = name
            self.gender = .other
            self.birthday = birthday
        }
    }
}
