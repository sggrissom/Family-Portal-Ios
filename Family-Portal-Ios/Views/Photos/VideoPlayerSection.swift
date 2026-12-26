import AVFoundation
import AVKit
import Combine
import OSLog
import SwiftUI

/// One video's playback on its page: the web's `VideoPlayer`. Links come from `GetVideoPlayback` each time the page opens and are never stored; a link that lapses mid-viewing is renewed and playback carries on from the same place.
@MainActor
@Observable
final class VideoPlayerModel {
    enum Phase: Equatable {
        case loading
        /// Video needs the server; the poster is all there is offline.
        case offline
        case processing
        /// The server couldn't prepare it, in its own words when it gave any.
        case failed(reason: String)
        case ready
        /// The link answers but this device can't decode the file.
        case unsupported
        /// The connection dropped mid-viewing; Try again renews and resumes.
        case stopped
        /// `GetVideoPlayback` itself failed.
        case unavailable
    }

    private(set) var phase: Phase = .loading
    private(set) var playback: GetVideoPlaybackResponseDTO?
    private(set) var player: AVPlayer?
    /// Width over height once the file has said, for sizing the player; a portrait clip should not sit in a letterboxed 16:9 box.
    private(set) var aspectRatio: CGFloat?
    /// Asked once the video is ready; nil until then, or when the server couldn't say.
    private(set) var transcript: GetVideoTranscriptResponseDTO?
    /// Where playback is, in seconds: for resuming after a renewal, and for the transcript's current line.
    private(set) var position: Double = 0
    /// Off until asked for, as on the web.
    var showsCaptions = false
    /// The stretch playback is held to, or nil for the whole video.
    private(set) var clip: ClipBounds?
    /// At the clip's end, start it over instead of stopping.
    var loop = false
    var onClipEnd: (() -> Void)?
    private(set) var isPlaying = false

    /// The line to draw over the video, when captions are on and someone is speaking.
    var caption: String? {
        guard showsCaptions, let transcript, transcript.status == GetVideoTranscriptResponseDTO.Status.done else { return nil }
        return VideoTranscript.caption(transcript.segments, seconds: position)
    }

    let photoId: Int
    private let apiClient: APIClient

    private var renewals = 0
    private var wasPlaying = false
    private var resume: (seconds: Double, playing: Bool)?
    private var handlingFailure = false
    private var released = false
    private var statusTask: Task<Void, Never>?
    private var timeObserver: Any?
    private var failureObserver: NSObjectProtocol?
    private var endObserver: NSObjectProtocol?
    /// Clip seeks in flight: until they land, the clock still reports the old time.
    private var clipSeeks = 0

    /// How long to wait between asks while the server is still preparing the video.
    private static let processingPollInterval: Duration = .seconds(5)

    /// `startMs` opens the video there, paused: a search match or a face's frame, the web's `?t=`.
    init(photoId: Int, startMs: Int = 0, apiClient: APIClient = .shared) {
        self.photoId = photoId
        self.apiClient = apiClient
        if startMs > 0 {
            position = Double(startMs) / 1000
            resume = (position, false)
        }
    }

    /// Fetches the links, and keeps asking while the video is still processing. Called from the view's `.task`, so leaving the page stops the asking.
    func load(isConnected: Bool) async {
        released = false
        guard isConnected else {
            if player == nil { phase = .offline }
            return
        }
        guard player == nil else { return }
        phase = .loading
        while !Task.isCancelled {
            guard let fresh = await fetch() else {
                phase = .unavailable
                return
            }
            guard !Task.isCancelled else { return }
            await apply(fresh)
            guard phase == .processing else {
                if phase == .ready { await loadTranscript() }
                return
            }
            try? await Task.sleep(for: Self.processingPollInterval)
        }
    }

    /// After a dropped connection or a failed fetch: a fresh link, from where playback was.
    func retry() async {
        renewals = 0
        await renew()
    }

    func stop() {
        player?.pause()
    }

    /// A playlist may discard this model between clips, including while a video is loading.
    func releasePlayer() {
        released = true
        onClipEnd = nil
        stop()
        statusTask?.cancel()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        failureObserver = nil
        endObserver = nil
        player = nil
    }

