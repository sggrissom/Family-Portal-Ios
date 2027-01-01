import OSLog
import SwiftUI
import UIKit

/// A clip being made or edited: the web's `ClipDraft`. `id` is nil for a new clip.
nonisolated struct ClipDraft: Equatable, Sendable {
    var id: Int?
    var revision: Int = 0
    var bounds: ClipBounds
    var posterMs: Int
    var title: String = ""
    var personIds: [Int] = []
}

/// One video's clips: the list from `ListVideoClips`, which one is selected, a `?clip=` link waiting for the list, and the editor's draft. Asked on each visit and never stored, like the playback links; saving needs a connection and is never queued.
@MainActor
@Observable
final class VideoClipsModel {
    /// What the player should be held to: the draft while previewing it, else the selected clip, else the whole video.
    nonisolated struct PlayerBounds: Equatable, Sendable {
        var clip: ClipBounds?
        var loop: Bool
        var playRequest: Int = 0
    }

    enum Phase: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .idle
    private(set) var clips: [VideoClipDTO] = []
    /// Who can be tagged on this video's clips, the performance's cast first.
    private(set) var people: [ClipPersonChoiceDTO] = []
    private(set) var playRequest = 0
    private(set) var selectedId: Int?
    /// The clip whose link was copied last, for the checkmark.
    private(set) var copiedId: Int?
    /// A `?clip=` link to a clip this video doesn't have, or one the server won't show: the page is not found.
    private(set) var linkMissing = false
    private(set) var draft: ClipDraft?
    /// The draft plays on a loop; off, the player is unbounded so set-at-playhead can reach outside the draft.
    private(set) var previewing = false
    /// Whether a change of `playerBounds` should start playing from the new start.
    private(set) var playOnChange = false
    private(set) var saving = false
    /// The last save, delete or reload that failed, in the server's words when it gave any.
    private(set) var error: String?
    /// The failure was a stale revision: offer Reload clips instead of Try again.
    private(set) var stale = false

    let videoId: Int
    let linkedId: Int?
    private var linkResolved: Bool
    private let apiClient: APIClient

    init(videoId: Int, linkedId: Int? = nil, apiClient: APIClient = .shared) {
        self.videoId = videoId
        self.linkedId = linkedId
        self.linkResolved = linkedId == nil
        self.apiClient = apiClient
    }

    /// The clip playing, if any; never one that is unplayable, and nothing while drafting.
    var selected: VideoClipDTO? {
        guard draft == nil else { return nil }
        return selectedId.flatMap { id in clips.first { $0.id == id && !$0.unplayable } }
    }

    var playerBounds: PlayerBounds {
        if let draft {
            return previewing ? PlayerBounds(clip: draft.bounds, loop: true) : PlayerBounds(clip: nil, loop: false)
        }
        return PlayerBounds(clip: selected?.bounds, loop: false, playRequest: playRequest)
    }

    /// Whether the linked clip is still being looked for, so the player should wait for it.
    var awaitingLink: Bool { !linkResolved }

    func load() async {
        guard phase == .idle || phase == .failed else { return }
        phase = .loading
        do {
            let response: ListVideoClipsResponseDTO = try await apiClient.callRPC(
                .listVideoClips,
                payload: ListVideoClipsRequestDTO(videoId: videoId)
            )
            apply(response.clips, people: response.people)
        } catch {
            AppLog.ui.error("Couldn't load the clips of video \(self.videoId): \(String(describing: error), privacy: .public)")
            phase = .failed
            if !linkResolved, VideoUploadService.refusalSentence(error) == VideoClipRefusal.notFound {
                linkResolved = true
                linkMissing = true
            }
        }
    }

    /// Takes a fresh list, selecting the linked clip the first time. Nil `people` keeps the choices already known.
    func apply(_ fresh: [VideoClipDTO], people: [ClipPersonChoiceDTO]? = nil) {
        clips = fresh
        if let people { self.people = people }
        phase = .loaded
        if !linkResolved, let linkedId {
            linkResolved = true
            if fresh.contains(where: { $0.id == linkedId }) {
                selectedId = linkedId
            } else {
                linkMissing = true
            }
        }
        if let selectedId, !fresh.contains(where: { $0.id == selectedId }) {
            self.selectedId = nil
        }
    }

