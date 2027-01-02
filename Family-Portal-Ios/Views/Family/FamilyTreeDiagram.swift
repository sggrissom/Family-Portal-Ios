import SwiftData
import SwiftUI

/// Parents and grandparents above, siblings and partners beside, children below. Larger text, or more ancestors than fit across a phone, turns it into lists under headings.
struct FamilyTreeDiagram: View {
    let tree: FamilyTree
    /// What each person is to the center, by server id.
    let labels: [Int: String]

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isCompact: Bool { sizeClass == .compact }

    private var isStacked: Bool {
        if typeSize.isAccessibilitySize { return true }
        let columnsAbove = tree.parents.count * (tree.parents.map(\.parents.count).max() ?? 0)
        return isCompact && (typeSize >= .xxLarge || columnsAbove > 4)
    }

    private var gap: CGFloat { isCompact ? 8 : 24 }

    var body: some View {
        if isStacked {
            stacked
        } else {
            diagram
        }
    }

    private func relation(_ person: Person, former: Bool = false) -> String {
        person.serverId.flatMap { labels[$0] } ?? (former ? Copy.tree.formerPartner : "")
    }

    // MARK: - Diagram

    private var diagram: some View {
        VStack(spacing: 0) {
            if !tree.parents.isEmpty {
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(tree.parents) { branch in
                        VStack(spacing: 0) {
                            if !branch.parents.isEmpty {
                                grandparents(of: branch)
                            }
                            card(branch.person)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: CGFloat(tree.parents.count) * 380)
                .treeGroup(Copy.tree.parents, former: tree.parentsAreFormer)

                TreeJoin(count: tree.parents.count, former: tree.parentsAreFormer, gap: gap)
                    .frame(maxWidth: CGFloat(tree.parents.count) * 380)
            }

            level

            if !tree.children.isEmpty {
                TreeWrap(spacing: 8, minWidth: 100, maxWidth: 132) {
                    ForEach(tree.children) { card($0) }
                }
                .padding(.top, 12)
                .overlay(alignment: .top) {
                    Rectangle().fill(TreeStyle.line).frame(height: 2)
                }
                .treeGroup(Copy.tree.children)
            }
        }
    }

    private func grandparents(of branch: FamilyTree.Branch) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(branch.parents) { person in
                    card(person).frame(maxWidth: .infinity)
                }
            }
            .treeGroup(Copy.tree.parentsOf(branch.person.name), former: branch.parentsAreFormer)

