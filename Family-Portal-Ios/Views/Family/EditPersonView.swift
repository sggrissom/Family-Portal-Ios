import SwiftUI
import SwiftData

struct EditPersonView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SyncService.self) private var syncService
    @Environment(ErrorPresenter.self) private var errorPresenter

    @Query(sort: \Person.name) private var people: [Person]

    let person: Person

    @State private var form: PersonForm
    /// What the form started from. A sync can change `person` while it is open.
    @State private var opened: PersonForm
    @State private var isSaving = false

    init(person: Person) {
        self.person = person
        let form = PersonForm(person)
        _form = State(initialValue: form)
        _opened = State(initialValue: form)
    }

    private var fullOnly: Bool {
        person.birth.kind == .day && !Person.acceptsIncompleteBirths(people)
    }

    private var asksAboutDeath: Bool {
        !form.isPregnancy && (person.died != nil || Person.recordsDeaths(people))
    }

    private var canSave: Bool {
        !form.name.trimmingCharacters(in: .whitespaces).isEmpty
            && BirthDateSection.canSave(form.born, isPregnancy: form.isPregnancy)
            && form.death.canSave(birth: form.born.stated, isPregnancy: form.isPregnancy)
            && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Full Name", text: $form.name)
                }

                Section("Gender") {
                    Picker("Gender", selection: $form.gender) {
                        ForEach(Gender.allCases, id: \.self) { genderOption in
                            Text(genderOption.label)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                // The flag is sent on every save whether or not it is on screen: `UpdatePerson` assigns it unconditionally, so an editor that left it out would quietly un-pregnancy the record.
                BirthDateSection(born: $form.born, isPregnancy: $form.isPregnancy, fullOnly: fullOnly)

                if asksAboutDeath {
                    DeathSection(death: $form.death, birth: form.born.stated)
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
        let changed = form.save(to: person, opened: opened)

        Task {
            do {
                try await syncService.updatePerson(person, birthChanged: changed.birth, deathChanged: changed.death)
                dismiss()
            } catch {
                dismiss()
                errorPresenter.report(error, title: "Couldn't Save Changes")
            }
        }
    }
}
