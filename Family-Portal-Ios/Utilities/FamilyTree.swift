import Foundation

/// The people around one person, laid out as `familyTree` in frontend/lib/familyTree.ts does.
/// Someone related in several ways, as in a parent cycle, is drawn once in the closest place, except that a grandparent both parents share appears above each of them.
struct FamilyTree {
    struct Branch: Identifiable {
        let person: Person
        let parents: [Person]
        /// The two people above are former partners of each other.
        let parentsAreFormer: Bool

        var id: UUID { person.id }
    }

    let center: Person
    let parents: [Branch]
    let parentsAreFormer: Bool
    let siblings: [Person]
    let partners: [Person]
    let formerPartners: [Person]
    let children: [Person]

    /// Nobody is drawn around the center.
    var isAlone: Bool {
        parents.isEmpty && siblings.isEmpty && partners.isEmpty && formerPartners.isEmpty && children.isEmpty
    }

    /// `nil` when the center isn't on the roster. People who haven't synced have no server id for an edge to name, so they are left out.
    init?(center centerId: Int, people: [Person], relations: [RelationEdge]) {
        let byId = people.byServerId()
        guard let center = byId[centerId] else { return nil }

        let edges = Self.visibleEdges(relations, among: Set(byId.keys))
        var drawn: Set<Int> = [centerId]
        func unplaced(_ ids: [Int]) -> [Person] {
            Set(ids).subtracting(drawn).compactMap { byId[$0] }.sorted { FamilyGroups.isOlder($0, $1) }
        }
        func place(_ ids: [Int]) -> [Person] {
            let placed = unplaced(ids)
            drawn.formUnion(placed.compactMap(\.serverId))
            return placed
        }
        func areFormer(_ couple: [Person]) -> Bool {
            guard couple.count == 2, let first = couple[0].serverId, let second = couple[1].serverId else { return false }
            return RelationGraph.formerPartners(edges, of: first).contains(second)
        }

        let parents = place(RelationGraph.parents(edges, of: centerId))
        let partners = place(RelationGraph.partners(edges, of: centerId))
        let formerPartners = place(RelationGraph.formerPartners(edges, of: centerId))
        let siblings = place(RelationGraph.siblings(edges, of: centerId))
        let children = place(RelationGraph.children(edges, of: centerId))

        self.center = center
        self.parents = parents.map { person in
            let above = unplaced(person.serverId.map { RelationGraph.parents(edges, of: $0) } ?? [])
            return Branch(person: person, parents: above, parentsAreFormer: areFormer(above))
        }
        self.parentsAreFormer = areFormer(parents)
        self.siblings = siblings
        self.partners = partners
        self.formerPartners = formerPartners
        self.children = children
    }

    private static func visibleEdges(_ relations: [RelationEdge], among ids: Set<Int>) -> [RelationEdge] {
        relations.filter { $0.fromId != $0.toId && ids.contains($0.fromId) && ids.contains($0.toId) }
    }

    // MARK: - Who it can't reach

    struct Off {
        /// Labelled as related to the center, with no line to them. Never say why: that would reveal a hidden relative.
        let alsoRelated: [Person]
        /// No visible relation to anyone.
        let notConnected: [Person]
    }

    /// The people no walk through the tree from the center comes to — `offTree`. `labels` are `GetRelationLabels`' for the center.
    static func off(center centerId: Int, people: [Person], relations: [RelationEdge], labels: [Int: String]) -> Off {
        let byId = people.byServerId()
        let edges = visibleEdges(relations, among: Set(byId.keys))
        let linked = Set(edges.flatMap { [$0.fromId, $0.toId] })

        var neighbours: [Int: [Int]] = [:]
        for edge in edges {
            neighbours[edge.fromId, default: []].append(edge.toId)
            neighbours[edge.toId, default: []].append(edge.fromId)
        }
        var reached: Set<Int> = [centerId]
        var queue = [centerId]
        while let id = queue.popLast() {
            for next in neighbours[id] ?? [] where reached.insert(next).inserted {
                queue.append(next)
            }
        }

        let unreached = byId.filter { !reached.contains($0.key) }
        func isLabelled(_ id: Int) -> Bool { labels[id]?.isEmpty == false }
        return Off(
            alsoRelated: unreached.filter { isLabelled($0.key) }.map(\.value).sorted { FamilyGroups.isOlder($0, $1) },
            notConnected: unreached
                .filter { !linked.contains($0.key) && !isLabelled($0.key) && ($0.value.relationship ?? "").isEmpty }
                .map(\.value).sorted { FamilyGroups.isOlder($0, $1) }
        )
    }

    /// What everyone is to the center: the server's answer or, before there is one, what the roster says when the center is the viewer's own person. `nil` when neither is known.
    static func labels(fetched: [Int: String]?, center: Person, ownPersonId: Int?, people: [Person]) -> [Int: String]? {
        if let fetched { return fetched }
        guard let ownPersonId, center.serverId == ownPersonId else { return nil }
        return people.byServerId().compactMapValues(\.relationship)
    }

    // MARK: - Where it opens

    /// The viewer's own person, or else the first immediate child — `treeStart`.
    static func start(people: [Person], relations: [RelationEdge], ownFamilyId: Int?, ownPersonId: Int?) -> Person? {
        let synced = people.filter { $0.serverId != nil }
        return synced.first { $0.serverId == ownPersonId }
            ?? FamilyGroups.chipOrder(people: synced, relations: relations, ownFamilyId: ownFamilyId).first
            ?? Person.roster(in: synced).first
    }
}
