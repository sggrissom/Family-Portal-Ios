import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

@MainActor
@Suite("Immediate and extended family")
struct ImmediateFamilyTests {

    private static let admin = FamilyAccess(
        families: [
            FamilyRefDTO(id: 7, role: FamilyAccess.admin, isPrimary: true),
            FamilyRefDTO(id: 9, role: FamilyAccess.admin),
        ],
        primaryFamilyId: 7
    )

    private static func access(role: Int) -> FamilyAccess {
        FamilyAccess(families: [FamilyRefDTO(id: 7, role: role, isPrimary: true)], primaryFamilyId: 7)
    }

    private static func household(_ id: Int, people: [Int], extended: [Int] = []) -> [String: Any] {
        ["familyId": id, "name": "Household \(id)", "personIds": people, "extendedIds": extended]
    }

    private static func body(of request: FakeHTTPServer.Request?) throws -> [String: Any] {
        let request = try #require(request)
        return try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
    }

    private static func model(_ server: FakeHTTPServer, households: [[String: Any]]) async -> PeopleModel {
        server.route("rpc/ListHouseholdPeople", respond: .json(["households": households]))
        let model = PeopleModel(service: FamilyGroupService(apiClient: server.apiClient()))
        await model.load()
        return model
    }

    private static func person(_ name: String, id: Int?, extended: Bool = false) -> Person {
        let person = Person(name: name, gender: .other, isExtended: extended)
        person.serverId = id
        return person
    }

    private static func pulled(_ harness: TestSync.Harness, _ name: String) throws -> Person {
        try #require(harness.context.fetch(FetchDescriptor<Person>()).first { $0.name == name })
    }

    private final class Versions {
        var seen: [Int] = []
    }

    // MARK: - The roster

    @Test("A pull keeps each person's group")
    func pullKeepsTheGroup() async throws {
        let harness = try TestSync.harness()
        harness.server.route("rpc/GetFamilyTimeline", respond: .json(Fixture.timeline([
            Fixture.timelineItem(person: Fixture.person(id: 1, name: "Ada", extended: false)),
            Fixture.timelineItem(person: Fixture.person(id: 2, name: "Uncle", extended: true)),
        ])))
        harness.server.route("rpc/ListFamilyPhotos", respond: .json(Fixture.familyPhotos([])))

        await harness.service.pullFamilyData()

        #expect(try !Self.pulled(harness, "Ada").isExtended)
        #expect(try Self.pulled(harness, "Uncle").isExtended)
    }

    @Test("Everyone is immediate on a server that predates the choice")
    func olderServer() async throws {
        let harness = try TestSync.harness()
        harness.server.route("rpc/GetFamilyTimeline", respond: .json(Fixture.timeline([
            Fixture.timelineItem(person: Fixture.person(id: 2, name: "Uncle"))
        ])))
        harness.server.route("rpc/ListFamilyPhotos", respond: .json(Fixture.familyPhotos([])))

        await harness.service.pullFamilyData()

        #expect(try !Self.pulled(harness, "Uncle").isExtended)
    }

    @Test("A pull that finds the choice changed says so, once what it cached is dropped")
    func changedChoiceIsAnnounced() async throws {
        let harness = try TestSync.harness()
        func serve(uncleExtended: Bool) {
            harness.server.route("rpc/GetFamilyTimeline", respond: .json(Fixture.timeline([
                Fixture.timelineItem(person: Fixture.person(id: 2, name: "Uncle", extended: uncleExtended))
            ])))
        }
        harness.server.route("rpc/ListFamilyPhotos", respond: .json(Fixture.familyPhotos([])))
        let dropped = Versions()
        harness.service.onFamilyChoiceChanged = { dropped.seen.append(harness.service.familyChoiceVersion) }

        serve(uncleExtended: false)
        await harness.service.pullFamilyData()
        await harness.service.pullFamilyData()
        #expect(harness.service.familyChoiceVersion == 0)

        serve(uncleExtended: true)
        await harness.service.pullFamilyData()
        #expect(harness.service.familyChoiceVersion == 1)
        #expect(dropped.seen == [0])
    }

    @Test("Being tagged on a photo doesn't make someone immediate")
    func photoPeopleDoNotOverwriteTheGroup() async throws {
        let harness = try TestSync.harness()
        harness.server.route("rpc/GetFamilyTimeline", respond: .json(Fixture.timeline([
            Fixture.timelineItem(person: Fixture.person(id: 2, name: "Uncle", extended: true))
        ])))
        // The server leaves `extended` unfilled on a photo's people.
        harness.server.route("rpc/ListFamilyPhotos", respond: .json(Fixture.familyPhotos([
            (image: Fixture.image(id: 40), people: [Fixture.person(id: 2, name: "Uncle", extended: false)])
        ])))

        await harness.service.pullFamilyData()

        #expect(try Self.pulled(harness, "Uncle").isExtended)
    }