    /// Selects a clip, or the full video with nil. A clip starts playing.
    func select(_ id: Int?) {
        selectedId = id
        if id != nil { playRequest += 1 }
        playOnChange = id != nil
    }

    // MARK: - Making and editing

    /// Opens the editor on a new clip; nil (a video too short, or a playhead too early) does nothing.
    func startDraft(_ seed: ClipBounds?) {
        guard let seed else { return }
        open(ClipDraft(bounds: seed, posterMs: ClipTimes.defaultPoster(seed)))
    }

    /// Opens the editor on a saved clip. An unplayable one starts from fresh bounds at its start, so saving fixes it.
    func startEdit(_ clip: VideoClipDTO, durationMs: Int) {
        let bounds = clip.unplayable
            ? ClipTimes.seed(playheadMs: Double(clip.startMs), durationMs: durationMs) ?? clip.bounds
            : clip.bounds
        open(ClipDraft(
            id: clip.id,
            revision: clip.revision,
            bounds: bounds,
            posterMs: ClipTimes.keepPosterInside(bounds, posterMs: clip.posterMs),
            title: clip.title,
            personIds: clip.personIds
        ))
    }

    func setEdge(_ edge: ClipEdge, videoMs: Double, durationMs: Int) {
        guard let draft else { return }
        setBounds(ClipTimes.setBoundary(draft.bounds, edge: edge, videoMs: videoMs, durationMs: durationMs))
    }

    func nudge(_ edge: ClipEdge, direction: Int, durationMs: Int) {
        guard let draft else { return }
        setBounds(ClipTimes.nudge(draft.bounds, edge: edge, direction: direction, durationMs: durationMs))
    }

    func movePoster(videoMs: Double) {
        guard let current = draft else { return }
        draft?.posterMs = ClipTimes.choosePoster(current.bounds, videoMs: videoMs)
    }

    func setTitle(_ title: String) {
        draft?.title = ClipTimes.limitTitle(title)
    }

    func togglePerson(_ personId: Int) {
        guard let current = draft else { return }
        draft?.personIds = ClipTimes.togglePerson(current.personIds, personId)
    }

    func togglePreview() {
        previewing.toggle()
        playOnChange = previewing
    }

    /// Leaves the editor; nothing is saved.
    func cancel() {
        guard !saving else { return }
        draft = nil
        previewing = false
        playOnChange = false
        error = nil
        stale = false
    }

    /// Creates or updates the clip. On success the editor closes on the saved clip; on failure the draft stays for Try again.
    func save() async {
        guard let draft, !saving else { return }
        saving = true
        error = nil
        stale = false
        defer { saving = false }
        do {
            let response: VideoClipResponseDTO
            if let id = draft.id {
                response = try await apiClient.callRPC(.updateVideoClip, payload: UpdateVideoClipRequestDTO(
                    id: id, revision: draft.revision,
                    startMs: draft.bounds.startMs, endMs: draft.bounds.endMs,
                    posterMs: draft.posterMs, title: draft.title, personIds: draft.personIds
                ))
            } else {
                response = try await apiClient.callRPC(.createVideoClip, payload: CreateVideoClipRequestDTO(
                    videoId: videoId,
                    startMs: draft.bounds.startMs, endMs: draft.bounds.endMs,
                    posterMs: draft.posterMs, title: draft.title, personIds: draft.personIds
                ))
            }
            let saved = response.clip
            clips = (clips.filter { $0.id != saved.id } + [saved]).sorted(by: Self.inStartOrder)
            self.draft = nil
            previewing = false
            selectedId = saved.id
            playOnChange = false
        } catch {
            failed(error, fallback: Copy.clips.saveFailed)
        }
    }

