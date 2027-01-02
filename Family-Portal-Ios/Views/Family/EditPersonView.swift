import SwiftUI
import SwiftData

struct EditPersonView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SyncService.self) private var syncService
    @Environment(ErrorPresenter.self) private var errorPresenter

    @Query(sort: \Person.name) private var people: [Person]

    let person: Person

    @State private var name: String
    @State private var gender: Gender
    @State private var born: StatedDateForm
    @State private var isPregnancy: Bool
    @State private var death: DeathForm
    @State private var isSaving = false

    init(person: Person) {
        self.person = person
        _name = State(initialValue: person.name)
        _gender = State(initialValue: person.gender)
        _born = State(initialValue: StatedDateForm(person.birth))
        _isPregnancy = State(initialValue: person.isPregnancy)
        _death = State(initialValue: DeathForm(person.death))
    }

    private var fullOnly: Bool {
        person.birth.kind == .day && !Person.acceptsIncompleteBirths(people)
    }

    private var asksAboutDeath: Bool {
        !isPregnancy && (person.died != nil || Person.recordsDeaths(people))
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && BirthDateSection.canSave(born, isPregnancy: isPregnancy)
            && death.canSave(birth: born.stated, isPregnancy: isPregnancy)
            && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Full Name", text: $name)
                }

                Section("Gender") {
                    Picker("Gender", selection: $gender) {
                        ForEach(Gender.allCases, id: \.self) { genderOption in
                            Text(genderOption.label)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                // The flag is sent on every save whether or not it is on screen: `UpdatePerson` assigns it unconditionally, so an editor that left it out would quietly un-pregnancy the record.
                BirthDateSection(born: $born, isPregnancy: $isPregnancy, fullOnly: fullOnly)

                if asksAboutDeath {
                    DeathSection(death: $death, birth: born.stated)
                }

                // Relationships live on the server and are named from the whole graph, so there is nothing to show for a person it has never seen.
                if let personId = person.serverId {
                    PersonRelationsSection(
                        personId: personId,
                        personName: person.name,
                        candidates: relationCandidates
                    )
                }
            }
            .navigationTitle("Edit Person")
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
        }
    }

    /// Everyone but this person who has a server id to state a relationship against.
    private var relationCandidates: [Person] {
        people.filter { $0.id != person.id && $0.remoteId != nil }
    }

    private func savePerson() {
        isSaving = true
        person.name = name
        person.gender = gender
        let birthChanged = born.stated != person.birth || isPregnancy != person.isPregnancy
        if born.stated != person.birth { person.birth = born.stated }
        person.isPregnancy = isPregnancy
        let died = death.death(isPregnancy: isPregnancy)
        if died != person.death { person.death = died }

        Task {
            do {
                try await syncService.updatePerson(person, birthChanged: birthChanged)
                dismiss()
            } catch {
                dismiss()
                errorPresenter.report(error, title: "Couldn't Save Changes")
            }
        }
    }
}