    @Test("A new profile photo doesn't make someone immediate")
    func profilePhotoDoesNotOverwriteTheGroup() async throws {
        let harness = try TestSync.harness(connected: false)
        let uncle = Self.person("Uncle", id: 2, extended: true)
        let photo = Photo(title: "", descriptionText: "", photoDate: Date())
        photo.serverId = 40
        harness.context.insert(uncle)
        harness.context.insert(photo)
        photo.taggedPeople = [uncle]
        try harness.context.save()
        // The server leaves `extended` unfilled here too.
        harness.server.route("rpc/SetProfilePhoto", respond: .json([
            "person": Fixture.person(id: 2, name: "Uncle", profilePhotoId: 40, extended: false)
        ]))

        try await harness.service.setProfilePhoto(photo, for: uncle)
        harness.monitor.isConnected = true
        await harness.service.processQueue()

        #expect(uncle.profilePhotoId == 40)
        #expect(uncle.isExtended)
    }

    // MARK: - Adding

    @Test("The group chosen for a new person is sent with them", arguments: [true, false])
    func addSendsTheGroup(extended: Bool) async throws {
        let harness = try TestSync.harness(connected: false)
        let uncle = Person(name: "Uncle", gender: .male, birthday: Date(), isExtended: extended)
        harness.context.insert(uncle)
        try harness.context.save()
        harness.server.route("rpc/AddPerson", respond: .json(["person": Fixture.person(id: 2, name: "Uncle", extended: extended)]))

        try await harness.service.addPerson(uncle)
        harness.monitor.isConnected = true
        await harness.service.processQueue()

        let body = try Self.body(of: harness.server.requests(for: "rpc/AddPerson").first)
        #expect(body["extended"] as? Bool == extended)
        #expect(uncle.isExtended == extended)
    }

    @Test("A person queued by an older build still decodes, as immediate")
    func olderQueuedPerson() throws {
        let json = #"{"name":"Uncle","gender":0,"birthdate":"1980-01-01","stated":0}"#
        let payload = try JSONDecoder().decode(CreatePersonPayload.self, from: Data(json.utf8))
        #expect(!payload.extended)
    }

    // MARK: - The two lists

    @Test("The page splits by what the account sees, keeping the order")
    func splitAsSeen() {
        let people = [Self.person("Ada", id: 1), Self.person("Uncle", id: 2, extended: true), Self.person("Ben", id: 3)]

        let groups = FamilyGroups.split(people)

        #expect(groups.immediate.map(\.name) == ["Ada", "Ben"])
        #expect(groups.extended.map(\.name) == ["Uncle"])
    }

    @Test("While moving, a household shows its own roster and its own choice")
    func splitForHousehold() throws {
        let people = [
            Self.person("Ada", id: 1),
            Self.person("Uncle", id: 2, extended: true),
            Self.person("Stranger", id: 3),
            Self.person("Just added", id: nil),
        ]
        let data = try JSONSerialization.data(withJSONObject: Self.household(9, people: [1, 2], extended: [1]))
        let household = try APIClient.decode(HouseholdPeopleDTO.self, from: data)

        let groups = FamilyGroups.split(people, asSeenBy: household)

        #expect(groups.immediate.map(\.name) == ["Uncle"])
        #expect(groups.extended.map(\.name) == ["Ada"])
    }

    // MARK: - Moving

    @Test("Members without admin access cannot move people", arguments: [FamilyAccess.view, FamilyAccess.contribute])
    func movingNeedsAdmin(role: Int) async {
        let model = await Self.model(FakeHTTPServer(), households: [Self.household(7, people: [1])])

        #expect(model.movable(access: Self.access(role: role)).isEmpty)
        model.startMoving(access: Self.access(role: role))
        #expect(!model.isMoving)

        #expect(model.movable(access: Self.access(role: FamilyAccess.admin)).map(\.familyId) == [7])
    }

    @Test("Moving starts with the first household that has people")
    func emptyHouseholdsAreSkipped() async {
        let model = await Self.model(FakeHTTPServer(), households: [
            Self.household(7, people: []), Self.household(9, people: [1]),
        ])

        model.startMoving(access: Self.admin)

        #expect(model.household?.familyId == 9)
    }

    @Test("A server that predates the choice offers nothing to move")
    func olderServerCannotMove() async {
        let model = PeopleModel(service: FamilyGroupService(apiClient: FakeHTTPServer().apiClient()))
        await model.load()

        #expect(model.movable(access: Self.admin).isEmpty)
        #expect(model.errorMessage == nil)
    }

