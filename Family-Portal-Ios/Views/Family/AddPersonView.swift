import SwiftUI
import SwiftData

struct AddPersonView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(SyncService.self) private var syncService
    @Environment(ErrorPresenter.self) private var errorPresenter
    @Environment(AuthService.self) private var authService

    @Query(sort: \Person.name) private var people: [Person]
    @Query private var relations: [PersonRelation]

    @State private var name = ""
    @State private var relation: RelationOption?
    @State private var anchorId: UUID?
    @State private var coAnchorIds: [Int] = []
    /// For a partner: which of the anchor's children they are a parent of too, by server id.
    @State private var partnerChildIds: [Int] = []
    /// Not specified until someone says, as on the web; a gendered relationship word ("daughter") fills it in.
    @State private var gender: Gender = .other
    @State private var born = StatedDateForm(day: Date())
    @State private var isPregnancy = false
    @State private var death = DeathForm()
    @State private var isExtended: Bool
    @State private var isSaving = false

    /// The household to add them to; `nil` is the account's own.
    private let familyId: Int?

    /// `isExtended` preselects the group: true only from the extended list, and never changed by the relation stated.
    init(isExtended: Bool = false) {
        _isExtended = State(initialValue: isExtended)
        familyId = nil
    }

    /// Opened from someone's family tree: starts on that relation to them, in their household.
    init(_ stated: StatedRelation, of relative: Person) {
        _isExtended = State(initialValue: false)
        _relation = State(initialValue: RelationOption.neutral(stated))
        _anchorId = State(initialValue: relative.id)
        familyId = relative.familyRemoteId
    }

    private var anchor: Person? {
        people.first { $0.id == anchorId }
    }

    private var anchorRemoteId: Int? {
        anchor?.serverId
    }

    /// The person standing in for the signed-in account, which is who a relationship is most often stated against.
    private var ownPerson: Person? {
        guard let personId = authService.currentUser?.personId, personId != 0 else { return nil }
        return people.first { $0.serverId == personId }
    }

    /// Whoever else the same statement probably also applies to. `personId` is 0 because this person does not exist yet, so nothing can already be stated about them.
    private var coAnchorSuggestions: [CoAnchorSuggestion] {
        guard let stated = relation?.stated, let anchorRemoteId else { return [] }
        return RelationGraph.coAnchorSuggestions(
            relations.map(\.edge),
            stated: stated,
            personId: 0,
            anchorId: anchorRemoteId
        )
    }

    private var partnerChildren: [Int] {
        guard let anchorRemoteId else { return [] }
        return RelationGraph.partnerChildren(relations.map(\.edge), stated: relation?.stated, anchorId: anchorRemoteId)
    }

    private var partnerChildrenKey: [Int] {
        [relation?.stated.rawValue ?? 0, anchorRemoteId ?? 0] + partnerChildren
    }

    private var asksAboutDeath: Bool {
        Person.recordsDeaths(people) && DeathForm.isOffered(birth: born.stated, isPregnancy: isPregnancy)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && BirthDateSection.canSave(born, isPregnancy: isPregnancy)
            && (!asksAboutDeath || death.canSave(birth: born.stated, isPregnancy: isPregnancy))
            && !isSaving
    }

    private var parentWord: String {
        switch gender {
        case .female: return "mother"
        case .male: return "father"
        case .other: return "parent"
        }
    }

    var body: some View {
        let suggestions = coAnchorSuggestions

        NavigationStack {
            Form {
                Section {
                    TextField("Full Name", text: $name)
                } header: {
                    Text("Name")
                } footer: {
                    // Someone in several families can't tell otherwise where a new person lands.
                    if authService.families.count > 1, let family = authService.families.first(where: { $0.id == familyId ?? authService.currentUser?.familyId }) {
                        Text("Adds to \(family.name.isEmpty ? "your family" : family.name).")
                    }
                }

                if !people.isEmpty {
                    Section {
                        Picker("Is the", selection: $relation) {
                            Text("Not saying yet").tag(RelationOption?.none)
                            ForEach(RelationOption.offered(formerPartners: Person.recordsDeaths(people))) { option in
                                Text(option.label).tag(RelationOption?.some(option))
                            }
                        }

                        Picker("Of", selection: $anchorId) {
                            ForEach(people, id: \.id) { person in
                                Text(person.name).tag(UUID?.some(person.id))
                            }
                        }
                        .disabled(relation == nil)

                        CoAnchorPicker(
                            suggestions: suggestions,
                            people: people,
                            relationLabel: relation?.label ?? "",
                            disabled: isSaving,
                            selectedIds: $coAnchorIds
                        )

                        ForEach(partnerChildren, id: \.self) { childId in
                            if let child = people.first(where: { $0.serverId == childId }) {
                                Toggle("Also the \(parentWord) of \(child.name)", isOn: Binding(
                                    get: { partnerChildIds.contains(childId) },
                                    set: { isOn in
                                        partnerChildIds.removeAll { $0 == childId }
                                        if isOn { partnerChildIds.append(childId) }
                                    }
                                ))
                                .disabled(isSaving)
                            }
                        }
                    } header: {
                        Text("Relationship")
                    } footer: {
                        Text("Optional. Everyone else's relationship is worked out from the ones you state — a grandchild is the daughter or son of one of your children.")
                    }
                }

                Section("Gender") {
                    Picker("Gender", selection: $gender) {
                        ForEach(Gender.allCases, id: \.self) { genderOption in
                            Text(genderOption.label)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                BirthDateSection(born: $born, isPregnancy: $isPregnancy, fullOnly: !Person.acceptsIncompleteBirths(people))

                if asksAboutDeath {
                    DeathSection(death: $death, birth: born.stated)
                }

                Section {
                    Picker(Copy.people.group, selection: $isExtended) {
                        Text(Copy.people.immediate).tag(false)
                        Text(Copy.people.extended).tag(true)
                    }
                } footer: {
                    Text(Copy.people.groupHint)
                }
            }
            .navigationTitle("Add Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        savePerson()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if anchorId == nil {
                    anchorId = (ownPerson ?? people.first)?.id
                }
            }
            // "Daughter" has already said which gender this is, so the picker below follows along; an ungendered word such as "child" leaves whatever was chosen by hand.
            .onChange(of: relation) { _, newValue in
                if let pickedGender = newValue?.gender {
                    gender = pickedGender
                }
            }
            // A tick must not outlive the question it answered — see `CoAnchorPicker.suggestionKey`.
            .onChange(of: CoAnchorPicker.suggestionKey(
                stated: relation?.stated,
                anchorId: anchorRemoteId ?? 0,
                suggestions: suggestions
            ), initial: true) { _, _ in
                coAnchorIds = CoAnchorPicker.defaultSelection(coAnchorSuggestions)
            }
            // Ticked afresh whenever the relationship or its anchor changes, as on the web; a hand-made untick survives anything else.
            .onChange(of: partnerChildrenKey, initial: true) { _, _ in
                partnerChildIds = RelationGraph.tickedPartnerChildren(relations.map(\.edge), stated: relation?.stated, anchorId: anchorRemoteId ?? 0)
            }
        }
    }

    private func savePerson() {
        isSaving = true
        let person = Person(
            name: name,
            gender: gender,
            isPregnancy: isPregnancy,
            isExtended: isExtended
        )
        person.familyRemoteId = familyId
        person.birth = born.stated
        if asksAboutDeath, let died = death.death(isPregnancy: isPregnancy) {
            person.death = died
        }
        modelContext.insert(person)

        // Read before the task suspends: the relationship travels with the create, and the pickers are gone by the time it runs.
        let statedRelation = relation?.stated ?? .none
        let statedAnchor = relation == nil ? nil : anchor
        let coAnchors = relation == nil
            ? []
            : people.filter { candidate in
                guard let remoteId = candidate.serverId else { return false }
                return coAnchorIds.contains(remoteId)
            }
        let children = partnerChildren.isEmpty
            ? []
            : people.filter { candidate in
                guard let remoteId = candidate.serverId else { return false }
                return partnerChildIds.contains(remoteId)
            }

        Task {
            do {
                try await syncService.addPerson(
                    person,
                    stated: statedRelation,
                    anchor: statedAnchor,
                    additionalAnchors: coAnchors,
                    children: children
                )
                dismiss()
            } catch {
                // Not a network failure — `addPerson` only queues, so getting here means the person can never be pushed as entered.
                dismiss()
                errorPresenter.report(error, title: "Couldn't Save Person")
            }
        }
    }
}
