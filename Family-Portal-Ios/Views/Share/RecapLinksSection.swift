import SwiftUI

/// What the share sheet needs to offer a recap link: the event, the server's revision of each performance, and why a link can't be made right now, if it can't.
struct RecapLinkContext {
    let eventId: Int
    let revisions: [Int: Int]
    let blocker: String?
}

/// The share sheet's **Recap link** section: pick the photos and videos and the preview picture, publish the preview at an account-free page, then copy or send it, and turn off this event's links. Online only, never queued.
struct RecapLinksSection: View {
    let context: RecapLinkContext
    let share: CompetitionShare
    let labels: ActivityLabels
    /// Where the sender's media ticks and preview choice live, beside the rest of the preview's options.
    @Binding var options: CompetitionShare.Options

    @Environment(ActivityService.self) private var service

    @State private var links: [RecapLinkDTO] = []
    @State private var loadError: String?
    @State private var expiresInDays = 30
    @State private var introduction = ""
    @State private var confirming = false
    @State private var publishing = false
    @State private var created: URL?
    @State private var copied = false
    @State private var error: String?
    @State private var revoking: Int?
    @State private var highlights: EventHighlightsDTO?
    @State private var highlightsError: String?
    @State private var highlightSelections: [Int: Bool] = [:]
    @State private var showsPortraits = false
    @State private var allowsDownloads = false

    private typealias Strings = Copy.share.recapLink

