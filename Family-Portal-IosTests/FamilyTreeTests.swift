import Foundation
import SwiftData
import Testing
@testable import Family_Portal_Ios

/// The layout cases are the web's, in familyTree.test.ts.
@MainActor
@Suite("Family tree")
struct FamilyTreeTests {

    private static func person(_ id: Int, _ name: String, _ born: String, extended: Bool = false, familyId: Int = 1) -> Person {
        let person = Person(remoteId: String(id), name: name, gender: .other, isExtended: extended)
        person.birth = born.isEmpty ? .unknown : StatedDate(kind: .day, value: born)
        person.familyRemoteId = familyId
        return person
    }

    private static func parent(_ from: Int, _ to: Int) -> RelationEdge { RelationEdge(fromId: from, toId: to, kind: .parent) }
    private static func partner(_ from: Int, _ to: Int) -> RelationEdge { RelationEdge(fromId: from, toId: to, kind: .partner) }
    private static func formerPartner(_ from: Int, _ to: Int) -> RelationEdge { RelationEdge(fromId: from, toId: to, kind: .formerPartner) }
    private static func sibling(_ from: Int, _ to: Int) -> RelationEdge { RelationEdge(fromId: from, toId: to, kind: .sibling) }

    private let dad = Self.person(1, "Dad", "1980-01-01")
    private let mom = Self.person(2, "Mom", "1982-01-01")
    private let ann = Self.person(3, "Ann", "2010-01-01")
    private let ben = Self.person(4, "Ben", "2012-01-01")
    private let gran = Self.person(5, "Gran", "1955-01-01")
    private let grandpa = Self.person(6, "Grandpa", "1950-01-01")
    private let nana = Self.person(7, "Nana", "1957-01-01")
    private let sam = Self.person(8, "Sam", "1979-01-01")

    private var everyone: [Person] { [ben, ann, mom, dad, nana, gran, grandpa, sam] }

    private let household = [
        Self.parent(1, 3), Self.parent(2, 3), Self.parent(1, 4), Self.parent(2, 4), Self.partner(1, 2),
        Self.parent(5, 1), Self.parent(6, 1), Self.parent(7, 2), Self.formerPartner(5, 6),
    ]

    /// A whole tree as lines, one per group that has anyone in it.
    private func drawn(_ centerId: Int, _ people: [Person], _ relations: [RelationEdge]) throws -> [String] {
        let tree = try #require(FamilyTree(center: centerId, people: people, relations: relations))
        func line(_ title: String, _ people: [Person]) -> [String] {
            people.isEmpty ? [] : ["\(title): \(names(people))"]
        }
        return tree.parents.map { "above: \($0.person.name) < \(names($0.parents))" }
            + line("siblings", tree.siblings)
            + ["center: \(tree.center.name)"]
            + line("partners", tree.partners)
            + line("former", tree.formerPartners)
            + line("children", tree.children)
    }

    private func names(_ people: [Person]) -> String {
        people.map(\.name).joined(separator: ", ")
    }

    // MARK: - Layout