    @Test("Only those who would change group are sent; the rest stay selected")
    func moveSelected() async throws {
        let server = FakeHTTPServer()
        let model = await Self.model(server, households: [Self.household(7, people: [1, 2, 3], extended: [3])])
        server.route("rpc/SetPeopleExtended", respond: .json(["household": Self.household(7, people: [1, 2, 3], extended: [2, 3])]))
        server.route("rpc/ListHouseholdPeople", respond: .json(["households": [Self.household(7, people: [1, 2, 3], extended: [2, 3])]]))
        model.startMoving(access: Self.admin)
        model.select([2, 3], true)

        var refreshes = 0
        await model.moveSelected(toExtended: true) { refreshes += 1 }

        let body = try Self.body(of: server.requests(for: "rpc/SetPeopleExtended").first)
        #expect(body["familyId"] as? Int == 7)
        #expect(body["personIds"] as? [Int] == [2])
        #expect(body["extended"] as? Bool == true)
        #expect(model.household?.extendedIds == [2, 3])
        #expect(model.selected == [3])
        #expect(refreshes == 1)
    }

    @Test("A refused move changes nothing and says why")
    func refusedMove() async {
        let server = FakeHTTPServer()
        let model = await Self.model(server, households: [Self.household(7, people: [1])])
        server.route("rpc/SetPeopleExtended", respond: .status(403, message: "No"))
        model.startMoving(access: Self.admin)
        model.toggle(1)

        var refreshes = 0
        await model.moveSelected(toExtended: true) { refreshes += 1 }

        #expect(model.errorMessage != nil)
        #expect(model.household?.extendedIds == [])
        #expect(model.selected == [1])
        #expect(refreshes == 0)
        #expect(!model.isSaving)
    }

    @Test("Changing household clears the selection")
    func changingHousehold() async {
        let model = await Self.model(FakeHTTPServer(), households: [
            Self.household(7, people: [1]), Self.household(9, people: [1]),
        ])
        model.startMoving(access: Self.admin)
        model.toggle(1)

        model.choose(familyId: 9)

        #expect(model.selected.isEmpty)
        #expect(model.household?.familyId == 9)
    }

    // MARK: - Accepting a family link

    private static func link(_ id: Int, to familyId: Int = 7, status: Int = 0, outgoing: Bool = false) -> [String: Any] {
        [
            "id": id, "fromFamilyId": 20, "fromFamilyName": "The Lees", "toFamilyId": familyId, "toFamilyName": "Ours",
            "kind": "", "access": 1, "status": status, "createdAt": "2026-01-05T12:00:00Z", "outgoing": outgoing, "sharedCount": 0,
            "scopes": ["people": true, "milestones": true, "photos": false, "growth": false, "activities": false],
        ]
    }

    private static func requests(_ server: FakeHTTPServer, links: [[String: Any]]) async -> FamilyLinkRequests {
        server.route("rpc/ListFamilyLinks", respond: .json(["links": links]))
        let requests = FamilyLinkRequests(service: FamilyLinkService(apiClient: server.apiClient()))
        await requests.load()
        return requests
    }

    @Test("Only a waiting request to a household the account administers can be answered")
    func answerableLinks() async {
        let requests = await Self.requests(FakeHTTPServer(), links: [
            Self.link(1), Self.link(2, status: 1), Self.link(3, outgoing: true), Self.link(4, to: 30),
        ])

        #expect(requests.answerable(access: Self.admin).map(\.id) == [1])
        #expect(requests.answerable(access: Self.access(role: FamilyAccess.contribute)).isEmpty)
    }

    @Test("Accepting says yes to Home unless told otherwise", arguments: [nil, false, true] as [Bool?])
    func acceptSendsTheAnswer(answer: Bool?) async throws {
        let server = FakeHTTPServer()
        let requests = await Self.requests(server, links: [Self.link(1)])
        server.route("rpc/AcceptFamilyLink", respond: .json(["success": true]))
        if let answer { requests.setShowsOnHome(1, answer) }

        #expect(await requests.accept(1))

        let body = try Self.body(of: server.requests(for: "rpc/AcceptFamilyLink").first)
        #expect(body["id"] as? Int == 1)
        #expect(body["showOnHome"] as? Bool == (answer ?? true))
        #expect(requests.links.isEmpty)
    }

    @Test("A refused acceptance keeps the request and shows the server's sentence")
    func refusedAcceptance() async {
        let server = FakeHTTPServer()
        let requests = await Self.requests(server, links: [Self.link(1)])
        server.route("rpc/AcceptFamilyLink", respond: .json(["success": false, "error": "That link has been revoked"]))

        #expect(await requests.accept(1) == false)

        #expect(requests.failure?.message == "That link has been revoked")
        #expect(requests.links.count == 1)
    }
}
