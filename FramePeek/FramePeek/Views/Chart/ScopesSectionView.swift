import SwiftUI
import FramePeekCore

/// Waveform, vectorscope and histogram of the frame at the playhead
struct ScopesSectionView: View {
    var viewModel: FramePeekViewModel
    var playerManager: PlayerViewModelManager
    let waveformScale: WaveformScale
    let showReferenceBoxes: Bool
    let generateWaveformData: Bool
    let generateVectorscopeData: Bool
    let isHDRContent: Bool
    let isDolbyVision: Bool

    /// The time to use for scope display - playback time takes priority, falls back to visible range center
    private var currentScopeTime: Double? {
        if let playbackTime = playerManager.currentPlaybackTime {
            return playbackTime
        }
        if let range = viewModel.visibleTimeRange {
            return (range.lowerBound + range.upperBound) / 2
        }
        return nil
    }

    /// The frame analysis to display in scopes - based on current time or latest
    private var currentFrameAnalysis: FrameColorAnalysis? {
        if let time = currentScopeTime {
            return viewModel.frameAnalysisAtTime(time)
        }
        return viewModel.colorAnalysis.last
    }

    /// Waveform data for the current frame
    private var currentWaveformData: WaveformData? {
        currentFrameAnalysis?.waveformData
    }

    /// Vectorscope data for the current frame
    private var currentVectorscopeData: VectorscopeData? {
        currentFrameAnalysis?.vectorscopeData
    }

    /// Histogram data for the current frame
    private var currentHistogram: ColorHistogram? {
        currentFrameAnalysis?.histogram
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            // Header with time indicator
            HStack(alignment: .firstTextBaseline, spacing: DesignSystem.Spacing.md) {
                Text("Scopes")
                    .font(.sectionTitle)

                if let time = currentFrameAnalysis?.time {
                    Text("Frame at \(formatTimeForChart(time, frameRate: viewModel.timecodeRate))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Side-by-side Waveform and Vectorscope
            HStack(alignment: .top, spacing: DesignSystem.Spacing.md) {
                // Waveform (flexible width - takes remaining space)
                if generateWaveformData {
                    if let waveformData = currentWaveformData {
                        WaveformScopeView(
                            waveformData: waveformData,
                            scale: waveformScale,
                            isHDR: isHDRContent,
                            height: 200
                        )
                        .frame(maxWidth: .infinity)
                    } else {
                        EmptyState(icon: "waveform.slash", title: "No waveform data available")
                            .frame(height: 200)
                    }
                }

                // Vectorscope (fixed square)
                if generateVectorscopeData {
                    if let vectorscopeData = currentVectorscopeData {
                        VectorscopeView(
                            vectorscopeData: vectorscopeData,
                            showReferenceBoxes: showReferenceBoxes,
                            size: 200
                        )
                    } else {
                        EmptyState(icon: "waveform.slash", title: "No vectorscope data available")
                            .frame(width: 200, height: 200)
                    }
                }
            }

            // Histogram below
            if let histogram = currentHistogram {
                RGBHistogramView(histogram: histogram, isHDRContent: isHDRContent, isDolbyVision: isDolbyVision)
            }
        }
    }
}