            TreeJoin(count: branch.parents.count, former: branch.parentsAreFormer, gap: gap)
        }
    }

    /// The center, with equal room on each side so that it stays under the line from its parents.
    private var level: some View {
        HStack(alignment: .top, spacing: gap) {
            VStack(alignment: .trailing, spacing: 8) {
                ForEach(tree.siblings) { card($0) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .treeGroup(Copy.tree.siblings)

            centerCard
                .frame(width: isCompact ? 128 : 168)

            partnerCards
                .frame(maxWidth: .infinity, alignment: .leading)
                .treeGroup(Copy.tree.partners)
        }
        .padding(.bottom, tree.children.isEmpty ? 0 : 16)
        .background {
            if !tree.children.isEmpty {
                Rectangle()
                    .fill(TreeStyle.line)
                    .frame(width: 2)
                    .padding(.top, 20)
            }
        }
    }

    private var partnerCards: some View {
        let beside = tree.partners + tree.formerPartners
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(beside.enumerated()), id: \.element.id) { index, person in
                let former = index >= tree.partners.count
                card(person, former: former)
                    .background(alignment: .topLeading) {
                        PartnerLine(isFirst: index == 0, isLast: index == beside.count - 1, former: former)
                            .frame(width: gap)
                            .offset(x: -gap)
                    }
            }
        }
    }

    private func card(_ person: Person, former: Bool = false) -> some View {
        NavigationLink(value: AppRoute.tree(person.id)) {
            TreePersonLabel(person: person, relation: relation(person, former: former))
                .padding(.vertical, 10)
                .padding(.horizontal, 4)
                .frame(maxWidth: 168)
                .treeCard(former: former)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Copy.tree.recenterHint)
    }

    private var centerCard: some View {
        NavigationLink(value: AppRoute.person(tree.center.id)) {
            VStack(spacing: 6) {
                TreePersonLabel(person: tree.center, relation: "", avatarSize: 64)
                openProfile.font(.caption.weight(.semibold))
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .treeCard(centered: true)
        }
        .buttonStyle(.plain)
    }

    private var openProfile: some View {
        Text(Copy.tree.openProfile).underline()
    }

    // MARK: - Lists

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(tree.parents) { branch in
                list(Copy.tree.parentsOf(branch.person.name), branch.parents, areFormer: branch.parentsAreFormer)
            }
            list(Copy.tree.parents, tree.parents.map(\.person), areFormer: tree.parentsAreFormer)

            NavigationLink(value: AppRoute.person(tree.center.id)) {
                VStack(alignment: .leading, spacing: 8) {
                    TreePersonLabel(person: tree.center, relation: "", isRow: true)
                    openProfile.font(.subheadline.weight(.semibold))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .treeCard(centered: true)
            }
            .buttonStyle(.plain)

            list(Copy.tree.currentPartners, tree.partners)
            list(Copy.tree.formerPartners, tree.formerPartners, former: true)
            list(Copy.tree.siblings, tree.siblings)
            list(Copy.tree.children, tree.children)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func list(_ title: String, _ people: [Person], areFormer: Bool = false, former: Bool = false) -> some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if areFormer {
                    Text(Copy.tree.formerPartners)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(people) { person in
                    TreePersonRow(person: person, relation: relation(person, former: former), former: former)
                }
            }
        }
    }
}

// MARK: - People

/// A full-width card for one person, which opens their tree.
struct TreePersonRow: View {
    let person: Person
    let relation: String
    var former = false

    var body: some View {
        NavigationLink(value: AppRoute.tree(person.id)) {
            TreePersonLabel(person: person, relation: relation, isRow: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .treeCard(former: former)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Copy.tree.recenterHint)
    }
}

/// Someone's picture, name, what they are to the center, and age.
private struct TreePersonLabel: View {
    let person: Person
    let relation: String
    var avatarSize: CGFloat = 44
    var isRow = false

