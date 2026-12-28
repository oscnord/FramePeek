import SwiftUI
import FramePeekCore

/// The draggable info panel in the bottom left corner of the player.
/// Stays in the tree while hidden, so that expanded sections are remembered.
struct StatisticsOverlay: View {
    let isVisible: Bool
    let viewModel: FramePeekViewModel?
    let duration: Double
    let selectedAudioTrackIndex: Int

    @AppStorage("statisticsOverlayOffsetX") private var savedOffsetX: Double = 0
    @AppStorage("statisticsOverlayOffsetY") private var savedOffsetY: Double = 0

    // Section visibility settings (all expanded by default)
    @AppStorage("overlayShowVideo") private var showVideoSection: Bool = true
    @AppStorage("overlayShowPlayback") private var showPlaybackSection: Bool = true
    @AppStorage("overlayShowAudio") private var showAudioSection: Bool = true
    @AppStorage("overlayShowAnalysis") private var showAnalysisSection: Bool = true

    // Section expansion state
    @State private var videoSectionExpanded: Bool = true
    @State private var playbackSectionExpanded: Bool = true
    @State private var audioSectionExpanded: Bool = true
    @State private var analysisSectionExpanded: Bool = true

    // Overlay interaction state
    @State private var overlaySize: CGSize = .zero
    @State private var isOverlayHovered: Bool = false
    @GestureState private var overlayDrag: CGSize?

