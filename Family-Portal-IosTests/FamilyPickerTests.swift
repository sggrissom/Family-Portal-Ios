import Foundation
import Testing
@testable import Family_Portal_Ios

/// The `pickerView` cases from frontend/lib/personPicker.test.ts.
@Suite("Family picker")
struct FamilyPickerTests {

    private static let ann = PickablePerson(id: 1, name: "Ann Hill", isExtended: false)
    private static let june = PickablePerson(id: 2, name: "June Ray", isExtended: true)
    private static let ben = PickablePerson(id: 3, name: "Ben Hill", isExtended: false)
    private static let jose = PickablePerson(id: 4, name: "José Hill", isExtended: true)
    private static let everyone = [ann, june, ben, jose]

    private func names(_ people: [PickablePerson<Int>]) -> [String] { people.map(\.name) }

    @Test("Immediate people come first, with the rest behind More family")
    func immediateFirst() {
        let lists = FamilyPickerState<Int>().lists(Self.everyone, selected: [])
        #expect(names(lists.first) == ["Ann Hill", "Ben Hill"])
        #expect(lists.isExpandable)
        #expect(!lists.isOpen)
    }

    @Test("A selected extended person shows without expanding")
    func selectedExtendedIsVisible() {
        let lists = FamilyPickerState<Int>().lists(Self.everyone, selected: [2])
        #expect(names(lists.first) == ["Ann Hill", "Ben Hill", "June Ray"])
    }

    @Test("There is nothing to expand when nobody is extended")
    func nobodyExtended() {
        let lists = FamilyPickerState<Int>().lists([Self.ann, Self.ben], selected: [])
        #expect(!lists.isExpandable)
        #expect(names(lists.first) == ["Ann Hill", "Ben Hill"])
    }

    @Test("Expanded, it lists everyone not already shown")
    func expanded() {
        var state = FamilyPickerState<Int>()
        state.toggle(Self.everyone, selected: [2])
        let lists = state.lists(Self.everyone, selected: [2])
        #expect(lists.isOpen)
        #expect(names(lists.more) == ["José Hill"])
    }

    @Test("People stay in place while they are picked, and join the first list on closing")
    func picksStayInPlace() {
        var state = FamilyPickerState<Int>()
        state.pin(Self.everyone, selected: [])
        state.toggle(Self.everyone, selected: [])
        state.pin(Self.everyone, selected: [2])
        let picked = state.lists(Self.everyone, selected: [2])
        #expect(names(picked.first) == ["Ann Hill", "Ben Hill"])
        #expect(names(picked.more) == ["June Ray", "José Hill"])

        state.toggle(Self.everyone, selected: [2])
        #expect(names(state.lists(Self.everyone, selected: [2]).first) == ["Ann Hill", "Ben Hill", "June Ray"])
    }

    @Test("Someone taken off a record stays in reach")
    func deselectedStays() {
        var state = FamilyPickerState<Int>()
        state.pin(Self.everyone, selected: [2])
        #expect(names(state.lists(Self.everyone, selected: []).first) == ["Ann Hill", "Ben Hill", "June Ray"])
    }

    @Test("Search finds anyone by part of their name, immediate people first", arguments: [
        (" hill", ["Ann Hill", "Ben Hill", "José Hill"]),
        ("hill jose", ["José Hill"]),
        ("nobody", []),
    ])
    func search(query: String, found: [String]) {
        var state = FamilyPickerState<Int>()
        state.toggle(Self.everyone, selected: [])
        state.query = query
        #expect(names(state.lists(Self.everyone, selected: []).more) == found)
    }

    @Test("Closing clears the search")
    func closingClearsSearch() {
        var state = FamilyPickerState<Int>()
        state.toggle(Self.everyone, selected: [])
        state.query = "june"
        state.toggle(Self.everyone, selected: [])
        #expect(state.query.isEmpty)
    }

    @Test("A clip's cast is offered first, extended or not; an older server's people all are")
    func clipCast() throws {
        func choice(_ fields: [String: Any]) throws -> Bool {
            try APIClient.decode(ClipPersonChoiceDTO.self, from: JSONSerialization.data(withJSONObject: fields)).pickable.isExtended
        }
        #expect(try !choice(["id": 1, "name": "June", "inCast": true, "extended": true]))
        #expect(try choice(["id": 1, "name": "June", "inCast": false, "extended": true]))
        #expect(try !choice(["id": 1, "name": "June", "inCast": false]))
    }

    @Test("It starts expanded when nobody is immediate")
    func startsExpanded() {
        let lists = FamilyPickerState<Int>().lists([Self.june, Self.jose], selected: [])
        #expect(lists.isOpen)
        #expect(lists.first.isEmpty)
        #expect(names(lists.more) == ["June Ray", "José Hill"])
    }
}