    var body: some View {
        let detail = [relation, PersonAge.note(person.life)].filter { !$0.isEmpty }.joined(separator: " · ")
        let layout = isRow ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 6))
        layout {
            PersonAvatarView(person: person, size: avatarSize)
            VStack(alignment: isRow ? .leading : .center, spacing: 2) {
                Text(person.name)
                    .font(isRow ? .body.weight(.semibold) : .footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                if !detail.isEmpty {
                    Text(detail)
                        .font(isRow ? .subheadline : .caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(isRow ? .leading : .center)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Lines and cards

private enum TreeStyle {
    static let line = Color(.systemGray2)
    static let dash: [CGFloat] = [5, 4]

    static func stroke(dashed: Bool) -> StrokeStyle {
        StrokeStyle(lineWidth: 2, dash: dashed ? dash : [])
    }
}

private extension View {
    func treeCard(centered: Bool = false, former: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return background {
            shape.fill(Color(.secondarySystemGroupedBackground))
            if centered {
                shape.fill(Color.accentColor.opacity(0.12))
            }
        }
        .overlay {
            if centered {
                shape.strokeBorder(Color.accentColor, lineWidth: 2)
            } else if former {
                shape.strokeBorder(TreeStyle.line, style: TreeStyle.stroke(dashed: true))
            } else {
                shape.strokeBorder(Color(.separator), lineWidth: 1)
            }
        }
        .contentShape(shape)
    }

    /// Names a group of cards for VoiceOver, which can't see the lines.
    func treeGroup(_ label: String, former: Bool = false) -> some View {
        accessibilityElement(children: .contain)
            .accessibilityLabel(former ? "\(label), \(Copy.tree.formerPartners)" : label)
    }
}

/// From a couple, or one person, down to whoever is below. Dashed and worded when the two are former partners.
private struct TreeJoin: View {
    let count: Int
    let former: Bool
    let gap: CGFloat

    private let barY: CGFloat = 16

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let column = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            let centers = (0..<count).map { column / 2 + CGFloat($0) * (column + gap) }

            Path { path in
                for x in centers {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: barY))
                }
                path.move(to: CGPoint(x: size.width / 2, y: former ? 36 : barY))
                path.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            }
            .stroke(TreeStyle.line, style: TreeStyle.stroke(dashed: false))

            Path { path in
                path.move(to: CGPoint(x: centers.first ?? 0, y: barY))
                path.addLine(to: CGPoint(x: centers.last ?? 0, y: barY))
            }
            .stroke(TreeStyle.line, style: TreeStyle.stroke(dashed: former))

            if former {
                Text(Copy.tree.formerPartners)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .position(x: size.width / 2, y: 26)
            }
        }
        .frame(height: former ? 48 : 32)
        .accessibilityHidden(true)
    }
}

/// From the center to one partner, in the gap before their card. Several partners branch off one upright line.
private struct PartnerLine: View {
    let isFirst: Bool
    let isLast: Bool
    let former: Bool

    private let branchY: CGFloat = 40

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let middle = size.width / 2

            if !(isFirst && isLast) {
                Path { path in
                    path.move(to: CGPoint(x: middle, y: isFirst ? branchY : 0))
                    path.addLine(to: CGPoint(x: middle, y: isLast ? branchY : size.height + 8))
                }
                .stroke(TreeStyle.line, style: TreeStyle.stroke(dashed: false))
            }

            Path { path in
                path.move(to: CGPoint(x: isFirst ? 0 : middle, y: branchY))
                path.addLine(to: CGPoint(x: size.width, y: branchY))
            }
            .stroke(TreeStyle.line, style: TreeStyle.stroke(dashed: former))
        }
        .accessibilityHidden(true)
    }
}

/// Equal-width cells in centered rows, no wider than they need.
private nonisolated struct TreeWrap: Layout {
    let spacing: CGFloat
    let minWidth: CGFloat
    let maxWidth: CGFloat

    private func grid(width: CGFloat?, count: Int) -> (columns: Int, cell: CGFloat) {
        guard let width, width.isFinite else { return (max(count, 1), maxWidth) }
        // The sliver keeps a width this layout reported itself from rounding down to one column fewer.
        let fitting = Int((width + spacing) / (minWidth + spacing) + 0.001)
        let columns = max(1, min(count, fitting))
        return (columns, max(0, min(maxWidth, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))))
    }

    private func rows(_ subviews: Subviews, columns: Int, cell: CGFloat) -> [(subviews: [LayoutSubview], height: CGFloat)] {
        stride(from: 0, to: subviews.count, by: columns).map { start in
            let row = (start..<min(start + columns, subviews.count)).map { subviews[$0] }
            let height = row.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }.max() ?? 0
            return (row, height)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let (columns, cell) = grid(width: proposal.width, count: subviews.count)
        let heights = rows(subviews, columns: columns, cell: cell).map(\.height)
        return CGSize(
            width: CGFloat(columns) * cell + CGFloat(columns - 1) * spacing,
            height: heights.reduce(0, +) + CGFloat(heights.count - 1) * spacing
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let (columns, cell) = grid(width: bounds.width, count: subviews.count)
        var y = bounds.minY
        for row in rows(subviews, columns: columns, cell: cell) {
            let width = CGFloat(row.subviews.count) * cell + CGFloat(row.subviews.count - 1) * spacing
            var x = bounds.midX - width / 2
            for subview in row.subviews {
                subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: cell, height: row.height))
                x += cell + spacing
            }
            y += row.height + spacing
        }
    }
}