    private var publicIntroduction: String? {
        let text = String(introduction.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        return text.isEmpty ? nil : text
    }

    private var recap: CompetitionShare {
        share.addingHighlights(highlights, selections: highlightSelections)
    }

    var body: some View {
        Section {
            if let created {
                createdRows(created)
            } else if let blocker = context.blocker {
                Text(blocker)
                    .foregroundStyle(.secondary)
            } else if confirming {
                Text(Strings.confirm(included, showsNames: recap.showsNames, lasts: lasts))
                if let publicIntroduction {
                    Text(publicIntroduction)
                }
                if allowsDownloads {
                    Text(Strings.downloadsNote)
                        .font(.footnote)
                }
                Button {
                    Task { await publish() }
                } label: {
                    HStack {
                        Text(Strings.publish)
                        if publishing {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(publishing || highlights == nil || recap.routines.isEmpty)
                Button(Strings.cancel, role: .cancel) { confirming = false }
                    .disabled(publishing)
            } else {
                TextField("Introduction for link recipients (optional)", text: $introduction, axis: .vertical)
                highlightRows
                mediaRows
                if recap.showsNames {
                    Toggle(Strings.showPortraits, isOn: $showsPortraits)
                }
                Toggle(Strings.allowDownloads, isOn: $allowsDownloads)
                if allowsDownloads {
                    Text(Strings.downloadsNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Picker(Strings.lasts, selection: $expiresInDays) {
                    ForEach(Strings.expiryOptions, id: \.days) { option in
                        Text(option.label).tag(option.days)
                    }
                }
                Button {
                    error = nil
                    confirming = true
                } label: {
                    Label(Strings.create, systemImage: "link")
                }
                .disabled(highlights == nil || recap.routines.isEmpty)
            }

            if let error {
                Text(error)
                    .foregroundStyle(.red)
            }
        } header: {
            Text(Strings.title)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(Strings.explain)
                Text(Strings.turnOffNote)
            }
        }
        .task(id: context.eventId) { await load() }
        .task(id: context.blocker) {
            guard context.blocker == nil else { return }
            await loadHighlights()
        }

        if loadError != nil || !links.isEmpty {
            Section(Strings.existing) {
                if let loadError {
                    Text(loadError)
                        .foregroundStyle(.secondary)
                }
                ForEach(links) { link in
                    linkRow(link)
                }
            }
        }
    }

    /// The performance's or the event's media and clips, under the name the picker shows it by.
    private struct MediaGroup: Identifiable {
        let id: Int
        let title: String
        let media: [CompetitionShare.Media]
    }

    private var mediaGroups: [MediaGroup] {
        let event = MediaGroup(id: 0, title: recap.eventName, media: recap.media)
        let performances = recap.routines.flatMap { routine in
            routine.performances.map { performance in
                MediaGroup(
                    id: performance.id,
                    title: [routine.name, performance.when, performance.matchup].compactMap { $0 }.joined(separator: " · "),
                    media: performance.media
                )
            }
        }
        return ([event] + performances).filter { !$0.media.isEmpty }
    }

    @ViewBuilder
    private var highlightRows: some View {
        if let highlightsError {
            Text(highlightsError)
                .foregroundStyle(.secondary)
            Button(Copy.video.tryAgain) { Task { await loadHighlights() } }
        } else if highlights == nil {
            ProgressView(Strings.loadingHighlights)
        } else if !recap.highlightChoices.isEmpty {
            Text(Strings.highlightsTitle)
                .font(.subheadline.weight(.semibold))
            ForEach(recap.highlightChoices) { choice in
                Toggle(isOn: Binding(
                    get: { highlightSelections[choice.id] ?? choice.included },
                    set: { highlightSelections[choice.id] = $0 }
                )) {
                    VStack(alignment: .leading) {
                        Text(Copy.highlights.name(personId: choice.id, name: choice.name, eventWord: labels.event))
                        Text(choice.includesOmittedRoutines
                             ? Strings.highlightsOutsideRoutines(ClipTimes.countText(choice.clips.count))
                             : ClipTimes.countText(choice.clips.count))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var mediaRows: some View {
        let groups = mediaGroups
        if !groups.isEmpty {
            let hasVideos = groups.contains { $0.media.contains { $0.kind == .video } }
            VStack(alignment: .leading, spacing: 2) {
                Text(hasVideos ? Strings.mediaTitleWithVideos : Strings.mediaTitle)
                    .font(.subheadline.weight(.semibold))
                Text(Strings.mediaNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 6) {
                    Text(group.title)
                        .font(.subheadline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(group.media) { item in
                                mediaTile(item, label: label(item, in: group))
                            }
                        }
                    }
                }
            }
        }
        if !recap.previewChoices.isEmpty {
            let labels = Dictionary(
                groups.flatMap { group in
                    group.media.map { (CompetitionShare.PreviewChoice.media($0.id), label($0, in: group)) }
                } + recap.includedHighlightClips.map { (.clip($0.id), $0.label) },
                uniquingKeysWith: { first, _ in first }
            )
            VStack(alignment: .leading, spacing: 6) {
                Text(Strings.previewTitle)
                    .font(.subheadline.weight(.semibold))
                Text(Strings.previewNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        previewTile(selected: recap.preview == nil, label: Strings.noImage) {
                            options.preview = .noImage
                        } content: {
                            Text(Strings.noImage)
                                .font(.caption)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color.secondary.opacity(0.12))
                        }
                        ForEach(recap.previewChoices) { item in
                            previewTile(selected: recap.preview == item.id, label: labels[item.id] ?? "") {
                                options.preview = item.id
                            } content: {
                                if case .media(let id) = item.id {
                                    thumbnail(id)
                                } else {
                                    ClipThumbnail(link: item.thumbUrl, width: 72, height: 72)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Numbered by kind within its group, as the web labels them: "Video 1, Rise Up".
    private func label(_ item: CompetitionShare.Media, in group: MediaGroup) -> String {
        let n = (group.media.filter { $0.kind == item.kind }.firstIndex { $0.id == item.id } ?? 0) + 1
        return item.kind == .video ? Strings.videoLabel(n, group.title) : Strings.photoLabel(n, group.title)
    }

    private func thumbnail(_ id: Int) -> some View {
        RemotePhotoView(remoteId: id, size: .thumb)
            .frame(width: 72, height: 72)
            .clipped()
            .videoBadge(remoteId: id)
    }

    private func mediaTile(_ item: CompetitionShare.Media, label: String) -> some View {
        Button {
            if options.unpicked.contains(item.id) {
                options.unpicked.remove(item.id)
            } else {
                options.unpicked.insert(item.id)
            }
        } label: {
            thumbnail(item.id)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .opacity(item.isUploading ? 0.35 : (item.included ? 1 : 0.6))
                .overlay(alignment: .bottom) {
                    if item.isUploading {
                        Text(Strings.stillUploading)
                            .font(.caption2.weight(.medium))
                            .multilineTextAlignment(.center)
                            .padding(2)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if !item.isUploading {
                        Image(systemName: item.included ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, item.included ? Color.accentColor : Color.black.opacity(0.3))
                            .padding(4)
                    }
                }
        }
        .buttonStyle(.borderless)
        .disabled(item.isUploading)
        .accessibilityLabel(item.isUploading ? "\(label), \(Strings.stillUploading.lowercased())" : label)
        .accessibilityAddTraits(item.included ? .isSelected : [])
    }

    private func previewTile<Content: View>(
        selected: Bool,
        label: String,
        action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Button(action: action) {
            content()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 3)
                )
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// "2 routines, 1 video, 2 clips and 3 photos", counting only what's ticked.
    private var included: String {
        let picked = (recap.media + recap.routines.flatMap(\.performances).flatMap(\.media)).filter(\.included)
        let videos = picked.filter { $0.kind == .video }.count
        let photos = picked.count - videos
        let clipCount = recap.includedHighlightClips.count
        let parts = [
            count(recap.routines.count),
            videos > 0 ? Strings.videoCount(videos) : nil,
            clipCount > 0 ? ClipTimes.countText(clipCount) : nil,
            photos > 0 ? Strings.photoCount(photos) : nil,
        ].compactMap { $0 }
        guard parts.count > 1 else { return parts[0] }
        return parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1]
    }

    @ViewBuilder
    private func createdRows(_ url: URL) -> some View {
        Text(Strings.created)
            .font(.footnote)
            .foregroundStyle(.secondary)
        Text(url.absoluteString)
            .font(.footnote.monospaced())
            .textSelection(.enabled)
            .lineLimit(2)
        Button {
            UIPasteboard.general.url = url
            copied = true
        } label: {
            Label(copied ? Copy.share.copied : Strings.copy, systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        ShareLink(item: url) {
            Label(Copy.share.action, systemImage: "square.and.arrow.up")
        }
    }

    private func linkRow(_ link: RecapLinkDTO) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Strings.createdBy(day(link.createdAt), link.createdByName))
                Text(details(link))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if link.canRevoke {
                Button(link.expired ? Strings.remove : Strings.turnOff, role: .destructive) {
                    Task { await revoke(link) }
                }
                .buttonStyle(.borderless)
                .disabled(revoking != nil)
            }
        }
        .opacity(link.expired ? 0.6 : 1)
    }

    private var lasts: String {
        expiresInDays > 0 ? Strings.forDays(expiresInDays) : Strings.untilTurnedOff
    }

    private func count(_ n: Int) -> String {
        "\(n) \((n == 1 ? labels.entry : labels.entryPlural).lowercased())"
    }

    private func details(_ link: RecapLinkDTO) -> String {
        let expiry = link.expired
            ? Strings.expired
            : link.expiresAt.map { Strings.expires(day($0)) } ?? Strings.noExpiry
        return [
            count(link.routineCount), link.snapshotLabel.isEmpty ? nil : link.snapshotLabel,
            link.allowsDownloads ? Strings.downloadsEnabled : nil, expiry,
        ]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    /// Created and expiry times are real instants, so they read in the phone's own time zone.
    private func day(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    private func load() async {
        do {
            links = try await service.recapLinks(eventId: context.eventId)
            loadError = nil
        } catch {
            if context.blocker == nil { loadError = Strings.loadFailed }
        }
    }

    private func loadHighlights() async {
        highlightsError = nil
        do {
            let data = try await service.eventHighlights(eventId: context.eventId)
            guard !Task.isCancelled else { return }
            highlights = data
        } catch {
            if !Task.isCancelled { highlightsError = Strings.highlightsFailed }
        }
    }

    private func publish() async {
        guard !publishing, highlights != nil, context.blocker == nil, !recap.routines.isEmpty else { return }
        publishing = true
        error = nil
        defer { publishing = false }
        do {
            let response = try await service.createRecapLink(
                eventId: context.eventId,
                expiresInDays: expiresInDays,
                recap: recap.recapInput(
                    revisions: context.revisions, introduction: publicIntroduction,
                    showsPortraits: showsPortraits, allowsDownloads: allowsDownloads
                )
            )
            created = URL(string: response.url)
            copied = false
            confirming = false
            links.insert(response.link, at: 0)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func revoke(_ link: RecapLinkDTO) async {
        guard revoking == nil else { return }
        revoking = link.id
        error = nil
        defer { revoking = nil }
        do {
            try await service.revokeRecapLink(id: link.id)
            links.removeAll { $0.id == link.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
