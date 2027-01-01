import Foundation
import Testing
@testable import Family_Portal_Ios

@MainActor
@Suite("Growth chart's starting people")
struct GrowthStartingPeopleTests {

    private static let today = date("2026-06-01")

    private static func date(_ day: String) -> Date {
        ISO8601DateFormatter().date(from: day + "T00:00:00Z")!
    }

    private static func person(_ id: Int, _ name: String, _ born: String, extended: Bool = false) -> Person {
        let person = Person(name: name, gender: .other, birthday: date(born))
        person.remoteId = String(id)
        person.isExtended = extended
        return person
    }

    private func names(_ people: [Person], _ relations: [RelationEdge] = []) -> [String] {
        GrowthRootView.startingPeople(people, relations: relations, today: Self.today).map(\.name).sorted()
    }

    @Test("It starts with the immediate children")
    func immediateChildren() {
        let people = [
            Self.person(1, "Dad", "1984-01-01"),
            Self.person(2, "Ann", "2014-01-01"),
            Self.person(3, "Aunt", "1986-01-01", extended: true),
            Self.person(4, "Cousin", "2015-01-01", extended: true),
        ]
        let relations = [
            RelationEdge(fromId: 1, toId: 2, kind: .parent),
            RelationEdge(fromId: 3, toId: 4, kind: .parent),
        ]
        #expect(names(people, relations) == ["Ann"])
        #expect(names(people) == ["Ann"])
    }

    @Test("With nobody immediate, it starts with the whole family's children")
    func nobodyImmediate() {
        let people = [
            Self.person(3, "Aunt", "1986-01-01", extended: true),
            Self.person(4, "Cousin", "2015-01-01", extended: true),
        ]
        #expect(names(people) == ["Cousin"])
    }
}