    /// Deletes one clip; the video and its other clips stay.
    func delete(_ clip: VideoClipDTO) async {
        error = nil
        stale = false
        do {
            let _: EmptyResponseDTO = try await apiClient.callRPC(
                .deleteVideoClip,
                payload: DeleteVideoClipRequestDTO(id: clip.id, revision: clip.revision)
            )
            clips.removeAll { $0.id == clip.id }
            if selectedId == clip.id { selectedId = nil }
        } catch {
            failed(error, fallback: Copy.clips.deleteFailed)
        }
    }

    /// After a stale edit: the list as it is now, with the editor closed.
    func reload() async {
        do {
            let response: ListVideoClipsResponseDTO = try await apiClient.callRPC(
                .listVideoClips,
                payload: ListVideoClipsRequestDTO(videoId: videoId)
            )
            cancel()
            apply(response.clips, people: response.people)
        } catch {
            failed(error, fallback: Copy.clips.reloadFailed)
        }
    }

    private func open(_ new: ClipDraft) {
        guard !saving else { return }
        draft = new
        selectedId = nil
        playOnChange = false
        previewing = false
        error = nil
        stale = false
    }

    private func setBounds(_ bounds: ClipBounds) {
        guard var current = draft else { return }
        current.posterMs = ClipTimes.keepPosterInside(bounds, posterMs: current.posterMs)
        current.bounds = bounds
        draft = current
        playOnChange = previewing
    }

    private func failed(_ error: Error, fallback: String) {
        AppLog.ui.error("Clip change on video \(self.videoId) failed: \(String(describing: error), privacy: .public)")
        let refusal = VideoUploadService.refusalSentence(error)
        stale = refusal == VideoClipRefusal.changed
        self.error = refusal ?? fallback
    }

    private static func inStartOrder(_ a: VideoClipDTO, _ b: VideoClipDTO) -> Bool {
        a.startMs != b.startMs ? a.startMs < b.startMs : a.id < b.id
    }

    func copyLink(_ clip: VideoClipDTO) {
        guard let url = DeepLink.clipURL(videoId: clip.sourceImageId, clipId: clip.id) else { return }
        UIPasteboard.general.url = url
        copiedId = clip.id
        AccessibilityNotification.Announcement(Copy.clips.linkCopied).post()
    }
}

/// The clips under a video's player: poster frame, title or time range, length and who added it. Tapping one plays it; the link button copies a link that opens it. Anyone who can edit the video also gets Create clip, Clip last 10 seconds, and Edit and Delete on every clip, as on the web; while a draft is open the editor stands in for the list.
struct VideoClipList: View {
    let clips: VideoClipsModel
    let player: VideoPlayerModel
    let canEdit: Bool
    let durationMs: Int

    @Environment(NetworkMonitor.self) private var network
    @State private var deleting: VideoClipDTO?

    private var creatable: Bool {
        canEdit && ClipTimes.seed(playheadMs: 0, durationMs: durationMs) != nil
    }

