import OSLog
import SwiftData
import SwiftUI

/// The family around one person — the web's `/tree/<id>`. Picking someone pushes their own tree, so Back retraces the way here.
/// Drawn from the store, so it works offline. How everyone is related comes from `GetRelationLabels` or its last cached answer, and nobody is listed as unreachable until that is known.
struct FamilyTreeView: View {
    static let icon = "point.3.connected.trianglepath.dotted"

    let personId: UUID

    @Query private var people: [Person]
    @Query private var relations: [PersonRelation]

    @Environment(AuthService.self) private var authService
    @Environment(SyncService.self) private var syncService
    @Environment(NetworkMonitor.self) private var network
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var fetchedLabels: [Int: String]?
    @State private var labelsFailed = false
    @State private var sheet: TreeSheet?

    private enum TreeSheet: Identifiable {
        case add(StatedRelation, of: Person)
        case link(Person, to: Person?)

        var id: String {
            switch self {
            case .add(let stated, let person): return "add-\(stated.rawValue)-\(person.id)"
            case .link(let person, _): return "link-\(person.id)"
            }
        }
    }

    /// A pull can change the graph, so the labels are asked for again after each one.
    private nonisolated struct LabelsQuestion: Equatable {
        let isConnected: Bool
        let pulledAt: Date?
    }

    private static let addable: [(stated: StatedRelation, title: String)] = [
        (.parent, Copy.tree.addParent),
        (.partner, Copy.tree.addPartner),
        (.sibling, Copy.tree.addSibling),
        (.child, Copy.tree.addChild),
    ]

    private var centerId: Int? {
        people.first { $0.id == personId }?.serverId
    }

    var body: some View {
        let edges = relations.map(\.edge)
        Group {
            if let centerId, let tree = FamilyTree(center: centerId, people: people, relations: edges) {
                page(tree, centerId: centerId, edges: edges)
            } else {
                ContentUnavailableView("Person Not Found", systemImage: "person.slash")
            }
        }
        .navigationTitle(Copy.tree.title)
        .navigationBarTitleDisplayMode(.inline)
        .addsFor(personId)
        .task(id: LabelsQuestion(isConnected: network.isConnected, pulledAt: syncService.lastSyncDate)) {
            await loadLabels()
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .add(let stated, let person): AddPersonView(stated, of: person)
            case .link(let person, let relative): LinkPersonView(person: person, relative: relative)
            }
        }
    }

    private func page(_ tree: FamilyTree, centerId: Int, edges: [RelationEdge]) -> some View {
        let labels = FamilyTree.labels(
            fetched: fetchedLabels,
            center: tree.center,
            ownPersonId: authService.currentUser?.personId,
            people: people
        )
        let off = labels.map { FamilyTree.off(center: centerId, people: people, relations: edges, labels: $0) }
        let waiting = people.filter { $0.serverId == nil }.map(\.name).sorted()

        return ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(Copy.tree.lede)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                VStack(spacing: 16) {
                    FamilyTreeDiagram(tree: tree, labels: labels ?? [:])
                    if tree.isAlone, let off, off.alsoRelated.isEmpty {
                        note(Copy.tree.alone(tree.center.name))
                    }
                    if labels == nil {
                        if !network.isConnected {
                            note(Copy.tree.labelsOffline)
                        } else if labelsFailed {
                            note(Copy.tree.labelsFailed)
                        }
                    }
                    if !waiting.isEmpty {
                        note(Copy.tree.waiting(waiting))
                    }
                }
                .frame(maxWidth: .infinity)

                if authService.access.canContribute(to: tree.center) {
                    addSection(tree)
                }
                if let off {
                    alsoRelated(off.alsoRelated, labels: labels ?? [:])
                    notConnected(off.notConnected, center: tree.center)
                }
            }
            .padding()
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .refreshable {
            let pulledAt = syncService.lastSyncDate
            await syncService.pullFamilyData()
            // A pull that landed has already asked again.
            if syncService.lastSyncDate == pulledAt { await loadLabels() }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Adding

    private func addSection(_ tree: FamilyTree) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 2)
        return VStack(spacing: 12) {
            heading(Copy.tree.addTo(tree.center.name))
                .multilineTextAlignment(.center)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Self.addable, id: \.stated) { option in
                    Button {
                        sheet = .add(option.stated, of: tree.center)
                    } label: {
                        Text(option.title).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
            if tree.isAlone && people.contains(where: { $0.id != tree.center.id && $0.serverId != nil }) {
                Button(Copy.tree.linkExisting) {
                    sheet = .link(tree.center, to: nil)
                }
                .frame(minHeight: 44)
                .disabled(!network.isConnected)
                if !network.isConnected {
                    note(Copy.tree.linkOffline)
                }
            }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Who the tree can't reach

    @ViewBuilder
    private func alsoRelated(_ people: [Person], labels: [Int: String]) -> some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                heading(Copy.tree.alsoRelated)
                ForEach(people) { person in
                    TreePersonRow(person: person, relation: person.serverId.flatMap { labels[$0] } ?? "")
                }
            }
        }
    }

    @ViewBuilder
    private func notConnected(_ people: [Person], center: Person) -> some View {
        if !people.isEmpty {
            let access = authService.access
            VStack(alignment: .leading, spacing: 8) {
                heading(Copy.tree.notConnected)
                Text(Copy.tree.notConnectedHint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !network.isConnected && people.contains(where: { access.canContribute(to: $0) }) {
                    Text(Copy.tree.linkOffline)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(people) { person in
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                        : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        TreePersonRow(person: person, relation: "")
                        if access.canContribute(to: person) {
                            Button(Copy.tree.link) {
                                sheet = .link(person, to: center)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .disabled(!network.isConnected)
                            .accessibilityLabel(Copy.tree.linkPerson(person.name, to: center.name))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Labels

    private func loadLabels() async {
        guard let centerId else { return }
        let read = PersonRelationService().labels(subjectId: centerId)
        if fetchedLabels == nil, let cached = await read.cached() {
            fetchedLabels = cached.value.byPersonId
        }
        guard network.isConnected else { return }
        do {
            let live = try await read.live()
            guard !Task.isCancelled else { return }
            fetchedLabels = live.byPersonId
            labelsFailed = false
        } catch {
            guard !Task.isCancelled else { return }
            labelsFailed = true
            AppLog.ui.info("Relation labels unavailable: \(String(describing: error), privacy: .public)")
        }
    }
}
