import OSLog
import SwiftUI
import UIKit

/// One video's clips: the list from `ListVideoClips`, which one is selected, and a `?clip=` link waiting for the list. Asked on each visit and never stored, like the playback links.
@MainActor
@Observable
final class VideoClipsModel {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .idle
    private(set) var clips: [VideoClipDTO] = []
    private(set) var playRequest = 0
    private(set) var selectedId: Int?
    /// The clip whose link was copied last, for the checkmark.
    private(set) var copiedId: Int?
    /// A `?clip=` link to a clip this video doesn't have, or one the server won't show: the page is not found.
    private(set) var linkMissing = false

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

    var selected: VideoClipDTO? {
        selectedId.flatMap { id in clips.first { $0.id == id && !$0.unplayable } }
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
            apply(response.clips)
        } catch {
            AppLog.ui.error("Couldn't load the clips of video \(self.videoId): \(String(describing: error), privacy: .public)")
            phase = .failed
            if !linkResolved, VideoUploadService.refusalSentence(error) == VideoClipRefusal.notFound {
                linkResolved = true
                linkMissing = true
            }
        }
    }

    /// Takes a fresh list, selecting the linked clip the first time.
    func apply(_ fresh: [VideoClipDTO]) {
        clips = fresh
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

    /// Selects a clip, or the full video with nil.
    func select(_ id: Int?) {
        selectedId = id
        if id != nil { playRequest += 1 }
    }

    func copyLink(_ clip: VideoClipDTO) {
        guard let url = DeepLink.clipURL(videoId: clip.sourceImageId, clipId: clip.id) else { return }
        UIPasteboard.general.url = url
        copiedId = clip.id
        AccessibilityNotification.Announcement(Copy.clips.linkCopied).post()
    }
}

/// The clips under a video's player: poster frame, title or time range, length and who added it. Tapping one plays it; the link button copies a link that opens it.
struct VideoClipList: View {
    let clips: VideoClipsModel
    let onSelect: (Int?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(Copy.clips.heading)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if clips.selected != nil {
                    Button(Copy.clips.watchFullVideo) { onSelect(nil) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            ForEach(clips.clips) { clip in
                row(clip)
            }
        }
    }

    private func row(_ clip: VideoClipDTO) -> some View {
        let isSelected = clip.id == clips.selectedId && !clip.unplayable
        let length = clip.unplayable ? Copy.clips.unplayable : VideoDuration.format(milliseconds: ClipTimes.length(clip.bounds))
        return HStack(spacing: 8) {
            Button {
                onSelect(clip.id)
            } label: {
                HStack(spacing: 12) {
                    ClipThumbnail(link: clip.thumbUrl)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(clip.label)
                            .font(.subheadline)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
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
        }
        .padding(8)
        .background(
            isSelected ? Color.accentColor.opacity(0.15) : Color(.secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 10)
        )
    }
}

/// A clip's poster frame, or a film mark until the server has made one.
private struct ClipThumbnail: View {
    let link: String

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
        .frame(width: 64, height: 40)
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