    /// From a transcript line: there, and playing. Inside a clip, a line outside it plays from the clip's start.
    func seek(to seconds: Double) {
        guard let player else { return }
        if let clip {
            seek(ms: ClipTimes.playFrom(clip, videoMs: seconds * 1000))
        } else {
            position = seconds
            player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
    }

    /// Holds playback to `new`, from its start, playing if `play`. Nil lets the whole video play on from where it is.
    func setClip(_ new: ClipBounds?, play: Bool) {
        let changed = new != clip
        clip = new
        player?.currentItem?.forwardPlaybackEndTime = new.map { Self.time(ms: $0.endMs) } ?? .invalid
        guard changed || play, let new else { return }
        if let player, player.currentItem?.status == .readyToPlay {
            seek(ms: new.startMs)
            if play {
                player.play()
                isPlaying = true
            }
        } else {
            position = Double(new.startMs) / 1000
            resume = (position, play)
        }
    }

    /// The clip controls' play button: at the clip's end it starts over.
    func togglePlay() {
        guard let player else { return }
        if player.timeControlStatus != .paused {
            player.pause()
            isPlaying = false
            return
        }
        if let clip, ClipTimes.playFrom(clip, videoMs: position * 1000) == clip.startMs {
            seek(ms: clip.startMs)
        }
        player.play()
        isPlaying = true
    }

    /// The clip scrubber, in clip time.
    func scrub(toClipMs clipMs: Double) {
        guard let clip else { return }
        seek(ms: Int(ClipTimes.toVideoMs(clip, clipMs: clipMs).rounded()))
    }

    private func seek(ms: Int) {
        guard let player else { return }
        position = Double(ms) / 1000
        clipSeeks += 1
        player.seek(to: Self.time(ms: ms), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.clipSeeks = max(0, self.clipSeeks - 1)
            }
        }
    }

    private static func time(ms: Int) -> CMTime {
        CMTime(value: CMTimeValue(ms), timescale: 1000)
    }

    private func holdInsideClip() {
        guard let clip, let player else { return }
        switch ClipTimes.hold(clip, videoMs: position * 1000, loop: loop, playing: isPlaying) {
        case .stay:
            break
        case .seek(let ms):
            seek(ms: ms)
        case .stop:
            player.pause()
            isPlaying = false
        }
    }

    private func reachedEnd() {
        guard let clip, let player else { return }
        if loop {
            seek(ms: clip.startMs)
            player.play()
        } else {
            position = Double(clip.endMs) / 1000
            isPlaying = false
            onClipEnd?()
        }
    }

    /// Like the links, asked on each visit and never stored. A failure only means no transcript.
    private func loadTranscript() async {
        guard transcript == nil else { return }
        do {
            transcript = try await apiClient.callRPC(.getVideoTranscript, payload: GetVideoTranscriptRequestDTO(id: photoId))
        } catch {
            AppLog.ui.error("Couldn't load the transcript of video \(self.photoId): \(String(describing: error), privacy: .public)")
        }
    }

