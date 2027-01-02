import SwiftUI

/// Says who among these people is left out for want of a full birthday, and nothing when nobody is — the web's `FullBirthdayNote`. A name the viewer can edit opens that person's editor.
struct FullBirthdayNote: View {
    let people: [Person]

    @Environment(AuthService.self) private var authService
    @State private var editing: Person?

    var body: some View {
        let missing = people.filter(\.lacksFullBirthday)
        if !missing.isEmpty {
            let editable = missing.filter { authService.access.canContribute(to: $0) }
            let others = missing.filter { !authService.access.canContribute(to: $0) }
            Text(Self.text(
                editable: editable.map { ($0.name, Self.url($0.id)) },
                others: others.map(\.name)
            ))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.openURL, OpenURLAction { url in
                editing = missing.first { Self.url($0.id) == url }
                return .handled
            })
            .sheet(item: $editing) { EditPersonView(person: $0) }
        }
    }

    static func text(editable: [(name: String, link: URL?)], others: [String]) -> AttributedString {
        var text = AttributedString(Copy.fullBirthday.why)
        if !editable.isEmpty {
            text += AttributedString(" \(Copy.fullBirthday.add) ")
            text += listed(editable.map { person in
                var name = AttributedString(person.name)
                name.link = person.link
                return name
            })
            text += AttributedString(".")
        }
        if !others.isEmpty {
            text += AttributedString(" ")
            text += listed(others.map { AttributedString($0) })
            text += AttributedString(" \(Copy.fullBirthday.none(others.count))")
        }
        return text
    }

    private static func listed(_ names: [AttributedString]) -> AttributedString {
        var text = AttributedString()
        for (index, name) in names.enumerated() {
            if index > 0 { text += AttributedString(index == names.count - 1 ? " and " : ", ") }
            text += name
        }
        return text
    }

    private static func url(_ id: UUID) -> URL? {
        URL(string: "edit-person:\(id.uuidString)")
    }
}
