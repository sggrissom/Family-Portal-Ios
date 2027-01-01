import SwiftUI
import SwiftData

/// The chip row every add form opens with — "Who is this for?" — in `FamilyGroups.chipOrder`, labelled with `chipLabels`.
/// Single-select binds an optional id and a tap on the chosen chip clears it; multi-select binds a set. A preselection is always a visible, removable chip, never a hidden default.
/// Immediate people lead, with the rest behind `FamilyPicker`'s **More family**. A filter row that hides nobody asks for `listsEveryone`.
struct PersonChips: View {
    private enum Selection {
        case single(Binding<UUID?>)
        case multiple(Binding<Set<UUID>>)
    }

    private let selection: Selection
    /// People the row may not offer — nobody, usually.
    private let excluding: Set<UUID>
    /// When set, the only people the row offers — the people in a photo.
    private let only: Set<UUID>?
    /// An add form's row: only people in a family the account can add to, so a view-only member's family is never a choice that can only fail.
    private let contributableOnly: Bool
    /// Offers an expected baby too — Add moment, Add photos and the + sheet, not Add measurement.
    private let includeUnborn: Bool
    private let listsEveryone: Bool

    @Query private var people: [Person]
    @Query private var relations: [PersonRelation]
    @Environment(AuthService.self) private var authService

    init(selection: Binding<UUID?>, excluding: Set<UUID> = [], only: Set<UUID>? = nil, contributableOnly: Bool = false, includeUnborn: Bool = false, listsEveryone: Bool = false) {
        self.selection = .single(selection)
        self.excluding = excluding
        self.only = only
        self.contributableOnly = contributableOnly
        self.includeUnborn = includeUnborn
        self.listsEveryone = listsEveryone
    }

    init(selection: Binding<Set<UUID>>, excluding: Set<UUID> = [], only: Set<UUID>? = nil, contributableOnly: Bool = false, includeUnborn: Bool = false, listsEveryone: Bool = false) {
        self.selection = .multiple(selection)
        self.excluding = excluding
        self.only = only
        self.contributableOnly = contributableOnly
        self.includeUnborn = includeUnborn
        self.listsEveryone = listsEveryone
    }

    static func ordered(_ people: [Person], relations: [PersonRelation], ownFamilyId: Int?, includeUnborn: Bool = false) -> [Person] {
        FamilyGroups.chipOrder(people: people, relations: relations.map(\.edge), ownFamilyId: ownFamilyId, includeUnborn: includeUnborn)
    }

    var body: some View {
        let access = authService.access
        let ordered = Self.ordered(people, relations: relations, ownFamilyId: authService.currentUser?.familyId, includeUnborn: includeUnborn)
            .filter { !excluding.contains($0.id) && (only?.contains($0.id) ?? true) }
            .filter { !contributableOnly || access.canContribute(to: $0) }
        let labels = FamilyGroups.chipLabels(ordered)

        if listsEveryone {
            row(ordered, labels: labels)
        } else {
            let byId = Dictionary(ordered.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            VStack(alignment: .leading, spacing: 8) {
                FamilyPicker(people: ordered.map(\.pickable), selected: selectedIds) { shown in
                    row(shown.compactMap { byId[$0.id] }, labels: labels)
                } more: { shown in
                    FlowLayout(spacing: 8) {
                        ForEach(shown.compactMap { byId[$0.id] }) { person in
                            chip(person, label: person.name)
                        }
                    }
                }
            }
        }
    }

    private func row(_ people: [Person], labels: [UUID: String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(people) { person in
                    chip(person, label: labels[person.id] ?? person.name)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var selectedIds: Set<UUID> {
        switch selection {
        case .single(let binding): return binding.wrappedValue.map { [$0] } ?? []
        case .multiple(let binding): return binding.wrappedValue
        }
    }

    private func toggle(_ person: Person) {
        switch selection {
        case .single(let binding):
            binding.wrappedValue = binding.wrappedValue == person.id ? nil : person.id
        case .multiple(let binding):
            if binding.wrappedValue.contains(person.id) {
                binding.wrappedValue.remove(person.id)
            } else {
                binding.wrappedValue.insert(person.id)
            }
        }
    }

    private func chip(_ person: Person, label: String) -> some View {
        let selected = selectedIds.contains(person.id)
        return Button {
            toggle(person)
        } label: {
            HStack(spacing: 6) {
                PersonAvatarView(person: person, size: 22)
                Text(label)
                    .font(.subheadline)
                    .lineLimit(1)
            }
            .padding(.leading, 4)
            .padding(.trailing, 10)
            .padding(.vertical, 4)
            .background(selected ? Color.accentColor.opacity(0.18) : Color(.secondarySystemBackground), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(person.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Person {
    var pickable: PickablePerson<UUID> {
        PickablePerson(id: id, name: name, isExtended: isExtended)
    }
}