    private func fetch() async -> GetVideoPlaybackResponseDTO? {
        do {
            return try await apiClient.callRPC(.getVideoPlayback, payload: GetVideoPlaybackRequestDTO(id: photoId))
        } catch {
            AppLog.ui.error("Couldn't load video \(self.photoId): \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private func apply(_ fresh: GetVideoPlaybackResponseDTO) async {
        playback = fresh
        switch fresh.status {
        case 1:
            phase = .processing
        case 0 where !fresh.playbackUrl.isEmpty:
            await start(fresh.playbackUrl)
        case 0:
            // Ready, but the server's storage is off: there is nothing to stream.
            phase = .unavailable
        default:
            phase = .failed(reason: fresh.processingError)
        }
    }

    private func renew() async {
        resume = (position, wasPlaying)
        guard let fresh = await fetch() else {
            phase = player == nil ? .unavailable : .stopped
            return
        }
        await apply(fresh)
    }

    // MARK: - The player

    private func start(_ link: String) async {
        let baseURL = await apiClient.getBaseURL()
        guard !Task.isCancelled, !released else { return }
        guard let url = APIClient.mediaURL(link, baseURL: baseURL) else {
            phase = .unavailable
            return
        }
        // No cookies: the app keeps its own session cookies in the shared jar AVFoundation reads by default, and a minted link must go out without them.
        let asset = AVURLAsset(url: url, options: [AVURLAssetHTTPCookiesKey: [HTTPCookie]()])
        let item = AVPlayerItem(asset: asset)
        if let clip {
            item.forwardPlaybackEndTime = Self.time(ms: clip.endMs)
        }
        observe(item)

        if let player {
            player.replaceCurrentItem(with: item)
        } else {
            let player = AVPlayer(playerItem: item)
            timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { [weak self] time in
                let seconds = time.seconds
                MainActor.assumeIsolated {
                    guard let self, let player = self.player, player.currentItem?.status == .readyToPlay, self.clipSeeks == 0 else { return }
                    self.position = seconds
                    self.wasPlaying = player.timeControlStatus != .paused
                    self.isPlaying = self.wasPlaying
                    self.holdInsideClip()
                }
            }
            self.player = player
        }
        // Plays with the ring switch on silent, like any video app.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        phase = .ready
    }

    /// Watched from a task on the main actor rather than a KVO closure, which would be called on whatever thread AVFoundation chose.
    private func observe(_ item: AVPlayerItem) {
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            for await status in item.publisher(for: \.status).values {
                guard let self, !Task.isCancelled else { return }
                self.statusChanged(status, isNetworkError: VideoPlayback.isNetworkError(item.error), presentationSize: item.presentationSize)
            }
        }
        if let failureObserver {
            NotificationCenter.default.removeObserver(failureObserver)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reachedEnd()
            }
        }
        failureObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: item,
            queue: .main
        ) { [weak self] note in
            let isNetwork = VideoPlayback.isNetworkError(note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.failed(isNetworkError: isNetwork) }
            }
        }
    }

    private func statusChanged(_ status: AVPlayerItem.Status, isNetworkError: Bool, presentationSize: CGSize) {
        switch status {
        case .readyToPlay:
            if presentationSize.width > 0, presentationSize.height > 0 {
                aspectRatio = presentationSize.width / presentationSize.height
            }
            if let resume {
                self.resume = nil
                if let clip {
                    seek(ms: ClipTimes.playFrom(clip, videoMs: resume.seconds * 1000))
                } else if resume.seconds > 0 {
                    player?.seek(to: CMTime(seconds: resume.seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                }
                if resume.playing {
                    player?.play()
                    isPlaying = true
                }
            }
        case .failed:
            Task { await failed(isNetworkError: isNetworkError) }
        default:
            break
        }
    }

    /// Renews a lapsed or refused link and resumes; otherwise says what went wrong.
    private func failed(isNetworkError: Bool) async {
        guard !handlingFailure, player != nil, let playback else { return }
        handlingFailure = true
        defer { handlingFailure = false }

        let probe = await apiClient.probeMedia(playback.playbackUrl)
        guard player != nil else { return }
        let problem = VideoPlayback.classify(
            isNetworkError: isNetworkError,
            probeStatus: probe,
            now: Date(),
            expiresAt: playback.expiresAt
        )
        if problem == .expired, renewals < VideoPlayback.maxRenewals {
            renewals += 1
            await renew()
            return
        }
        player?.pause()
        phase = problem == .unsupported ? .unsupported : .stopped
    }
}

/// The player, or the poster with a line saying why there is no player: still processing, refused, offline, or not playable here. Shown on a video's page in place of the photo.
struct VideoPlayerSection: View {
    /// The mirror's record, nil for a video opened by server id before the mirror holds it.
    let photo: Photo?
    /// `GetPhoto`'s record when the mirror doesn't hold the video: its family and length, for clip editing.
    let fetched: ImageDTO?

    @Environment(NetworkMonitor.self) private var network
    @Environment(AuthService.self) private var authService
    @State private var model: VideoPlayerModel
    @State private var clips: VideoClipsModel

    /// `clipId` opens the video with that clip selected, from a `?clip=` link.
    init(photo: Photo?, remoteId: Int, startMs: Int = 0, clipId: Int? = nil, fetched: ImageDTO? = nil) {
        self.photo = photo
        self.fetched = fetched
        _model = State(initialValue: VideoPlayerModel(photoId: remoteId, startMs: startMs))
        _clips = State(initialValue: VideoClipsModel(videoId: remoteId, linkedId: clipId))
    }

    var body: some View {
        VStack(spacing: 12) {
            if clips.linkMissing {
                ContentUnavailableView(Copy.clips.notFound, systemImage: "film", description: Text(Copy.clips.notFoundBody))
            } else if clips.awaitingLink, clips.phase == .failed {
                VStack(spacing: 8) {
                    message(Copy.video.unavailableTitle, Copy.video.unavailableBody, systemImage: "exclamationmark.icloud")
                    Button {
                        Task { await loadVideo() }
                    } label: {
                        Label(Copy.video.tryAgain, systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!network.isConnected)
                }
            } else {
                playerAndClips
            }
        }
        .padding(.horizontal)
        .task(id: network.isConnected) {
            await loadVideo()
        }
        .task(id: network.isConnected) {
            guard network.isConnected, !clips.awaitingLink else { return }
            await clips.load()
        }
        .onChange(of: clips.playerBounds) { _, bounds in
            model.loop = bounds.loop
            model.setClip(bounds.clip, play: clips.playOnChange)
        }
        .onChange(of: clips.phase == .loaded ? clips.clips.count : nil, initial: true) { _, count in
            if let count { PhotoBrowseService.shared.setClipCount(count, videoId: model.photoId) }
        }
        .onChange(of: clips.error) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        .onChange(of: model.playback?.status) { _, status in
            // The mirror would catch up on its next pull; the badge and widgets needn't wait for it.
            if let status, let photo, status != photo.status { photo.status = status }
        }
        .onDisappear { model.stop() }
    }

    /// A clip link must resolve before the source player loads. Transient failures
    /// leave the link pending so retry cannot silently switch to the full video.
    private func loadVideo() async {
        if network.isConnected, clips.awaitingLink {
            await clips.load()
            guard !clips.linkMissing, !clips.awaitingLink else { return }
            model.setClip(clips.selected?.bounds, play: false)
        }
        guard !clips.linkMissing else { return }
        await model.load(isConnected: network.isConnected)
    }

    @ViewBuilder
    private var playerAndClips: some View {
        if let player = model.player, model.phase == .ready || model.phase == .stopped {
            VideoPlayerController(player: player, caption: model.caption, showsControls: model.clip == nil)
                .aspectRatio(model.aspectRatio ?? 16 / 9, contentMode: .fit)
                .frame(maxHeight: 560)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            if let clip = model.clip {
                ClipControls(model: model, clip: clip)
            }
        } else {
            poster
        }
        note
        if model.player != nil {
            VideoClipList(clips: clips, player: model, canEdit: canEditClips, durationMs: durationMs)
        }
        if let transcript = model.transcript, model.player != nil {
            if transcript.status == GetVideoTranscriptResponseDTO.Status.done, !transcript.segments.isEmpty {
                captionsToggle
            }
            VideoTranscriptView(transcript: transcript, position: model.position) { seconds in
                model.seek(to: seconds)
            }
        }
    }

    /// Clips are made and changed by anyone who can edit the video, once it plays.
    private var canEditClips: Bool {
        guard model.phase == .ready else { return false }
        if let photo { return authService.access.canContribute(to: photo) }
        if let fetched { return authService.access.canContribute(fetched.familyId) }
        return false
    }

    /// The server's length of the video, which clip bounds are checked against.
    private var durationMs: Int {
        photo?.durationMs ?? fetched?.durationMs ?? 0
    }

    private var poster: some View {
        RemotePhotoView(remoteId: model.photoId, size: .xlarge, contentMode: .fit)
            .scaledToFit()
            .frame(maxWidth: .infinity, minHeight: 200)
            .overlay {
                if model.phase == .loading {
                    ProgressView()
                } else if model.phase == .processing {
                    ProgressView()
                        .padding(12)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var note: some View {
        switch model.phase {
        case .loading, .ready:
            EmptyView()
        case .offline:
            message(Copy.video.offlineTitle, Copy.video.offlineBody, systemImage: "icloud.slash")
        case .processing:
            message(Copy.video.processingTitle, Copy.video.processingBody, systemImage: "clock")
        case .failed(let reason):
            message(Copy.video.failedTitle, reason.isEmpty ? Copy.video.failedFallback : reason, systemImage: "exclamationmark.triangle")
        case .unsupported:
            message(Copy.video.unsupportedTitle, Copy.video.unsupportedBody, systemImage: "film")
        case .stopped:
            VStack(spacing: 8) {
                message(Copy.video.stoppedTitle, Copy.video.stoppedBody, systemImage: "wifi.exclamationmark")
                retryButton
            }
        case .unavailable:
            VStack(spacing: 8) {
                message(Copy.video.unavailableTitle, Copy.video.unavailableBody, systemImage: "exclamationmark.icloud")
                retryButton
            }
        }
    }

    private var captionsToggle: some View {
        Button {
            model.showsCaptions.toggle()
        } label: {
            Label(Copy.video.captions, systemImage: model.showsCaptions ? "captions.bubble.fill" : "captions.bubble")
                .font(.subheadline)
        }
        .buttonStyle(.bordered)
        .tint(model.showsCaptions ? .accentColor : .secondary)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel(model.showsCaptions ? Copy.video.captionsOff : Copy.video.captionsOn)
    }

    private var retryButton: some View {
        Button {
            Task { await model.retry() }
        } label: {
            Label(Copy.video.tryAgain, systemImage: "arrow.clockwise")
        }
        .buttonStyle(.bordered)
        .disabled(!network.isConnected)
    }

    private func message(_ title: String, _ body: String, systemImage: String) -> some View {
        VStack(spacing: 4) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
            Text(body)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// The system player — controls, full screen, AirPlay — around an `AVPlayer` the model owns. Captions are drawn in its content overlay, between the video and the controls, so they follow it into full screen: AVPlayer reads WebVTT only from inside HLS, and playback here is a plain MP4.
private struct VideoPlayerController: UIViewControllerRepresentable {
    let player: AVPlayer
    let caption: String?
    /// Off while a clip plays: the system scrubber spans the whole video, so `ClipControls` stands in.
    let showsControls: Bool

    func makeCoordinator() -> CaptionOverlay { CaptionOverlay() }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = showsControls
        if let overlay = controller.contentOverlayView {
            context.coordinator.install(in: overlay)
        }
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
        if controller.showsPlaybackControls != showsControls {
            controller.showsPlaybackControls = showsControls
        }
        context.coordinator.show(caption)
    }
}

/// Play and pause, and a scrubber in clip time: the web's clip controls.
private struct ClipControls: View {
    let model: VideoPlayerModel
    let clip: ClipBounds

    var body: some View {
        let lengthMs = Double(ClipTimes.length(clip))
        let atMs = ClipTimes.toClipMs(clip, videoMs: model.position * 1000)
        let time = Copy.clips.time(
            VideoDuration.format(milliseconds: Int(atMs.rounded())),
            of: VideoDuration.format(milliseconds: Int(lengthMs))
        )
        HStack(spacing: 12) {
            Button {
                model.togglePlay()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(model.isPlaying ? Copy.clips.pause : Copy.clips.play)

            Slider(
                value: Binding(
                    get: { atMs / 1000 },
                    set: { model.scrub(toClipMs: $0 * 1000) }
                ),
                in: 0...max(lengthMs / 1000, 0.1)
            )
            .accessibilityLabel(Copy.clips.position)
            .accessibilityValue(time)

            Text(time)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }
}

/// White text on a dark band near the bottom of the picture, like system captions.
private final class CaptionOverlay {
    private let label = UILabel()
    private let band = UIView()

    func install(in overlay: UIView) {
        label.numberOfLines = 3
        label.textAlignment = .center
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .callout)
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false

        band.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        band.layer.cornerRadius = 6
        band.isUserInteractionEnabled = false
        band.isHidden = true
        band.translatesAutoresizingMaskIntoConstraints = false
        band.addSubview(label)
        overlay.addSubview(band)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: band.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: band.trailingAnchor, constant: -8),
            label.topAnchor.constraint(equalTo: band.topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: band.bottomAnchor, constant: -4),
            band.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            band.leadingAnchor.constraint(greaterThanOrEqualTo: overlay.leadingAnchor, constant: 16),
            band.trailingAnchor.constraint(lessThanOrEqualTo: overlay.trailingAnchor, constant: -16),
            band.bottomAnchor.constraint(equalTo: overlay.bottomAnchor, constant: -48),
        ])
    }

    func show(_ caption: String?) {
        label.text = caption
        band.isHidden = caption == nil
    }
}

/// What was said, under the player: tap a line to play from it, and the line playing is marked. Folded away until opened, as on the web; fixing lines stays on the web.
private struct VideoTranscriptView: View {
    let transcript: GetVideoTranscriptResponseDTO
    let position: Double
    let onSeek: (Double) -> Void

    var body: some View {
        if transcript.status == GetVideoTranscriptResponseDTO.Status.done, !transcript.segments.isEmpty {
            DisclosureGroup {
                lines
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Copy.video.transcript)
                        .font(.subheadline.weight(.semibold))
                    if transcript.automatic {
                        Text(Copy.video.transcriptAutomatic)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } else if transcript.pending {
            Text(Copy.video.transcriptPending)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var lines: some View {
        let active = VideoTranscript.currentSegment(transcript.segments, seconds: position)
        return LazyVStack(alignment: .leading, spacing: 2) {
            ForEach(Array(transcript.segments.enumerated()), id: \.offset) { index, segment in
                let time = VideoDuration.format(milliseconds: segment.startMs)
                let unsure = transcript.automatic && segment.confidence < VideoTranscript.lowConfidence
                Button {
                    onSeek(Double(segment.startMs) / 1000)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(time)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.tint)
                        Text(segment.text)
                            .font(.subheadline)
                            .italic(unsure)
                            .foregroundStyle(unsure ? Color.secondary : Color.primary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 8)
                    .background(index == active ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Copy.video.transcriptLine(time))
            }
        }
        .padding(.top, 8)
    }
}

struct HighlightClipPlayer: View {
    let clip: VideoClipDTO
    let onEnd: () -> Void

    @Environment(NetworkMonitor.self) private var network
    @State private var model: VideoPlayerModel

    init(clip: VideoClipDTO, onEnd: @escaping () -> Void) {
        self.clip = clip
        self.onEnd = onEnd
        _model = State(initialValue: VideoPlayerModel(photoId: clip.sourceImageId))
    }

    var body: some View {
        VStack(spacing: 12) {
            if let player = model.player, model.phase == .ready || model.phase == .stopped {
                VideoPlayerController(player: player, caption: nil, showsControls: false)
                    .aspectRatio(model.aspectRatio ?? 16 / 9, contentMode: .fit)
                    .frame(maxHeight: 450)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                ClipControls(model: model, clip: clip.bounds)
            }
            switch model.phase {
            case .ready:
                EmptyView()
            case .loading:
                ProgressView()
            case .processing:
                ProgressView(Copy.video.processingTitle)
            case .offline:
                Text(Copy.video.offlineBody).foregroundStyle(.secondary)
            case .failed(let reason):
                Text(reason.isEmpty ? Copy.video.failedFallback : reason)
            case .unsupported:
                Text(Copy.video.unsupportedTitle)
            case .stopped, .unavailable:
                Text(model.phase == .stopped ? Copy.video.stoppedTitle : Copy.video.unavailableTitle)
                Button(Copy.video.tryAgain) { Task { await model.retry() } }
                    .buttonStyle(.bordered)
                    .disabled(!network.isConnected)
            }
        }
        .task(id: network.isConnected) {
            model.onClipEnd = onEnd
            if model.player == nil { model.setClip(clip.bounds, play: true) }
            await model.load(isConnected: network.isConnected)
        }
        .onDisappear { model.releasePlayer() }
    }
}
