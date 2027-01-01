import SwiftUI

/// Someone a picker can offer, keyed the way the picker's record keys people: a local id, or a server id.
nonisolated struct PickablePerson<ID: Hashable & Sendable>: Identifiable, Hashable, Sendable {
    let id: ID
    let name: String
    let isExtended: Bool
}

/// Who a picker shows, as `pickerView` in frontend/lib/personPicker.ts.
nonisolated struct FamilyPickerState<ID: Hashable & Sendable>: Equatable, Sendable {
    struct Lists: Equatable, Sendable {
        var first: [PickablePerson<ID>]
        var more: [PickablePerson<ID>]
        var isExpandable: Bool
        var isOpen: Bool
    }

    var query = ""
    private var choseOpen: Bool?
    /// Extended people with a place in the first list. Nobody joins it while the rest are showing, so a person never moves as they are tapped.
    private var pinned: Set<ID>?

    func lists(_ people: [PickablePerson<ID>], selected: Set<ID>) -> Lists {
        let immediate = people.filter { !$0.isExtended }
        let extended = people.filter(\.isExtended)
        let isOpen = isOpen(people)
        let pinned = pins(people, selected: selected)
        let hidden = extended.filter { !pinned.contains($0.id) }
        return Lists(
            first: immediate + extended.filter { pinned.contains($0.id) },
            more: words(of: query).isEmpty ? hidden : matching(immediate + extended),
            isExpandable: isOpen || !hidden.isEmpty,
            isOpen: isOpen
        )
    }

    /// Call whenever the selection changes.
    mutating func pin(_ people: [PickablePerson<ID>], selected: Set<ID>) {
        pinned = pins(people, selected: selected)
    }

    mutating func toggle(_ people: [PickablePerson<ID>], selected: Set<ID>) {
        pinned = (pinned ?? []).union(selected)
        choseOpen = !isOpen(people)
        query = ""
    }

    private func isOpen(_ people: [PickablePerson<ID>]) -> Bool {
        people.contains(where: \.isExtended) && (choseOpen ?? people.allSatisfy(\.isExtended))
    }

    private func pins(_ people: [PickablePerson<ID>], selected: Set<ID>) -> Set<ID> {
        if let pinned, isOpen(people) { return pinned }
        return (pinned ?? []).union(selected)
    }

    private func matching(_ people: [PickablePerson<ID>]) -> [PickablePerson<ID>] {
        let words = words(of: query)
        return people.filter { person in
            let name = Self.fold(person.name)
            return words.allSatisfy { name.contains($0) }
        }
    }

    private func words(of text: String) -> [String] {
        Self.fold(text).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

nonisolated enum FamilyPickerCopy {
    static let more = "More family"
    static let search = "Search by name"
    static let expanded = "Expanded"
    static let collapsed = "Collapsed"

    static func nobody(_ query: String) -> String { "Nobody named “\(query)”." }
}

/// Immediate people, and anyone already selected, above a searchable **More family** expansion. The caller draws each list.
/// Its parts are sibling views, so in a `List` or `Form` section they are rows of their own, and elsewhere the caller stacks them.
struct FamilyPicker<ID: Hashable & Sendable, First: View, More: View>: View {
    private let people: [PickablePerson<ID>]
    private let selected: Set<ID>
    private let first: ([PickablePerson<ID>]) -> First
    private let more: ([PickablePerson<ID>]) -> More

    @State private var state = FamilyPickerState<ID>()

    init(
        people: [PickablePerson<ID>],
        selected: Set<ID>,
        @ViewBuilder first: @escaping ([PickablePerson<ID>]) -> First,
        @ViewBuilder more: @escaping ([PickablePerson<ID>]) -> More
    ) {
        self.people = people
        self.selected = selected
        self.first = first
        self.more = more
    }

    var body: some View {
        let lists = state.lists(people, selected: selected)
        Group {
            if !lists.first.isEmpty {
                first(lists.first)
            }
            if lists.isExpandable {
                expansion(lists)
            }
        }
        .onChange(of: selected, initial: true) { _, selected in
            state.pin(people, selected: selected)
        }
    }

    @ViewBuilder
    private func expansion(_ lists: FamilyPickerState<ID>.Lists) -> some View {
        Button {
            withAnimation { state.toggle(people, selected: selected) }
        } label: {
            HStack(spacing: 4) {
                Text(FamilyPickerCopy.more)
                Image(systemName: lists.isOpen ? "chevron.up" : "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .font(.subheadline)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityValue(lists.isOpen ? FamilyPickerCopy.expanded : FamilyPickerCopy.collapsed)

        if lists.isOpen {
            TextField(FamilyPickerCopy.search, text: $state.query)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .submitLabel(.done)
            if !lists.more.isEmpty {
                more(lists.more)
            } else if !state.query.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(FamilyPickerCopy.nobody(state.query.trimmingCharacters(in: .whitespaces)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension FamilyPicker where First == More {
    /// Both lists drawn alike.
    init(people: [PickablePerson<ID>], selected: Set<ID>, @ViewBuilder list: @escaping ([PickablePerson<ID>]) -> First) {
        self.init(people: people, selected: selected, first: list, more: list)
    }
}
