import SwiftUI
import AVFoundation
import FramePeekCore

struct VideoPlayerView: View {
    var manager = PlayerViewModelManager.shared

    private var viewModel: FramePeekViewModel? {
        manager.activeViewModel
    }
    @AppStorage("playerAutoPlay") private var playerAutoPlay: Bool = false
    @AppStorage("playerShowControls") private var playerShowControls: Bool = true
    @AppStorage("playerShowStatistics") private var playerShowStatistics: Bool = true
    @AppStorage("playerMuted") private var playerMuted: Bool = false
    @AppStorage("playerSafeAreaGuides") private var safeAreaGuidesRaw: String = ""
    @AppStorage("playerHiddenSafeAreaGuides") private var hiddenSafeAreaGuidesRaw = Set([SafeAreaGuideType.titleSafe, .actionSafe]).storageString

    @State private var player: AVPlayer?
    @State private var playerURL: URL?
    @State private var timeObserver: Any?
    @State private var duration: Double = 0

    // Selected audio track (0-based index, updated when player selection changes)
    @State private var selectedAudioTrackIndex: Int = 0
    // Throttle audio track detection (avoid expensive AVFoundation calls every 0.1s)
    @State private var lastAudioTrackCheckTime: Double = 0

    private var activeSafeAreaGuides: Set<SafeAreaGuideType> {
        Set(storageString: safeAreaGuidesRaw)
    }

    private var videoAspectRatio: CGFloat {
        viewModel?.extendedInfo?.displayedAspectRatio ?? 16 / 9
    }

    var body: some View {
        ZStack {
            if let viewModel = viewModel, let videoURL = viewModel.currentVideoURL {
                // Video player view with Apple's default controls
                AVPlayerViewRepresentable(player: player, showsControls: playerShowControls)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear {
                        // Delay setup slightly to ensure view is laid out
                        Task { @MainActor in
                            setupPlayer(url: videoURL)
                        }
                    }
                    .onDisappear {
                        cleanupPlayer()
                    }
                    .onChange(of: manager.activeViewModel?.currentVideoURL) { oldValue, newValue in
                        if let newURL = newValue, newURL != oldValue {
                            Task { @MainActor in
                                setupPlayer(url: newURL)
                            }
                        } else if newValue == nil {
                            cleanupPlayer()
                        }
                    }
                    .onChange(of: manager.activeViewModel?.extendedInfo?.fileName) { _, _ in
                        // When ViewModel changes (tab switch), update player if URL exists
                        if let viewModel = manager.activeViewModel, let url = viewModel.currentVideoURL {
                            Task { @MainActor in
                                setupPlayer(url: url)
                            }
                        }
                    }
                    .onChange(of: playerMuted) { _, newValue in
                        // Update mute state when setting changes
                        player?.isMuted = newValue
                    }
                    .onChange(of: manager.seekTime) { _, newValue in
                        // Handle seek request (clamped and frame-exact, matching step buttons)
                        guard let seekTime = newValue, let player, playerURL == manager.activeViewModel?.currentVideoURL else { return }
                        let clamped = duration > 0 ? min(max(seekTime, 0), duration) : max(seekTime, 0)
                        let time = CMTime(seconds: clamped, preferredTimescale: 600)
                        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
                        manager.startTime = nil
                    }

                // Safe area guides overlay
                if !activeSafeAreaGuides.isEmpty {
                    SafeAreaGuidesOverlay(
                        activeGuides: activeSafeAreaGuides,
                        videoAspectRatio: videoAspectRatio
                    )
                }
            } else {
                // Empty state
                VStack(spacing: DesignSystem.Spacing.lg) {
                    Image(systemName: "play.rectangle")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text("No video loaded")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            }

            StatisticsOverlay(
                isVisible: playerShowStatistics && viewModel?.currentVideoURL != nil,
                viewModel: viewModel,
                duration: duration,
                selectedAudioTrackIndex: selectedAudioTrackIndex
            )
        }
        .focusable()
        .onKeyPress(.leftArrow) {
            step(by: -1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            step(by: 1)
            return .handled
        }
        .onKeyPress(characters: .init(charactersIn: "gG"), phases: .down) { _ in
            toggleSafeAreaGuides()
            return .handled
        }
        .frame(minWidth: 400, minHeight: 300)
        .background(.black)
        .navigationTitle(viewModel?.extendedInfo?.fileName ?? "Video Player")
        .toolbarBackground(.black.opacity(0.5), for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SafeAreaGuidesMenu(videoAspectRatio: videoAspectRatio)
            }
        }
    }

    // MARK: - Safe Area Guides

    private func toggleSafeAreaGuides() {
        guard !safeAreaGuidesRaw.isEmpty else {
            safeAreaGuidesRaw = hiddenSafeAreaGuidesRaw
            return
        }
        hiddenSafeAreaGuidesRaw = safeAreaGuidesRaw
        safeAreaGuidesRaw = ""
    }

    // MARK: - Frame Stepping

    private func step(by frames: Int) {
        player?.pause()
        player?.currentItem?.step(byCount: frames)
    }

    // MARK: - Player Setup

    private func setupPlayer(url: URL) {
        // onAppear and two onChange handlers can all fire for the same load;
        // don't tear down and rebuild the player for a URL it already plays
        guard url != playerURL || player == nil else { return }

        cleanupPlayer()

        let newPlayer = AVPlayer(playerItem: AVPlayerItem(asset: AVAssetLoader.asset(at: url)))
        self.player = newPlayer
        self.playerURL = url
        if let start = manager.startTime {
            newPlayer.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            manager.startTime = nil
        }

        // Reset audio track selection
        selectedAudioTrackIndex = 0

        // Load duration and detect initial audio track
        Task {
            if let duration = try? await newPlayer.currentItem?.asset.load(.duration) {
                await MainActor.run {
                    self.duration = CMTimeGetSeconds(duration)
                }
            }

            // Get initial selected audio track index
            await updateSelectedAudioTrack()
        }

        // Observe time updates and audio track changes
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { time in
            let seconds = CMTimeGetSeconds(time)
            if seconds.isFinite {
                // Observer runs on the main queue; no task hop per tick
                MainActor.assumeIsolated {
                    PlayerViewModelManager.shared.updatePlaybackTime(seconds)
                }
            }

            // Check for audio track changes every ~2s instead of every 0.1s tick
            if abs(seconds - lastAudioTrackCheckTime) >= 2.0 {
                lastAudioTrackCheckTime = seconds
                Task { @MainActor in
                    await updateSelectedAudioTrack()
                }
            }
        }

        // Set mute state
        newPlayer.isMuted = playerMuted

        // Auto-play if enabled
        if playerAutoPlay {
            newPlayer.play()
        }
    }

    /// Updates the selected audio track index based on the player's current media selection
    private func updateSelectedAudioTrack() async {
        // Some assets don't support media selection
        guard let playerItem = player?.currentItem,
              let group = try? await playerItem.asset.loadMediaSelectionGroup(for: .audible),
              let selectedOption = playerItem.currentMediaSelection.selectedMediaOption(in: group),
              let index = group.options.firstIndex(of: selectedOption),
              selectedAudioTrackIndex != index else { return }
        selectedAudioTrackIndex = index
    }

    private func cleanupPlayer() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        player?.pause()
        player = nil
        playerURL = nil
        manager.precisePlaybackTime = 0
        duration = 0
    }
}