    var body: some View {
        if isVisible {
            GeometryReader { geometry in
                let offset = overlayOffset(movedBy: overlayDrag ?? .zero, in: geometry.size)
                statisticsOverlay
                    .fixedSize()
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { overlaySize = $0 }
                    .contentShape(Rectangle())
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, DesignSystem.Padding.lg)
                    .padding(.bottom, DesignSystem.Padding.xl3)
                    .offset(offset)
                    .onHover { hovering in
                        isOverlayHovered = hovering
                    }
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 3)
                            .updating($overlayDrag) { value, drag, _ in drag = value.translation }
                            .onEnded { value in
                                let offset = overlayOffset(movedBy: value.translation, in: geometry.size)
                                savedOffsetX = offset.width
                                savedOffsetY = offset.height
                            }
                    )
            }
        }
    }

    // MARK: - Panel

    private var statisticsOverlay: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            // Drag handle indicator
            dragHandleIndicator
            
            // Video Section
            if showVideoSection, viewModel?.isAudioOnly != true {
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
            if showAnalysisSection, viewModel?.isAudioOnly != true {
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
                .fill(Color.primary.opacity(isOverlayHovered || overlayDrag != nil ? 0.4 : 0.15))
                .frame(width: 36, height: 4)
                .animation(.easeInOut(duration: 0.15), value: isOverlayHovered)
                .animation(.easeInOut(duration: 0.15), value: overlayDrag != nil)
            Spacer()
        }
    }

    // MARK: - Video Section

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

    private var playbackSection: some View {
        OverlaySectionView(
            title: String(localized: "Playback"),
            systemImage: "play.circle",
            isExpanded: $playbackSectionExpanded
        ) { PlaybackTimeReader { currentTime in
            // Current time / Duration / Remaining
            HStack(spacing: DesignSystem.Spacing.sm) {
                Text(formatClock(currentTime))
                    .font(.caption)
                    .monospacedDigit()
                if duration > 0 {
                    OverlaySeparator("/")
                    Text(formatClock(duration))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text("(-\(formatClock(duration - currentTime)))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }

            // Frame number + SMPTE timecode
            if let info = viewModel?.extendedInfo, let fps = info.nominalFrameRate, fps > 0 {
                HStack(spacing: DesignSystem.Spacing.sm) {
                    // Frame number
                    let currentFrame = frameNumber(at: currentTime, fps: fps)
                    let totalFrames = frameNumber(at: duration, fps: fps)
                    Text(String(localized: "Frame"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("\(currentFrame.formatted())")
                        .font(.caption)
                        .monospacedDigit()
                    if totalFrames > 0 {
                        OverlaySeparator("/")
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
                    Text(formatTimecode(frame: frameNumber(at: currentTime, fps: fps), fps: fps))
                        .font(.system(size: 10, design: .monospaced))
                }
            }

            // Bitrate sparkline + current value
            if let viewModel, !viewModel.samples.isEmpty {
                HStack(spacing: DesignSystem.Spacing.sm) {
                    BitrateSparklineView(
                        samples: viewModel.samples,
                        currentTime: currentTime,
                        windowSeconds: 15,
                        width: 70,
                        height: 18
                    )

                    if let bitrate = bitrate(at: currentTime, in: viewModel.samples) {
                        Text(formatBitrate(bitrate))
                            .font(.caption)
                            .monospacedDigit()
                    }
                }
            }
        } }
    }

    // MARK: - Audio Section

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
                if let viewModel,
                   let waveformSamples = viewModel.waveformData[audioTrack.index],
                   let amplitude = amplitude(at: currentTime, in: waveformSamples) {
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

    private var analysisSection: some View {
        OverlaySectionView(
            title: String(localized: "Analysis"),
            systemImage: "waveform.badge.magnifyingglass",
            isExpanded: $analysisSectionExpanded
        ) { PlaybackTimeReader { currentTime in
            // GOP info + frame type timeline
            if let viewModel, let gopAnalysis = viewModel.gopAnalysis,
               let index = gopIndex(at: currentTime, in: gopAnalysis.segments) {
                CurrentGOPView(
                    viewModel: viewModel,
                    index: index,
                    segment: gopAnalysis.segments[index],
                    count: gopAnalysis.segments.count,
                    time: currentTime
                )
            }

            // A/V Sync status
            if let viewModel, let syncResult = viewModel.syncAnalysisResult {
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
            if let viewModel,
               let analysis = viewModel.frameAnalysisAtTime(currentTime) {
                LightReadout(brightness: analysis.luminance.average, temperature: analysis.colorTemperature?.cct)
            } else if let viewModel, let light = light(at: currentTime, in: viewModel.colorSamples) {
                // Fallback to legacy brightness/temperature if no color analysis
                LightReadout(brightness: light.brightness, temperature: light.colorTemperature)
            }

            // Keyframe distance
            if let viewModel, let distances = keyframeDistances(at: currentTime, in: viewModel.keyframeTimes) {
                HStack(spacing: DesignSystem.Spacing.sm) {
                    if let prev = distances.prev {
                        Text("◀ \(String(format: "%.1fs", prev))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "key")
                        .font(.system(size: 9))
                        .foregroundStyle(.orange)
                    if let next = distances.next {
                        Text("\(String(format: "%.1fs", next)) ▶")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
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
                setAllSectionsExpanded(false)
            }
            Button(String(localized: "Expand All")) {
                setAllSectionsExpanded(true)
            }
        }
    }

    private func setAllSectionsExpanded(_ expanded: Bool) {
        videoSectionExpanded = expanded
        playbackSectionExpanded = expanded
        audioSectionExpanded = expanded
        analysisSectionExpanded = expanded
    }

    // MARK: - Overlay Position

    /// Distance from the bottom left corner, limited so that the panel stays inside the window.
    /// If the panel is larger than the window, its top left corner stays visible.
    private func overlayOffset(movedBy drag: CGSize, in window: CGSize) -> CGSize {
        let left = -DesignSystem.Padding.lg
        let right = window.width - overlaySize.width + left
        let bottom = DesignSystem.Padding.xl3
        let top = overlaySize.height - window.height + bottom
        return CGSize(
            width: max(left, min(right, savedOffsetX + drag.width)),
            height: max(top, min(bottom, savedOffsetY + drag.height))
        )
    }
}

private struct LightReadout: View {
    let brightness: Double
    let temperature: Double?

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            value(String(format: "%.0f%%", brightness * 100), systemImage: "sun.max")
            if let temperature {
                value(String(format: "%.0fK", temperature), systemImage: "thermometer.medium")
            }
        }
    }

    private func value(_ text: String, systemImage: String) -> some View {
        HStack(spacing: DesignSystem.Spacing.xs) {
            Image(systemName: systemImage)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption)
                .monospacedDigit()
        }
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
