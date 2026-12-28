import SwiftUI
import AVFoundation
import AVKit
import AppKit
import QuartzCore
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
    @AppStorage("statisticsOverlayOffsetX") private var savedOffsetX: Double = 0
    @AppStorage("statisticsOverlayOffsetY") private var savedOffsetY: Double = 0
    @AppStorage("playerSafeAreaGuides") private var safeAreaGuidesRaw: String = ""

    // Section visibility settings (all expanded by default)
    @AppStorage("overlayShowVideo") private var showVideoSection: Bool = true
    @AppStorage("overlayShowPlayback") private var showPlaybackSection: Bool = true
    @AppStorage("overlayShowAudio") private var showAudioSection: Bool = true
    @AppStorage("overlayShowAnalysis") private var showAnalysisSection: Bool = true

    @State private var player: AVPlayer?
    @State private var playerURL: URL?
    @State private var timeObserver: Any?
    @State private var duration: Double = 0
    @State private var dragOffset: CGSize = .zero
    @State private var overlaySize: CGSize = .zero
    @State private var shouldInitializePosition: Bool = false
    @State private var hasInitializedPosition: Bool = false
    @State private var showSafeAreaGuidesMenu: Bool = false

    // Section expansion state
    @State private var videoSectionExpanded: Bool = true
    @State private var playbackSectionExpanded: Bool = true
    @State private var audioSectionExpanded: Bool = true
    @State private var analysisSectionExpanded: Bool = true

    // Overlay interaction state
    @State private var isOverlayHovered: Bool = false
    @State private var isOverlayDragging: Bool = false

    // Selected audio track (0-based index, updated when player selection changes)
    @State private var selectedAudioTrackIndex: Int = 0
    // Throttle audio track detection (avoid expensive AVFoundation calls every 0.1s)
    @State private var lastAudioTrackCheckTime: Double = 0
    
    // Safe area guides
    private var activeSafeAreaGuides: Set<SafeAreaGuideType> {
        get { Set(storageString: safeAreaGuidesRaw) }
        nonmutating set { safeAreaGuidesRaw = newValue.storageString }
    }
    
    // Frame duration for frame stepping
    private var frameDuration: Double {
        guard let frameRateString = viewModel?.extendedInfo?.frameRate else {
            return 1.0 / 30.0 // Default to 30fps
        }
        // Parse frame rate from string like "23.976 fps" or "29.97 FPS"
        let numericString = frameRateString
            .replacingOccurrences(of: "fps", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)
        guard let fps = Double(numericString), fps > 0 else {
            return 1.0 / 30.0 // Default to 30fps
        }
        return 1.0 / fps
    }
    
    // Video aspect ratio for safe area guides
    private var videoAspectRatio: CGFloat {
        guard let resolution = viewModel?.extendedInfo?.resolution else {
            return 16.0 / 9.0 // Default to 16:9
        }
        let components = resolution.split(separator: "×")
        if components.count == 2,
           let width = Double(components[0]),
           let height = Double(components[1]),
           height > 0 {
            return CGFloat(width / height)
        }
        return 16.0 / 9.0
    }
    
    // Formatted aspect ratio string for display
    private var formattedAspectRatio: String {
        let ratio = videoAspectRatio
        
        // Check for common aspect ratios with tolerance
        let tolerance: CGFloat = 0.02
        
        if abs(ratio - 2.39) < tolerance {
            return "2.39:1 (Cinemascope)"
        } else if abs(ratio - 2.35) < tolerance {
            return "2.35:1 (Anamorphic)"
        } else if abs(ratio - 2.00) < tolerance {
            return "2:1 (Univisium)"
        } else if abs(ratio - 1.85) < tolerance {
            return "1.85:1 (Flat)"
        } else if abs(ratio - (16.0/9.0)) < tolerance {
            return "16:9 (1.78:1)"
        } else if abs(ratio - (4.0/3.0)) < tolerance {
            return "4:3 (1.33:1)"
        } else if abs(ratio - 1.0) < tolerance {
            return "1:1 (Square)"
        } else if abs(ratio - (9.0/16.0)) < tolerance {
            return "9:16 (Vertical)"
        } else if abs(ratio - (4.0/5.0)) < tolerance {
            return "4:5 (Portrait)"
        } else {
            // Display as decimal ratio
            return String(format: "%.2f:1", ratio)
        }
    }

    var body: some View {
        ZStack {
            if let viewModel = viewModel, let videoURL = viewModel.currentVideoURL {
                // Video player view with Apple's default controls
                AVPlayerViewRepresentable(player: player, showsControls: playerShowControls)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear {
                        // Reset overlay position when opening video player
                        resetOverlayPosition()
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
                            // Reset overlay position when loading new video
                            resetOverlayPosition()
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
                        if let seekTime = newValue, let player = player {
                            let clamped = duration > 0 ? min(max(seekTime, 0), duration) : max(seekTime, 0)
                            let time = CMTime(seconds: clamped, preferredTimescale: 600)
                            player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
                        }
                    }

                // Safe area guides overlay
                if !activeSafeAreaGuides.isEmpty {
                    SafeAreaGuidesOverlay(
                        activeGuides: activeSafeAreaGuides,
                        videoAspectRatio: videoAspectRatio
                    )
                }
                
                // Statistics overlay
                if playerShowStatistics {
                    GeometryReader { geometry in
                        statisticsOverlay
                            .fixedSize()
                            .background(
                                GeometryReader { overlayGeometry in
                                    Color.clear
                                        .onAppear {
                                            overlaySize = overlayGeometry.size
                                            initializePositionIfNeeded(geometry: geometry, overlaySize: overlayGeometry.size)
                                        }
                                        .onChange(of: overlayGeometry.size) { _, newValue in
                                            overlaySize = newValue
                                            initializePositionIfNeeded(geometry: geometry, overlaySize: newValue)
                                        }
                                }
                            )
                            .contentShape(Rectangle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                            .padding(.leading, DesignSystem.Padding.lg)
                            .padding(.bottom, DesignSystem.Padding.xl3)
                            .offset(
                                x: savedOffsetX + dragOffset.width,
                                y: savedOffsetY + dragOffset.height
                            )
                            .onHover { hovering in
                                isOverlayHovered = hovering
                            }
                            .highPriorityGesture(
                                DragGesture()
                                    .onChanged { value in
                                        if !isOverlayDragging {
                                            isOverlayDragging = true
                                        }
                                        dragOffset = value.translation
                                    }
                                    .onEnded { value in
                                        isOverlayDragging = false
                                        
                                        // Calculate new offset (relative to bottom-left anchor with padding)
                                        let newOffsetX = savedOffsetX + value.translation.width
                                        let newOffsetY = savedOffsetY + value.translation.height

                                        // Calculate bounds (accounting for padding)
                                        let horizontalPadding = DesignSystem.Padding.lg
                                        let bottomPadding = DesignSystem.Padding.xl2
                                        let padding = DesignSystem.Padding.lg

                                        // Minimum position: can't go further left/up than the default position
                                        let minOffsetX = -horizontalPadding
                                        let minOffsetY = -(geometry.size.height - overlaySize.height - bottomPadding - padding)

                                        // Maximum position: can't go further right/down than the opposite corner
                                        let maxOffsetX = geometry.size.width - overlaySize.width - horizontalPadding
                                        let maxOffsetY = -bottomPadding

                                        // Check if position is outside visible bounds
                                        let isOutsideBounds = newOffsetX < minOffsetX || newOffsetX > maxOffsetX ||
                                                             newOffsetY < minOffsetY || newOffsetY > maxOffsetY

                                        if isOutsideBounds {
                                            // Reset to default position if dragged out of view
                                            savedOffsetX = 0
                                            savedOffsetY = 0
                                        } else {
                                            // Keep the constrained position
                                            savedOffsetX = max(minOffsetX, min(maxOffsetX, newOffsetX))
                                            savedOffsetY = max(minOffsetY, min(maxOffsetY, newOffsetY))
                                        }

                                        dragOffset = .zero
                                    }
                            )
                    }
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
        }
        .focusable()
        .onKeyPress(.leftArrow) {
            stepBackward()
            return .handled
        }
        .onKeyPress(.rightArrow) {
            stepForward()
            return .handled
        }
        .onKeyPress(characters: .init(charactersIn: "gG")) { _ in
            toggleSafeAreaGuidesMenu()
            return .handled
        }
        .frame(minWidth: 400, minHeight: 300)
        .background(.black)
        .navigationTitle(viewModel?.extendedInfo?.fileName ?? "Video Player")
        .toolbarBackground(.black.opacity(0.5), for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                safeAreaGuidesMenuButton
            }
        }
    }
    
    // MARK: - Frame Stepping
    
    private func stepForward() {
        guard let player = player else { return }
        player.pause()
        let newTime = min(manager.precisePlaybackTime + frameDuration, duration)
        let cmTime = CMTime(seconds: newTime, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
    }
    
    private func stepBackward() {
        guard let player = player else { return }
        player.pause()
        let newTime = max(manager.precisePlaybackTime - frameDuration, 0)
        let cmTime = CMTime(seconds: newTime, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
    }
    
    private func toggleSafeAreaGuidesMenu() {
        showSafeAreaGuidesMenu.toggle()
    }
    
    private func toggleGuide(_ guide: SafeAreaGuideType) {
        var guides = activeSafeAreaGuides
        if guides.contains(guide) {
            guides.remove(guide)
        } else {
            guides.insert(guide)
        }
        safeAreaGuidesRaw = guides.storageString
    }
    
    private func clearAllGuides() {
        safeAreaGuidesRaw = ""
    }
    
    // MARK: - Safe Area Guides Menu
    
    private var safeAreaGuidesMenuButton: some View {
        Menu {
            // Current video aspect ratio indicator
            Section {
                Label("Current: \(formattedAspectRatio)", systemImage: "aspectratio")
                    .foregroundStyle(.secondary)
            }
            
            ForEach(SafeAreaGuideType.groupedByCategory, id: \.category) { group in
                Section(group.category.displayName) {
                    ForEach(group.guides) { guide in
                        Toggle(guide.displayName, isOn: Binding(
                            get: { activeSafeAreaGuides.contains(guide) },
                            set: { _ in toggleGuide(guide) }
                        ))
                    }
                }
            }
            
            Divider()
            
            Button("Clear All", role: .destructive) {
                clearAllGuides()
            }
            .disabled(activeSafeAreaGuides.isEmpty)
        } label: {
            Label("Safe Area Guides", systemImage: activeSafeAreaGuides.isEmpty ? "viewfinder" : "viewfinder.rectangular")
        }
        .help(String(localized: "Show safe area guides (G)"))
    }

    // MARK: - Statistics Overlay

    private var statisticsOverlay: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            // Drag handle indicator
            dragHandleIndicator
            
            // Video Section
            if showVideoSection {
                videoSection
            }

            // Playback Section
            if showPlaybackSection {
                playbackSection
            }

            // Audio Section
            if showAudioSection {
                audioSection
            }

            // Analysis Section
            if showAnalysisSection {
                analysisSection
            }
        }
        .padding(DesignSystem.Padding.md)
        .liquidGlassBackground(in: .rect(cornerRadius: DesignSystem.CornerRadius.medium))
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous))
        .contextMenu {
            sectionToggleMenu
        }
    }
    
    private var dragHandleIndicator: some View {
        HStack {
            Spacer()
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.primary.opacity(isOverlayHovered || isOverlayDragging ? 0.4 : 0.15))
                .frame(width: 36, height: 4)
                .animation(.easeInOut(duration: 0.15), value: isOverlayHovered)
                .animation(.easeInOut(duration: 0.15), value: isOverlayDragging)
            Spacer()
        }
    }

    // MARK: - Video Section

    @ViewBuilder
    private var videoSection: some View {
        OverlaySectionView(
            title: String(localized: "Video"),
            systemImage: "film",
            isExpanded: $videoSectionExpanded
        ) {
            if let info = viewModel?.extendedInfo {
                VideoMetadataSectionView(
                    resolution: info.resolution,
                    codec: info.codec,
                    codecProfile: info.codecProfile,
                    frameRate: info.frameRate,
                    frameRateMode: info.frameRateMode,
                    bitDepth: info.bitDepth,
                    chromaSubsampling: info.chromaSubsampling,
                    hdrFormat: info.hdrFormat,
                    isWideGamut: info.isWideGamut,
                    colorPrimaries: info.colorPrimaries
                )
                .equatable()
            }
        }
    }

    // MARK: - Playback Section

    @ViewBuilder
    private var playbackSection: some View {
        OverlaySectionView(
            title: String(localized: "Playback"),
            systemImage: "play.circle",
            isExpanded: $playbackSectionExpanded
        ) { PlaybackTimeReader { currentTime in
            // Current time / Duration / Remaining
            HStack(spacing: DesignSystem.Spacing.sm) {
                Text(formatTime(currentTime))
                    .font(.caption)
                    .monospacedDigit()
                if duration > 0 {
                    Text("/")
                        .foregroundStyle(.tertiary)
                    Text(formatTime(duration))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text("(-\(formatTime(duration - currentTime)))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }

            // Frame number + SMPTE timecode
            if let info = viewModel?.extendedInfo, let fps = info.nominalFrameRate, fps > 0 {
                HStack(spacing: DesignSystem.Spacing.sm) {
                    // Frame number
                    let frameNumber = Int(currentTime * fps)
                    let totalFrames = Int(duration * fps)
                    Text(String(localized: "Frame"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("\(frameNumber.formatted())")
                        .font(.caption)
                        .monospacedDigit()
                    if totalFrames > 0 {
                        Text("/")
                            .foregroundStyle(.tertiary)
                        Text("\(totalFrames.formatted())")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                // SMPTE Timecode
                HStack(spacing: DesignSystem.Spacing.sm) {
                    Text("TC:")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(formatSMPTETimecode(currentTime, fps: fps))
                        .font(.system(size: 10, design: .monospaced))
                }
            }

            // Bitrate sparkline + current value
            if let viewModel = viewModel, !viewModel.samples.isEmpty {
                HStack(spacing: DesignSystem.Spacing.sm) {
                    BitrateSparklineView(
                        samples: viewModel.samples,
                        currentTime: currentTime,
                        windowSeconds: 15,
                        width: 70,
                        height: 18
                    )

                    if let bitrate = getBitrateAtTime(currentTime, samples: viewModel.samples) {
                        Text(formatBitrateMbps(bitrate))
                            .font(.caption)
                            .monospacedDigit()
                    }
                }
            }
        } }
    }

    // MARK: - Audio Section

    @ViewBuilder
    private var audioSection: some View {
        OverlaySectionView(
            title: String(localized: "Audio"),
            systemImage: "speaker.wave.2",
            isExpanded: $audioSectionExpanded
        ) { PlaybackTimeReader { currentTime in
            if let info = viewModel?.extendedInfo, !info.audioTracks.isEmpty {
                // Get the currently selected audio track (fallback to first if index out of bounds)
                let trackIndex = min(selectedAudioTrackIndex, info.audioTracks.count - 1)
                let audioTrack = info.audioTracks[trackIndex]

                AudioTrackMetadataView(
                    trackIndex: trackIndex,
                    trackCount: info.audioTracks.count,
                    codecDisplayName: audioTrack.codecDisplayName,
                    channelLayout: audioTrack.channelLayout,
                    sampleRateHz: audioTrack.sampleRateHz,
                    bitrateKbps: audioTrack.bitrateKbps,
                    languageCode: audioTrack.languageCode
                )
                .equatable()

                // Audio level meter (if waveform data available for this track)
                // Note: waveformData is keyed by audioTrack.index, not array position
                if let viewModel = viewModel,
                   let waveformSamples = viewModel.waveformData[audioTrack.index],
                   let amplitude = getAmplitudeAtTime(currentTime, samples: waveformSamples) {
                    AudioLevelMeterView(
                        amplitude: amplitude,
                        width: 70,
                        height: 6,
                        showDecibels: true
                    )
                }
            } else {
                Text(String(localized: "No audio"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } }
    }

    // MARK: - Analysis Section

    @ViewBuilder
    private var analysisSection: some View {
        OverlaySectionView(
            title: String(localized: "Analysis"),
            systemImage: "waveform.badge.magnifyingglass",
            isExpanded: $analysisSectionExpanded
        ) { PlaybackTimeReader { currentTime in
            // GOP info + frame type timeline
            if let viewModel = viewModel, let gopAnalysis = viewModel.gopAnalysis, !gopAnalysis.segments.isEmpty {
                // GOP position row
                HStack(spacing: DesignSystem.Spacing.sm) {
                    Text("GOP")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let (gopIndex, totalGOPs) = getGOPAtTime(currentTime, analysis: gopAnalysis) {
                        Text("\(gopIndex + 1)/\(totalGOPs)")
                            .font(.caption)
                            .monospacedDigit()
                    } else {
                        Text("-/-")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                    }

                    // Current frame type badge (with fixed width to prevent jumping)
                    if let frameType = getFrameTypeAtTime(currentTime, analysis: gopAnalysis) {
                        FrameTypeBadge(frameType: frameType)
                    } else {
                        // Reserve space for badge
                        Text("?")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, DesignSystem.Spacing.sm)
                            .padding(.vertical, DesignSystem.Spacing.xs)
                            .background(Color.gray.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small))
                    }
                }

                // Frame type timeline (rolling visualization)
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                    HStack(spacing: DesignSystem.Spacing.sm) {
                        FrameTypeTimelineView(
                            segments: gopAnalysis.segments,
                            currentTime: currentTime,
                            windowSeconds: 10,
                            width: 80,
                            height: 16,
                            representativeGOP: gopAnalysis.representativeGOP,
                            structureType: gopAnalysis.structureType,
                            videoDuration: duration > 0 ? duration : nil
                        )
                        FrameTypeLegend()
                    }

                    // Show indicator when using extrapolated/predicted pattern
                    if gopAnalysis.structureType.isFixed {
                        Text(String(localized: "~ Constant GOP pattern"))
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            // A/V Sync status
            if let viewModel = viewModel, let syncResult = viewModel.syncAnalysisResult {
                HStack(spacing: DesignSystem.Spacing.sm) {
                    Text(String(localized: "Sync:"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    SyncStatusIndicator(
                        status: syncResult.overallSyncStatus,
                        offsetMs: syncResult.primaryTrackSyncOffsetMs,
                        showLabel: true
                    )

                    // VFR warning
                    if syncResult.isVariableFrameRate {
                        OverlayBadgeRow(text: "VFR", color: .orange)
                    }
                }
            }

            // Luminance and color temperature display
            if let viewModel = viewModel,
               let analysis = viewModel.frameAnalysisAtTime(currentTime) {
                HStack(spacing: DesignSystem.Spacing.md) {
                    // Luminance percentage
                    HStack(spacing: DesignSystem.Spacing.xs) {
                        Image(systemName: "sun.max")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.0f%%", analysis.luminance.average * 100))
                            .font(.caption)
                            .monospacedDigit()
                    }
                    
                    // CCT if available
                    if let cct = analysis.colorTemperature?.cct {
                        HStack(spacing: DesignSystem.Spacing.xs) {
                            Image(systemName: "thermometer.medium")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                            Text(String(format: "%.0fK", cct))
                                .font(.caption)
                                .monospacedDigit()
                        }
                    }
                }
            } else if let viewModel = viewModel, let colorSample = getColorSampleAtTime(currentTime, samples: viewModel.colorSamples) {
                // Fallback to legacy brightness/temperature if no color analysis
                HStack(spacing: DesignSystem.Spacing.md) {
                    HStack(spacing: DesignSystem.Spacing.xs) {
                        Image(systemName: "sun.max")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.0f%%", colorSample.brightness * 100))
                            .font(.caption)
                            .monospacedDigit()
                    }

                    if let temperature = colorSample.colorTemperature {
                        HStack(spacing: DesignSystem.Spacing.xs) {
                            Image(systemName: "thermometer.medium")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                            Text(String(format: "%.0fK", temperature))
                                .font(.caption)
                                .monospacedDigit()
                        }
                    }
                }
            }

            // Keyframe distance
            if let viewModel = viewModel, !viewModel.keyframeThumbs.isEmpty {
                if let (prevDistance, nextDistance) = getKeyframeDistances(currentTime, keyframes: viewModel.keyframeThumbs) {
                    HStack(spacing: DesignSystem.Spacing.sm) {
                        if let prev = prevDistance {
                            Text("◀ \(String(format: "%.1fs", prev))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "key")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                        if let next = nextDistance {
                            Text("\(String(format: "%.1fs", next)) ▶")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } }
    }

    // MARK: - Section Toggle Menu

    private var sectionToggleMenu: some View {
        Group {
            Toggle(String(localized: "Video"), isOn: $showVideoSection)
            Toggle(String(localized: "Playback"), isOn: $showPlaybackSection)
            Toggle(String(localized: "Audio"), isOn: $showAudioSection)
            Toggle(String(localized: "Analysis"), isOn: $showAnalysisSection)
            Divider()
            Button(String(localized: "Show All")) {
                showVideoSection = true
                showPlaybackSection = true
                showAudioSection = true
                showAnalysisSection = true
            }
            Button(String(localized: "Collapse All")) {
                videoSectionExpanded = false
                playbackSectionExpanded = false
                audioSectionExpanded = false
                analysisSectionExpanded = false
            }
            Button(String(localized: "Expand All")) {
                videoSectionExpanded = true
                playbackSectionExpanded = true
                audioSectionExpanded = true
                analysisSectionExpanded = true
            }
        }
    }

    // MARK: - Overlay Position

    private func resetOverlayPosition() {
        savedOffsetX = 0
        savedOffsetY = 0
        dragOffset = .zero
        shouldInitializePosition = true
        hasInitializedPosition = false
    }

    private func initializePositionIfNeeded(geometry: GeometryProxy, overlaySize: CGSize) {
        // Only initialize if we explicitly need to reset, or if we've never initialized before
        guard shouldInitializePosition || !hasInitializedPosition,
              overlaySize.width > 0 && overlaySize.height > 0,
              geometry.size.width > 0 && geometry.size.height > 0 else {
            return
        }

        // With frame alignment at bottom-leading, offsets are relative to that position
        // Default position is already at bottom-left via frame alignment, so offsets start at 0
        // Only set non-zero offsets if we have saved values from AppStorage
        if shouldInitializePosition {
            // Reset to default (bottom-left with padding)
            savedOffsetX = 0
            savedOffsetY = 0
        }

        shouldInitializePosition = false
        hasInitializedPosition = true
    }

    // MARK: - Player Setup

    private func setupPlayer(url: URL) {
        // onAppear and two onChange handlers can all fire for the same load;
        // don't tear down and rebuild the player for a URL it already plays
        guard url != playerURL || player == nil else { return }

        cleanupPlayer()

        let newPlayer = AVPlayer(url: url)
        self.player = newPlayer
        self.playerURL = url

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
            if seconds - lastAudioTrackCheckTime >= 2.0 {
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
        guard let playerItem = player?.currentItem else { return }

        do {
            let asset = playerItem.asset

            // Get the audible characteristic group
            if let group = try await asset.loadMediaSelectionGroup(for: .audible) {
                let currentSelection = playerItem.currentMediaSelection
                if let selectedOption = currentSelection.selectedMediaOption(in: group) {
                    // Find the index of the selected option
                    if let index = group.options.firstIndex(of: selectedOption) {
                        if selectedAudioTrackIndex != index {
                            selectedAudioTrackIndex = index
                        }
                    }
                }
            }
        } catch {
            // Silently ignore - some assets don't support media selection
        }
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

    // MARK: - Helper Functions

    private func formatTime(_ seconds: Double) -> String {
        let totalSeconds = Int(seconds)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        } else {
            return String(format: "%d:%02d", minutes, secs)
        }
    }

    private func formatBitrate(_ bitrate: Double) -> String {
        let kbps = bitrate / 1000.0
        return String(format: "%.0f kb/s", kbps)
    }

    private func formatBitrateMbps(_ bitrate: Double) -> String {
        let mbps = bitrate / 1_000_000.0
        return String(format: "%.1f Mb/s", mbps)
    }

    private func formatSMPTETimecode(_ seconds: Double, fps: Double) -> String {
        let totalFrames = Int(seconds * fps)
        let roundedFPS = Int(fps.rounded())
        guard roundedFPS > 0 else { return "00:00:00:00" }

        let frames = totalFrames % roundedFPS
        let totalSeconds = totalFrames / roundedFPS
        let secs = totalSeconds % 60
        let mins = (totalSeconds / 60) % 60
        let hours = totalSeconds / 3600

        return String(format: "%02d:%02d:%02d:%02d", hours, mins, secs, frames)
    }

    /// Gets the amplitude at the current time from waveform samples
    private func getAmplitudeAtTime(_ time: Double, samples: [WaveformSample]) -> Double? {
        guard let idx = binarySearchClosest(in: samples, targetTime: time, timeKeyPath: \.time) else {
            return nil
        }
        return samples[idx].amplitude
    }

    /// Gets the current GOP index and total GOPs
    private func getGOPAtTime(_ time: Double, analysis: GOPAnalysisResult) -> (index: Int, total: Int)? {
        guard !analysis.segments.isEmpty else { return nil }

        let idx = lowerBound(in: analysis.segments, targetTime: time, timeKeyPath: \.startTime)
        let checkIndex = idx > 0 ? idx - 1 : 0

        for i in checkIndex...min(idx, analysis.segments.count - 1) {
            let segment = analysis.segments[i]
            if time >= segment.startTime && time < segment.endTime {
                return (i, analysis.segments.count)
            }
        }

        if time >= (analysis.segments.last?.endTime ?? 0) {
            return (analysis.segments.count - 1, analysis.segments.count)
        }

        return nil
    }

    /// Gets the frame type at the current time
    private func getFrameTypeAtTime(_ time: Double, analysis: GOPAnalysisResult) -> FrameType? {
        guard !analysis.segments.isEmpty else { return nil }

        // Binary search for the GOP containing this time
        let idx = lowerBound(in: analysis.segments, targetTime: time, timeKeyPath: \.startTime)
        let checkIndex = idx > 0 ? idx - 1 : 0

        var segment: GOPSegment?
        for i in checkIndex...min(idx, analysis.segments.count - 1) {
            let s = analysis.segments[i]
            if time >= s.startTime && time < s.endTime {
                segment = s
                break
            }
        }

        if let segment = segment {
            if let frames = segment.frames, !frames.isEmpty {
                if let frameIdx = binarySearchClosest(in: frames, targetTime: time, timeKeyPath: \.time) {
                    let frame = frames[frameIdx]
                    let nextFrameTime = frameIdx + 1 < frames.count ? frames[frameIdx + 1].time : segment.endTime
                    if time >= frame.time && time < nextFrameTime {
                        return frame.type
                    }
                    if frameIdx + 1 < frames.count {
                        let nextFrame = frames[frameIdx + 1]
                        let afterTime = frameIdx + 2 < frames.count ? frames[frameIdx + 2].time : segment.endTime
                        if time >= nextFrame.time && time < afterTime {
                            return nextFrame.type
                        }
                    }
                }
            }

            if let repGOP = analysis.representativeGOP,
               let repFrames = repGOP.frames,
               !repFrames.isEmpty,
               analysis.structureType.isFixed {
                let gopDuration = segment.endTime - segment.startTime
                let positionInGOP = time - segment.startTime
                let normalizedPosition = gopDuration > 0 ? positionInGOP / gopDuration : 0
                let frameIndex = Int(normalizedPosition * Double(repFrames.count))
                let clampedIndex = min(max(0, frameIndex), repFrames.count - 1)
                return repFrames[clampedIndex].type
            }

            if time < segment.startTime + 0.04 {
                return .i
            }
            return nil
        }

        // Time beyond analyzed segments — extrapolate
        if analysis.structureType.isFixed,
           let repGOP = analysis.representativeGOP,
           let repFrames = repGOP.frames,
           !repFrames.isEmpty,
           let lastSegment = analysis.segments.last {
            let gopDuration = repGOP.endTime - repGOP.startTime
            guard gopDuration > 0 else { return nil }
            let timeFromLastGOP = time - lastSegment.endTime
            let positionInGOP = timeFromLastGOP.truncatingRemainder(dividingBy: gopDuration)
            let normalizedPosition = positionInGOP / gopDuration
            let frameIndex = Int(normalizedPosition * Double(repFrames.count))
            let clampedIndex = min(max(0, frameIndex), repFrames.count - 1)
            return repFrames[clampedIndex].type
        }

        return nil
    }

    /// Gets distances to previous and next keyframes
    private func getKeyframeDistances(_ time: Double, keyframes: [KeyframeThumbnail]) -> (prev: Double?, next: Double?)? {
        guard !keyframes.isEmpty else { return nil }

        let idx = lowerBound(in: keyframes, targetTime: time, timeKeyPath: \.time)

        let prevDistance: Double? = idx > 0 ? time - keyframes[idx - 1].time : nil
        let nextDistance: Double? = idx < keyframes.count ? keyframes[idx].time - time : nil

        // Edge case: if idx points to exact match or element before time
        if idx < keyframes.count && keyframes[idx].time <= time {
            let adjustedPrev = time - keyframes[idx].time
            let adjustedNext: Double? = idx + 1 < keyframes.count ? keyframes[idx + 1].time - time : nil
            return (adjustedPrev, adjustedNext)
        }

        return (prevDistance, nextDistance)
    }

    /// Finds the bitrate at a given time by finding the nearest sample or interpolating
    private func getBitrateAtTime(_ time: Double, samples: [BitrateSample]) -> Double? {
        guard !samples.isEmpty else { return nil }

        if let idx = binarySearchClosest(in: samples, targetTime: time, timeKeyPath: \.time) {
            let sample = samples[idx]
            let windowStart = sample.time - sample.duration
            let windowEnd = sample.time
            if time >= windowStart && time <= windowEnd {
                return sample.bitrate
            }
        }

        guard let (s1, s2, t) = binarySearchInterpolationPair(
            in: samples,
            targetTime: time,
            timeKeyPath: \.time
        ) else {
            if let idx = binarySearchClosest(in: samples, targetTime: time, timeKeyPath: \.time) {
                return samples[idx].bitrate
            }
            return nil
        }

        return s1.bitrate + (s2.bitrate - s1.bitrate) * t
    }

    /// Finds the color sample at a given time by finding the nearest sample or interpolating
    private func getColorSampleAtTime(_ time: Double, samples: [ColorSample]) -> ColorSample? {
        guard !samples.isEmpty else { return nil }

        guard let idx = binarySearchClosest(in: samples, targetTime: time, timeKeyPath: \.time) else {
            return nil
        }

        let closest = samples[idx]
        if abs(closest.time - time) < 0.5 {
            return closest
        }

        guard let (sample1, sample2, t) = binarySearchInterpolationPair(
            in: samples,
            targetTime: time,
            timeKeyPath: \.time
        ) else {
            return closest
        }

        let interpolatedBrightness = sample1.brightness + (sample2.brightness - sample1.brightness) * t

        let interpolatedTemperature: Double?
        if let temp1 = sample1.colorTemperature, let temp2 = sample2.colorTemperature {
            interpolatedTemperature = temp1 + (temp2 - temp1) * t
        } else {
            interpolatedTemperature = sample1.colorTemperature ?? sample2.colorTemperature
        }

        return ColorSample(
            time: time,
            brightness: interpolatedBrightness,
            colorTemperature: interpolatedTemperature,
            histogram: nil
        )
    }
}

// MARK: - Video Metadata Section (Static)

private struct VideoMetadataSectionView: View, Equatable {
    let resolution: String
    let codec: String
    let codecProfile: String?
    let frameRate: String
    let frameRateMode: String?
    let bitDepth: String?
    let chromaSubsampling: String?
    let hdrFormat: String?
    let isWideGamut: Bool
    let colorPrimaries: String?

    @ViewBuilder
    var body: some View {
        // Resolution + Codec line
        HStack(spacing: DesignSystem.Spacing.sm) {
            Text(resolution)
                .font(.caption)
                .monospacedDigit()
            Text("·")
                .foregroundStyle(.tertiary)
            Text(codec)
                .font(.caption)
            if let codecProfile {
                Text(codecProfile)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }

        // Frame rate + mode
        if !frameRate.isEmpty {
            HStack(spacing: DesignSystem.Spacing.sm) {
                Text(frameRate)
                    .font(.caption)
                    .monospacedDigit()
                if let frameRateMode {
                    Text("(\(frameRateMode))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }

        // Bit depth + chroma
        HStack(spacing: DesignSystem.Spacing.sm) {
            if let bitDepth {
                Text(bitDepth)
                    .font(.caption)
            }
            if let chromaSubsampling {
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(chromaSubsampling)
                    .font(.caption)
            }
        }

        // HDR + Color info badges
        HStack(spacing: DesignSystem.Spacing.sm) {
            if let hdrFormat, !hdrFormat.isEmpty {
                OverlayBadgeRow(text: hdrFormat, color: .purple)
            }
            if isWideGamut, let colorPrimaries {
                OverlayBadgeRow(text: colorPrimaries, color: .cyan)
            }
        }
    }
}

// MARK: - Audio Track Metadata (Static)

private struct AudioTrackMetadataView: View, Equatable {
    let trackIndex: Int
    let trackCount: Int
    let codecDisplayName: String
    let channelLayout: String
    let sampleRateHz: Double
    let bitrateKbps: Float?
    let languageCode: String?

    @ViewBuilder
    var body: some View {
        // Track indicator (if multiple tracks)
        if trackCount > 1 {
            HStack(spacing: DesignSystem.Spacing.xs) {
                Text(String(localized: "Track"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\(trackIndex + 1)/\(trackCount)")
                    .font(.caption)
                    .monospacedDigit()
            }
        }

        // Audio track info
        HStack(spacing: DesignSystem.Spacing.sm) {
            Text(codecDisplayName)
                .font(.caption)
            Text("·")
                .foregroundStyle(.tertiary)
            Text(channelLayout)
                .font(.caption)
            Text("·")
                .foregroundStyle(.tertiary)
            Text(formatSampleRate(sampleRateHz))
                .font(.caption)
                .monospacedDigit()
        }

        // Bitrate + language
        HStack(spacing: DesignSystem.Spacing.sm) {
            if let bitrateKbps {
                Text("\(Int(bitrateKbps)) kbps")
                    .font(.caption)
                    .monospacedDigit()
            }
            if let languageCode, languageCode != "und" {
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(formatLanguage(languageCode))
                    .font(.caption)
            }
        }
    }

    private func formatSampleRate(_ hz: Double) -> String {
        if hz >= 1000 {
            return String(format: "%.1f kHz", hz / 1000.0)
        }
        return String(format: "%.0f Hz", hz)
    }

    private func formatLanguage(_ code: String) -> String {
        let locale = Locale.current
        return locale.localizedString(forLanguageCode: code) ?? code.uppercased()
    }
}

/// Hands the position to readouts that change with it. Read it here and not in
/// `VideoPlayerView`, which would then be rebuilt with its toolbar on every tick.
private struct PlaybackTimeReader<Content: View>: View {
    @ViewBuilder let content: (Double) -> Content

    var body: some View {
        content(PlayerViewModelManager.shared.precisePlaybackTime)
    }
}

// MARK: - AVPlayerView Wrapper (using Apple's default controls)

struct AVPlayerViewRepresentable: NSViewRepresentable {
    let player: AVPlayer?
    let showsControls: Bool

    func makeNSView(context: Context) -> AVPlayerView {
        let playerView = AVPlayerView()
        playerView.controlsStyle = showsControls ? .inline : .none
        playerView.videoGravity = .resizeAspect

        // Set player after view is laid out to avoid constraint warnings
        // AVPlayerView has internal constraints that need the view to have bounds first
        Task { @MainActor in
            playerView.player = player
        }

        return playerView
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        // Update controls style synchronously (safe, doesn't trigger layout)
        let newControlsStyle: AVPlayerViewControlsStyle = showsControls ? .inline : .none
        if nsView.controlsStyle != newControlsStyle {
            nsView.controlsStyle = newControlsStyle
        }

        // Update player asynchronously to avoid constraint conflicts during layout
        // Only update if player actually changed
        if nsView.player !== player {
            Task { @MainActor in
                nsView.player = player
            }
        }
    }

    static func dismantleNSView(_ nsView: AVPlayerView, coordinator: ()) {
        // Clean up player when view is removed
        nsView.player = nil
    }
}