    @Test("Parents and grandparents go above and siblings beside")
    func aroundAChild() throws {
        #expect(try drawn(3, everyone, household) == [
            "above: Dad < Grandpa, Gran", "above: Mom < Nana", "siblings: Ben", "center: Ann",
        ])
    }

    @Test("Partners go beside, former ones apart, and children below oldest first")
    func aroundAParent() throws {
        #expect(try drawn(2, everyone, household + [Self.formerPartner(8, 2)]) == [
            "above: Nana < ", "center: Mom", "partners: Dad", "former: Sam", "children: Ann, Ben",
        ])
    }

    @Test("Parents and grandparents who are former partners of each other are marked")
    func formerCouples() throws {
        let ofAnn = try #require(FamilyTree(center: 3, people: everyone, relations: household))
        #expect(!ofAnn.parentsAreFormer)
        #expect(ofAnn.parents.map(\.parentsAreFormer) == [true, false])
        #expect(FamilyTree(center: 1, people: everyone, relations: household)?.parentsAreFormer == true)
    }

    @Test("Siblings are drawn when nobody recorded their parents")
    func siblingsAlone() throws {
        #expect(try drawn(3, [ann, ben], [Self.sibling(4, 3)]) == ["siblings: Ben", "center: Ann"])
    }

    @Test("Someone with no birth date follows their dated siblings")
    func undatedLast() throws {
        let opal = Self.person(9, "Opal", "")
        #expect(try drawn(3, [opal, ann, ben], [Self.sibling(9, 3), Self.sibling(4, 3)]) == ["siblings: Ben, Opal", "center: Ann"])
    }

    @Test("Someone missing from the roster leaves no trace")
    func missingPerson() throws {
        let withoutDad = everyone.filter { $0.name != "Dad" }
        #expect(try drawn(3, withoutDad, household) == ["above: Mom < Nana", "siblings: Ben", "center: Ann"])
        #expect(try drawn(3, [ann, ben, dad], household) == ["above: Dad < ", "siblings: Ben", "center: Ann"])
    }

    @Test("Siblings aren't found through a parent who is missing")
    func missingParents() throws {
        #expect(try drawn(3, [ann, ben], household) == ["center: Ann"])
        #expect(FamilyTree(center: 3, people: [ann, ben], relations: household)?.isAlone == true)
    }

    @Test("There is no tree around a person who is missing")
    func missingCenter() {
        #expect(FamilyTree(center: 99, people: everyone, relations: household)?.center.name == nil)
    }

    @Test("A grandparent both parents share is drawn above each of them")
    func sharedGrandparent() throws {
        let relations = [Self.parent(1, 3), Self.parent(2, 3), Self.parent(5, 1), Self.parent(5, 2)]
        #expect(try drawn(3, everyone, relations) == ["above: Dad < Gran", "above: Mom < Gran", "center: Ann"])
    }

    @Test("Someone related in several ways is drawn once, in the closest place")
    func severalWays() throws {
        let relations = [Self.parent(1, 3), Self.parent(1, 3), Self.partner(1, 3), Self.sibling(1, 3), Self.parent(3, 1)]
        #expect(try drawn(3, [ann, dad], relations) == ["above: Dad < ", "center: Ann"])
    }

    @Test("A parent cycle is drawn from anywhere on it")
    func cycle() throws {
        let cycle = [Self.parent(1, 2), Self.parent(2, 3), Self.parent(3, 1), Self.parent(3, 3)]
        #expect(try drawn(3, [dad, mom, ann], cycle) == ["above: Mom < ", "center: Ann", "children: Dad"])
        #expect(try drawn(1, [dad, mom, ann], cycle) == ["above: Ann < ", "center: Dad", "children: Mom"])
    }

    // MARK: - Who it can't reach

    private func off(_ centerId: Int, _ people: [Person], _ relations: [RelationEdge], _ labels: [Int: String] = [:]) -> [String] {
        let off = FamilyTree.off(center: centerId, people: people, relations: relations, labels: labels)
        return ["related: \(names(off.alsoRelated))", "not connected: \(names(off.notConnected))"]
    }

    private let theo = Self.person(9, "Theo", "2018-01-01")

    @Test("A cousin whose connecting aunt is hidden is also related")
    func hiddenAunt() {
        let relations = household + [Self.parent(50, 9), Self.sibling(50, 2)]
        #expect(off(3, [theo] + everyone, relations, [9: "cousin"]) == ["related: Theo", "not connected: Sam"])
    }

    @Test("Anyone visible edges reach is in neither list, drawn or not")
    func reachable() {
        let kate = Self.person(11, "Kate", "1984-01-01")
        let relations = household + [Self.sibling(11, 2), Self.parent(11, 9), Self.partner(8, 11)]
        #expect(off(3, [theo, kate] + everyone, relations, [11: "aunt", 9: "cousin"]) == ["related: ", "not connected: "])
    }

    @Test("People with no visible relation are not connected, unknown birth dates last")
    func notConnected() {
        let opal = Self.person(10, "Opal", "")
        #expect(off(3, [opal, theo, sam, ann], [Self.parent(50, 10), Self.sibling(9, 9)]) == ["related: ", "not connected: Sam, Theo, Opal"])
    }

    @Test("Someone related to another visible person isn't called not connected")
    func separateCluster() {
        #expect(off(3, [ann, sam, gran], [Self.parent(5, 8)]) == ["related: ", "not connected: "])
    }

    @Test("Someone labelled as the viewer's relative isn't called not connected")
    func viewersRelative() {
        let nephew = Self.person(9, "Theo", "2018-01-01")
        nephew.relationship = "nephew"
        #expect(off(3, [ann, nephew], []) == ["related: ", "not connected: "])
    }

    @Test("The person in the center is never listed, nor is anyone still waiting to sync")
    func neverListed() {
        let waiting = Person(name: "Zoe", gender: .other)
        #expect(off(3, [ann, ben, waiting], []) == ["related: ", "not connected: Ben"])
    }

    // MARK: - Labels without an answer

    @Test("Offline, the viewer's own tree is labelled from the roster, and nobody else's is")
    func rosterLabels() {
        ben.relationship = "son"
        let people = [dad, ann, ben]
        #expect(FamilyTree.labels(fetched: nil, center: dad, ownPersonId: 1, people: people) == [4: "son"])
        #expect(FamilyTree.labels(fetched: nil, center: ann, ownPersonId: 1, people: people) == nil)
        #expect(FamilyTree.labels(fetched: nil, center: ann, ownPersonId: nil, people: people) == nil)
        #expect(FamilyTree.labels(fetched: [1: "father"], center: ann, ownPersonId: 1, people: people) == [1: "father"])
    }

    // MARK: - Where it opens

    private func start(_ people: [Person], _ relations: [RelationEdge], own: Int?) -> String? {
        FamilyTree.start(people: people, relations: relations, ownFamilyId: 1, ownPersonId: own)?.name
    }

    @Test("It opens on the viewer's own person")
    func startsOnSelf() {
        #expect(start(everyone, household, own: 2) == "Mom")
    }

    @Test("It opens on the first immediate child for a viewer without one, or whose person isn't shown", arguments: [nil, 0, 99] as [Int?])
    func startsOnChild(own: Int?) {
        let cousin = Self.person(9, "Cousin", "2008-01-01", extended: true)
        let relations = household + [Self.parent(8, 9), Self.sibling(8, 1)]
        #expect(start([cousin] + everyone, relations, own: own) == "Ann")
    }

    @Test("It prefers a child who is here to one on the way")
    func startsOnBorn() {
        let baby = Self.person(9, "Baby", "2027-05-01")
        baby.isPregnancy = true
        #expect(start([baby] + everyone, household + [Self.parent(1, 9)], own: nil) == "Ann")
        #expect(start([baby], [], own: nil) == "Baby")
    }

    @Test("It opens on nobody with nobody synced")
    func startsOnNobody() {
        #expect(start([], [], own: nil) == nil)
        #expect(start([Person(name: "Zoe", gender: .other)], [], own: nil) == nil)
    }

    // MARK: - Labels from the server

    @Test("Labels are asked for by person, and the last answer is kept for offline")
    func labelsAreCached() async throws {
        let server = FakeHTTPServer()
        server.routeSequence("rpc/GetRelationLabels", [
            .json(["subjectId": 3, "labels": [["personId": 9, "label": "cousin", "group": "extended"]]]),
            .offline(),
        ])
        let cache = ActivitySnapshotCache(
            directory: FileManager.default.temporaryDirectory.appendingPathComponent("TreeLabels-\(UUID().uuidString)", isDirectory: true)
        )
        let read = PersonRelationService(apiClient: server.apiClient(), cache: cache).labels(subjectId: 3)

        #expect(await read.cached()?.value.byPersonId == nil)
        #expect(try await read.live().byPersonId == [9: "cousin"])

        let body = try Self.body(of: server.requests(for: "rpc/GetRelationLabels").first)
        #expect(body["subjectId"] as? Int == 3)
        await #expect(throws: (any Error).self) { _ = try await read.live() }
        #expect(await read.cached()?.value.byPersonId == [9: "cousin"])
    }

    // MARK: - Adding

    private static func body(of request: FakeHTTPServer.Request?) throws -> [String: Any] {
        let sent = try #require(request)
        return try #require(JSONSerialization.jsonObject(with: sent.body) as? [String: Any])
    }

    /// Adds Zoe as a sibling of Ann offline, syncs, and returns what was sent.
    private func adding(to familyId: Int?) async throws -> (harness: TestSync.Harness, body: [String: Any]) {
        let harness = try TestSync.harness(connected: false)
        harness.server.route("rpc/AddPerson", respond: .json(["person": Fixture.person(id: 13, name: "Zoe", familyId: familyId ?? 7)]))
        let anchor = Person(remoteId: "3", name: "Ann", gender: .other)
        let zoe = Person(name: "Zoe", gender: .other)
        zoe.familyRemoteId = familyId
        harness.context.insert(anchor)
        harness.context.insert(zoe)
        try harness.context.save()

        try await harness.service.addPerson(zoe, stated: .sibling, anchor: anchor)
        harness.monitor.isConnected = true
        await harness.service.processQueue()
        return (harness, try Self.body(of: harness.server.requests(for: "rpc/AddPerson").first))
    }

    @Test("Someone added around a person joins that person's household")
    func addsToTheHousehold() async throws {
        #expect(try await adding(to: 9).body["familyId"] as? Int == 9)
    }

    @Test("Without a household nothing is said, and the account's own is used")
    func addsToOwnHousehold() async throws {
        #expect(try await adding(to: nil).body["familyId"] == nil)
    }

    @Test("A person queued by an older build still decodes, with no household")
    func olderQueuedPerson() throws {
        let json = #"{"name":"Zoe","gender":0,"birthdate":"1980-01-01","stated":0}"#
        #expect(try JSONDecoder().decode(CreatePersonPayload.self, from: Data(json.utf8)).familyId == nil)
    }

    @Test("A related person is followed by a pull, which brings the edge to draw")
    func pullsTheEdge() async throws {
        let harness = try await adding(to: 9).harness
        #expect(harness.server.requests(for: "rpc/GetFamilyTimeline").count == 1)
    }

    @Test("Each add button starts the form on a word that says nothing about gender", arguments: [
        (StatedRelation.parent, "parent"), (.partner, "partner"), (.sibling, "sibling"), (.child, "child"),
    ] as [(StatedRelation, String)])
    func neutralRelation(stated: StatedRelation, label: String) {
        #expect(RelationOption.neutral(stated)?.label == label)
        #expect(RelationOption.neutral(stated)?.gender == nil)
    }
}