    var body: some View {
        if clips.draft != nil {
            ClipEditor(clips: clips, player: player, durationMs: durationMs)
        } else if !clips.clips.isEmpty || creatable {
            list
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(Copy.clips.heading)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if clips.selected != nil {
                    Button(Copy.clips.watchFullVideo) { clips.select(nil) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            if creatable {
                createButtons
            }
            if let error = clips.error {
                HStack(alignment: .firstTextBaseline) {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                    if clips.stale {
                        Button(Copy.clips.reload) { Task { await clips.reload() } }
                            .font(.footnote)
                            .disabled(!network.isConnected)
                    }
                }
            }
            ForEach(clips.clips) { clip in
                row(clip)
            }
        }
        .confirmationDialog(
            Copy.clips.deleteClip,
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible,
            presenting: deleting
        ) { clip in
            Button(Copy.clips.delete, role: .destructive) {
                Task { await clips.delete(clip) }
            }
        } message: { clip in
            Text(Copy.clips.deleteConfirm(clip.label))
        }
    }

    private var createButtons: some View {
        let playheadMs = min(player.position * 1000, Double(durationMs))
        let lastSeconds = ClipTimes.lastSeconds(playheadMs: playheadMs)
        return HStack(spacing: 8) {
            Button {
                clips.startDraft(ClipTimes.seed(playheadMs: playheadMs, durationMs: durationMs))
            } label: {
                Label(Copy.clips.create, systemImage: "scissors")
            }
            Button {
                clips.startDraft(lastSeconds)
            } label: {
                Label(Copy.clips.lastSeconds, systemImage: "gobackward.10")
            }
            .disabled(lastSeconds == nil)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func row(_ clip: VideoClipDTO) -> some View {
        let isSelected = clip.id == clips.selectedId && !clip.unplayable
        let length = clip.unplayable ? Copy.clips.unplayable : VideoDuration.format(milliseconds: ClipTimes.length(clip.bounds))
        return HStack(spacing: 8) {
            Button {
                clips.select(clip.id)
            } label: {
                HStack(spacing: 12) {
                    ClipThumbnail(link: clip.thumbUrl)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(clip.label)
                            .font(.subheadline)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if !clip.peopleText.isEmpty {
                            Label(clip.peopleText, systemImage: "person.2")
                                .font(.caption)
                                .lineLimit(2)
                                .accessibilityLabel(Copy.clips.peopleInClip(clip.peopleText))
                        }
                        if !clip.createdByName.isEmpty {
                            Text(Copy.clips.addedBy(clip.createdByName))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    Text(length)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(clip.unplayable)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            Button {
                clips.copyLink(clip)
            } label: {
                Image(systemName: clips.copiedId == clip.id ? "checkmark" : "link")
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Copy.clips.copyLinkTo(clip.label))

            if canEdit {
                Menu {
                    Button {
                        clips.startEdit(clip, durationMs: durationMs)
                    } label: {
                        Label(Copy.clips.editClip, systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        deleting = clip
                    } label: {
                        Label(Copy.clips.deleteClip, systemImage: "trash")
                    }
                    .disabled(!network.isConnected)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Copy.clips.manage(clip.label))
            }
        }
        .padding(8)
        .background(
            isSelected ? Color.accentColor.opacity(0.15) : Color(.secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 10)
        )
    }
}

/// Making or changing one clip: the web's `ClipEditor`. Two sliders for the edges, 0.1 s nudges that disable at their limits, set at playhead, a looping preview, the poster frame and a title. Nothing is saved until Save clip; a failure keeps the draft for Try again.
private struct ClipEditor: View {
    let clips: VideoClipsModel
    let player: VideoPlayerModel
    let durationMs: Int

    @Environment(NetworkMonitor.self) private var network
    @AccessibilityFocusState private var headingFocused: Bool

    private var playheadMs: Double { player.position * 1000 }

    var body: some View {
        if let draft = clips.draft {
            form(draft)
                .disabled(clips.saving)
                .onAppear { headingFocused = true }
        }
    }

    private func form(_ draft: ClipDraft) -> some View {
        let bounds = draft.bounds
        return VStack(alignment: .leading, spacing: 12) {
            Text(draft.id == nil ? Copy.clips.newClip : Copy.clips.editClip)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($headingFocused)

            ClipTimeline(bounds: bounds, posterMs: draft.posterMs, durationMs: durationMs) { edge, ms in
                clips.setEdge(edge, videoMs: ms, durationMs: durationMs)
            }

            HStack(spacing: 12) {
                Text(Copy.clips.startReadout(ClipTimes.time(bounds.startMs)))
                Text(Copy.clips.endReadout(ClipTimes.time(bounds.endMs)))
                Text(Copy.clips.lengthReadout(ClipTimes.time(ClipTimes.length(bounds))))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)

            edgeControls(.start, bounds: bounds)
            edgeControls(.end, bounds: bounds)

            Button {
                clips.togglePreview()
            } label: {
                Label(Copy.clips.loopPreview, systemImage: "repeat")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(clips.previewing ? .accentColor : .secondary)
            .accessibilityAddTraits(clips.previewing ? .isSelected : [])

            posterControls(draft)

            ClipPeopleChooser(clips: clips, selected: draft.personIds)

            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.clips.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(
                    Copy.clips.title,
                    text: Binding(get: { clips.draft?.title ?? "" }, set: { clips.setTitle($0) }),
                    prompt: Text(Copy.clips.titlePrompt)
                )
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)
            }

            if let error = clips.error {
                VStack(alignment: .leading, spacing: 4) {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                    if clips.stale {
                        Button(Copy.clips.reload) { Task { await clips.reload() } }
                            .font(.footnote)
                    } else {
                        Button(Copy.clips.tryAgain) { Task { await clips.save() } }
                            .font(.footnote)
                            .disabled(clips.saving)
                    }
                }
                .disabled(!network.isConnected)
            }
            if !network.isConnected {
                Text(Copy.clips.needsConnection)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button {
                    Task { await clips.save() }
                } label: {
                    Text(clips.saving ? Copy.clips.saving : Copy.clips.save)
                }
                .buttonStyle(.borderedProminent)
                .disabled(clips.saving || !network.isConnected)

                Button(Copy.clips.cancel) { clips.cancel() }
                    .buttonStyle(.bordered)
                    .disabled(clips.saving)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    private func edgeMs(_ edge: ClipEdge, _ bounds: ClipBounds) -> Int {
        edge == .start ? bounds.startMs : bounds.endMs
    }

    private func edgeControls(_ edge: ClipEdge, bounds: ClipBounds) -> some View {
        let nudges = HStack(spacing: 8) {
            Text(Copy.clips.edgeName(edge))
                .font(.subheadline)
                .frame(minWidth: 40, alignment: .leading)
                .accessibilityHidden(true)
            nudgeButton(edge, direction: -1, bounds: bounds)
            Text(ClipTimes.time(edgeMs(edge, bounds)))
                .font(.subheadline.monospacedDigit())
            nudgeButton(edge, direction: 1, bounds: bounds)
        }
        let setButton = Button(Copy.clips.setAtPlayhead(edge)) {
            clips.setEdge(edge, videoMs: playheadMs, durationMs: durationMs)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                nudges
                Spacer(minLength: 0)
                setButton
            }
            VStack(alignment: .leading, spacing: 6) {
                nudges
                setButton
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.clips.edgeName(edge))
    }

    private func nudgeButton(_ edge: ClipEdge, direction: Int, bounds: ClipBounds) -> some View {
        let moved = ClipTimes.nudge(bounds, edge: edge, direction: direction, durationMs: durationMs)
        return Button(direction < 0 ? Copy.clips.nudgeEarlier : Copy.clips.nudgeLater) {
            clips.nudge(edge, direction: direction, durationMs: durationMs)
        }
        .disabled(moved == bounds)
        .accessibilityLabel(Copy.clips.nudge(edge, later: direction > 0))
    }

    private func posterControls(_ draft: ClipDraft) -> some View {
        let bounds = draft.bounds
        let low = Double(bounds.startMs) / 1000
        let high = max(Double(bounds.endMs - 1) / 1000, low + 0.001)
        return VStack(alignment: .leading, spacing: 4) {
            Text(Copy.clips.posterFrame)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Slider(
                value: Binding(
                    get: { Double(clips.draft?.posterMs ?? bounds.startMs) / 1000 },
                    set: { clips.movePoster(videoMs: $0 * 1000) }
                ),
                in: low...high
            )
            .accessibilityLabel(Copy.clips.posterFrame)
            .accessibilityValue(ClipTimes.time(draft.posterMs))
            HStack {
                Text(Copy.clips.posterReadout(ClipTimes.time(draft.posterMs)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Button(Copy.clips.setPosterAtPlayhead) {
                    clips.movePoster(videoMs: playheadMs)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }
}

/// Who is in the clip: the web's `ClipPeopleChooser`. The performance's cast first when the video is attached to one, then the rest of the family, with anyone extended under More family.
private struct ClipPeopleChooser: View {
    let clips: VideoClipsModel
    let selected: [Int]

    var body: some View {
        if !clips.people.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(Copy.clips.people)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                FamilyPicker(people: clips.people.map(\.pickable), selected: Set(selected)) { shown in
                    firstList(choices(shown))
                } more: { shown in
                    options(choices(shown))
                }
            }
        }
    }

    private func choices(_ shown: [PickablePerson<Int>]) -> [ClipPersonChoiceDTO] {
        shown.compactMap { choice in clips.people.first { $0.id == choice.id } }
    }

    @ViewBuilder
    private func firstList(_ people: [ClipPersonChoiceDTO]) -> some View {
        let cast = people.filter(\.inCast)
        let rest = people.filter { !$0.inCast }
        if cast.isEmpty {
            options(rest)
        } else {
            group(Copy.clips.cast, cast)
            if !rest.isEmpty {
                group(Copy.clips.restOfFamily, rest)
            }
        }
    }

    private func group(_ heading: String, _ people: [ClipPersonChoiceDTO]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(heading)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            options(people)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(heading)
        }
    }

    private func options(_ people: [ClipPersonChoiceDTO]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(people) { person in
                chip(person)
            }
        }
    }

    private func chip(_ person: ClipPersonChoiceDTO) -> some View {
        let isOn = selected.contains(person.id)
        return Button {
            clips.togglePerson(person.id)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
                Text(person.name)
                    .font(.subheadline)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isOn ? Color.accentColor.opacity(0.18) : Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(person.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Two draggable and VoiceOver-adjustable boundaries on the video's timeline.
private struct ClipTimeline: View {
    let bounds: ClipBounds
    let posterMs: Int
    let durationMs: Int
    let onMove: (ClipEdge, Double) -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width - 44, 1)
            let total = Double(max(durationMs, 1))
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color(.tertiarySystemFill))
                    .frame(width: width, height: 8)
                    .offset(x: 22, y: 18)
                Rectangle()
                    .fill(Color.accentColor.opacity(0.4))
                    .frame(width: max(2, width * Double(ClipTimes.length(bounds)) / total), height: 8)
                    .offset(x: 22 + width * Double(bounds.startMs) / total, y: 18)
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 2, height: 16)
                    .offset(x: 22 + width * Double(posterMs) / total, y: 14)
                    .accessibilityHidden(true)
                handle(.start, ms: bounds.startMs, width: width, total: total)
                handle(.end, ms: bounds.endMs, width: width, total: total)
            }
            .coordinateSpace(name: "clipTimeline")
        }
        .frame(height: 44)
    }

    private func handle(_ edge: ClipEdge, ms: Int, width: CGFloat, total: Double) -> some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(Color.accentColor)
            .frame(width: 12, height: 28)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .position(x: 22 + width * Double(ms) / total, y: 22)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("clipTimeline"))
                .onChanged { value in
                    onMove(edge, Double((value.location.x - 22) / width) * total)
                })
            .accessibilityElement()
            .accessibilityLabel(edge == .start ? Copy.clips.clipStart : Copy.clips.clipEnd)
            .accessibilityValue(ClipTimes.time(ms))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onMove(edge, Double(ms + ClipTimes.nudgeMs))
                case .decrement: onMove(edge, Double(ms - ClipTimes.nudgeMs))
                @unknown default: break
                }
            }
    }
}

/// A clip's poster frame, or a film mark until the server has made one.
struct ClipThumbnail: View {
    let link: String
    var width: CGFloat = 64
    var height: CGFloat = 40

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(.tertiarySystemFill)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "film")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
        .task(id: link) {
            image = nil
            guard !link.isEmpty else { return }
            let cache = PhotoImageCache.shared
            if let cached = cache.cachedImage(link: link) {
                image = cached
            } else if case .image(let loaded) = await cache.image(link: link) {
                image = loaded
            }
        }
    }
}
