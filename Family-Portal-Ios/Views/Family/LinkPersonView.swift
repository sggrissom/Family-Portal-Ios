import SwiftData
import SwiftUI

/// One person's relationships by themselves, opened from a family tree to link them to someone. Adding one returns to the tree.
struct LinkPersonView: View {
    let person: Person
    /// Who the picker starts on.
    var relative: Person?

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Person.name) private var people: [Person]

    var body: some View {
        NavigationStack {
            Form {
                if let personId = person.serverId {
                    PersonRelationsSection(
                        personId: personId,
                        personName: person.name,
                        candidates: people.filter { $0.id != person.id && $0.serverId != nil },
                        startingAnchorId: relative?.id,
                        onAdded: { dismiss() }
                    )
                }
            }
            .navigationTitle(Copy.tree.linkTitle(person.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
