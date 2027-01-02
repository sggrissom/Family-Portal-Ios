import SwiftData
import SwiftUI

/// Everyone, in the household's two groups — the web's `/people`. The lists render from the store; moving people is for a household's admins, and online only.
struct PeopleView: View {
    @Query private var people: [Person]
    @Query private var relations: [PersonRelation]

    @Environment(AuthService.self) private var authService
    @Environment(SyncService.self) private var syncService
    @Environment(NetworkMonitor.self) private var network

    @State private var model = PeopleModel()
    @State private var isAddingPerson = false

    private var ordered: [Person] {
        FamilyGroups.chipOrder(
            people: people,
            relations: relations.map(\.edge),
            ownFamilyId: authService.currentUser?.familyId,
            includeUnborn: true
        )
    }

    private var treeStart: Person? {
        FamilyTree.start(
            people: people,
            relations: relations.map(\.edge),
            ownFamilyId: authService.currentUser?.familyId,
            ownPersonId: authService.currentUser?.personId
        )
    }

    var body: some View {
        let groups = FamilyGroups.split(ordered, asSeenBy: model.household)
        let movable = model.movable(access: authService.access)

        List {
            Section {
                Text(Copy.people.lede)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if model.isMoving {
                    householdChoice(movable)
                } else if let treeStart {
                    NavigationLink(value: AppRoute.tree(treeStart.id)) {
                        Label(Copy.tree.title, systemImage: FamilyTreeView.icon)
                    }
                }
            }

            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }

            if groups.immediate.isEmpty && groups.extended.isEmpty {
                Section {
                    Text(Copy.people.nobody)
                        .foregroundStyle(.secondary)
                }
            } else {
                group(Copy.people.immediate, groups.immediate, empty: Copy.people.nobodyImmediate)
                group(Copy.people.extended, groups.extended, empty: Copy.people.nobodyExtended, offersAdd: true)
            }
        }
        .navigationTitle(Copy.people.title)
        .toolbar {
            if model.isMoving || !movable.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button(model.isMoving ? Copy.people.done : Copy.people.move) {
                        if model.isMoving {
                            model.stopMoving()
                        } else {
                            model.startMoving(access: authService.access)
                        }
                    }
                    .disabled(model.isSaving || (!model.isMoving && !network.isConnected))
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.isMoving && !model.selected.isEmpty {
                moveBar
            }
        }
        .sheet(isPresented: $isAddingPerson) {
            AddPersonView(isExtended: true)
        }
        .refreshable {
            guard !model.isSaving else { return }
            await syncService.pullFamilyData()
            await model.load()
        }
        .task(id: network.isConnected) {
            guard network.isConnected else { return }
            await model.load()
        }
    }

    @ViewBuilder
    private func householdChoice(_ movable: [HouseholdPeopleDTO]) -> some View {
        if movable.count > 1 {
            Picker(Copy.people.household, selection: Binding(
                get: { model.familyId },
                set: { model.choose(familyId: $0) }
            )) {
                ForEach(movable) { household in
                    Text(household.name.isEmpty ? "Family \(household.familyId)" : household.name)
                        .tag(household.familyId)
                }
            }
            .disabled(model.isSaving)
        }
        if model.households.count > 1 {
            Text(Copy.people.householdHint)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func group(_ title: String, _ members: [Person], empty: String, offersAdd: Bool = false) -> some View {
        Section {
            if members.isEmpty {
                Text(empty)
                    .foregroundStyle(.secondary)
            }
            ForEach(members, id: \.id) { person in
                row(person)
            }
        } header: {
            HStack {
                Text(title)
                Spacer()
                if model.isMoving {
                    selectAll(title, members.compactMap(\.serverId))
                } else if offersAdd && authService.access.canContributeAnywhere {
                    Button(Copy.people.add) { isAddingPerson = true }
                        .font(.subheadline.weight(.semibold))
                        .textCase(nil)
                }
            }
        }
    }

    @ViewBuilder
    private func selectAll(_ title: String, _ ids: [Int]) -> some View {
        if !ids.isEmpty {
            let allSelected = model.selected.isSuperset(of: ids)
            let label = allSelected ? Copy.people.clear : Copy.people.selectAll
            Button(label) { model.select(ids, !allSelected) }
                .font(.subheadline.weight(.semibold))
                .textCase(nil)
                .disabled(model.isSaving)
                .accessibilityLabel("\(label): \(title)")
        }
    }

    @ViewBuilder
    private func row(_ person: Person) -> some View {
        if model.isMoving, let id = person.serverId {
            let isSelected = model.selected.contains(id)
            Button {
                model.toggle(id)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .accessibilityHidden(true)
                    PersonRowView(person: person, avatarSize: 44)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isSaving)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            NavigationLink(value: AppRoute.person(person.id)) {
                PersonRowView(person: person, avatarSize: 44)
            }
        }
    }

    private var moveBar: some View {
        VStack(spacing: 8) {
            Text(Copy.people.selected(model.selected.count))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            AdaptiveActionRow {
                moveButton(Copy.people.toImmediate, toExtended: false)
                moveButton(Copy.people.toExtended, toExtended: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(.bar)
    }

    @ViewBuilder
    private func moveButton(_ title: String, toExtended: Bool) -> some View {
        if !model.selectedToMove(toExtended: toExtended).isEmpty {
            Button(title) {
                Task {
                    await model.moveSelected(toExtended: toExtended) {
                        await syncService.pullFamilyData()
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isSaving || !network.isConnected)
        }
    }
}
