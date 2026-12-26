import SwiftUI

struct EventHighlightsSection: View {
    let eventId: Int
    let eventWord: String
    let editable: Bool
    let refreshedAt: Date?

    @Environment(ActivityService.self) private var service
    @Environment(NetworkMonitor.self) private var network
    @State private var data: EventHighlightsDTO?
    @State private var loadFailed = false
    @State private var loadVersion = 0
    @State private var presentation: Presentation?

    private typealias Strings = Copy.highlights

    private struct LoadKey: Equatable {
        let refreshedAt: Date?
        let online: Bool
    }

    private enum Presentation: Identifiable {
        case play(EventHighlightSetDTO)
        case edit(EventHighlightSetDTO, EventHighlightsDTO)

        var id: String {
            switch self {
            case .play(let set): "play-\(set.id)"
            case .edit(let set, _): "edit-\(set.id)"
            }
        }
    }

    var body: some View {
        let sets = data?.sets.filter { !$0.clips.isEmpty || (editable && data?.clips.isEmpty == false) } ?? []
        VStack(alignment: .leading, spacing: 8) {
            if !sets.isEmpty || loadFailed {
                GroupBox(Strings.title) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(sets) { set in
                            setRow(set)
                        }
                        if loadFailed {
                            Text(Strings.loadFailed)
                                .foregroundStyle(.secondary)
                            Button(Copy.video.tryAgain) { Task { await load() } }
                                .disabled(!network.isConnected)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .task(id: LoadKey(refreshedAt: refreshedAt, online: network.isConnected)) {
            if network.isConnected { await load() }
        }
        .sheet(item: $presentation) { item in
            switch item {
            case .play(let set):
                EventHighlightsPlayer(set: set, title: name(set))
            case .edit(let set, let source):
                EventHighlightEditor(
                    eventId: eventId, title: name(set),
                    set: set, source: source,
                    onChanged: {
                        loadVersion += 1
                        data = $0
                        loadFailed = false
                    }
                )
            }
        }
    }

    private func setRow(_ set: EventHighlightSetDTO) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(name(set))
                    .font(.subheadline.weight(.semibold))
                Text(set.clips.isEmpty ? Strings.empty : ClipTimes.countText(set.clips.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !set.clips.isEmpty {
                Button {
                    presentation = .play(set)
                } label: {
                    Image(systemName: "play.fill")
                }
                .accessibilityLabel("Play \(name(set))")
            }
            if editable, let data {
                Button {
                    presentation = .edit(set, data)
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityLabel("Edit \(name(set))")
                .disabled(!network.isConnected)
            }
        }
        .buttonStyle(.bordered)
    }

    private func name(_ set: EventHighlightSetDTO) -> String {
        Strings.name(personId: set.id, name: set.name, eventWord: eventWord)
    }

    private func load() async {
        loadVersion += 1
        let version = loadVersion
        do {
            let loaded = try await service.eventHighlights(eventId: eventId)
            guard !Task.isCancelled, version == loadVersion else { return }
            data = loaded
            loadFailed = false
        } catch {
            if !Task.isCancelled, version == loadVersion { loadFailed = true }
        }
    }
}

private struct EventHighlightEditor: View {
    let eventId: Int
    let title: String
    let onChanged: (EventHighlightsDTO) -> Void

    @Environment(ActivityService.self) private var service
    @Environment(\.dismiss) private var dismiss
    @State private var source: EventHighlightsDTO
    @State private var set: EventHighlightSetDTO
    @State private var draft: [Int]
    @State private var isBusy = false
    @State private var needsReload = false
    @State private var error: String?

    private typealias Strings = Copy.highlights

    init(
        eventId: Int, title: String, set: EventHighlightSetDTO, source: EventHighlightsDTO,
        onChanged: @escaping (EventHighlightsDTO) -> Void
    ) {
        self.eventId = eventId
        self.title = title
        self.onChanged = onChanged
        _source = State(initialValue: source)
        _set = State(initialValue: set)
        _draft = State(initialValue: set.clips.map(\.id))
    }

    private var addable: [VideoClipDTO] {
        let picked = Set(draft)
        let clips = source.clips.filter { !picked.contains($0.id) }
        guard set.personId != 0 else { return clips }
        return clips.filter { $0.personIds.contains(set.personId) }
            + clips.filter { !$0.personIds.contains(set.personId) }
    }

    var body: some View {
        let byId = Dictionary(uniqueKeysWithValues: source.clips.map { ($0.id, $0) })
        NavigationStack {
            List {
                if let error {
                    Section {
                        Text(error)
                            .foregroundStyle(.red)
                        if needsReload {
                            Button(Strings.reload) { Task { await reload() } }
                        }
                    }
                }
                Section(title) {
                    if draft.isEmpty {
                        Text(Strings.empty).foregroundStyle(.secondary)
                        if set.personId == 0, !source.showSuggestion.isEmpty {
                            Button(Strings.useCast) { draft = source.showSuggestion }
                                .disabled(needsReload)
                        }
                    }
                    ForEach(draft, id: \.self) { id in
                        if let clip = byId[id], let index = draft.firstIndex(of: id) {
                            HStack {
                                HighlightClipRow(clip: clip)
                                Menu {
                                    Button("Move up", systemImage: "arrow.up") {
                                        draft.swapAt(index, index - 1)
                                    }
                                    .disabled(index == 0)
                                    Button("Move down", systemImage: "arrow.down") {
                                        draft.swapAt(index, index + 1)
                                    }
                                    .disabled(index == draft.count - 1)
                                    Button(role: .destructive) {
                                        draft.removeAll { $0 == id }
                                    } label: {
                                        Label("Remove", systemImage: "minus.circle")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }
                                .accessibilityLabel("Actions for \(clip.label)")
                                .disabled(needsReload)
                            }
                        }
                    }
                }
                if !addable.isEmpty {
                    Section(Strings.add) {
                        ForEach(addable) { clip in
                            Button {
                                draft.append(clip.id)
                            } label: {
                                HStack {
                                    HighlightClipRow(clip: clip)
                                    Image(systemName: "plus.circle")
                                }
                            }
                        }
                    }
                    .disabled(needsReload)
                }
            }
            .disabled(isBusy)
            .navigationTitle(Strings.edit)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isBusy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(isBusy || needsReload || draft == set.clips.map(\.id))
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private func save() async {
        guard !isBusy, !needsReload else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let saved = try await service.setHighlights(eventId: eventId, set: set, clipIds: draft)
            onChanged(source.replacing(saved))
            dismiss()
        } catch {
            self.error = error.localizedDescription
            needsReload = error.localizedDescription == Strings.changed
        }
    }

    private func reload() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let loaded = try await service.eventHighlights(eventId: eventId)
            onChanged(loaded)
            guard let current = loaded.sets.first(where: { $0.id == set.id }) else {
                dismiss()
                return
            }
            source = loaded
            set = current
            draft = current.clips.map(\.id)
            needsReload = false
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct HighlightClipRow: View {
    let clip: VideoClipDTO

    var body: some View {
        HStack {
            ClipThumbnail(link: clip.thumbUrl)
            VStack(alignment: .leading) {
                Text(clip.label).lineLimit(2)
                if !clip.peopleText.isEmpty {
                    Text(clip.peopleText).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Text(VideoDuration.format(milliseconds: ClipTimes.length(clip.bounds)))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
