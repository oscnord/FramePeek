import SwiftUI
import FramePeekCore

/// Everything the main window shows about an open file: a column of cards with the timeline floating on top
struct FileAnalysisView: View {
    let viewModel: FramePeekViewModel
    @Binding var isTimelineVisible: Bool

    @State private var floatingHeight: CGFloat = 0
    /// Kept apart from the choice made for videos
    @State private var isAudioTimelineVisible = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: DesignSystem.Spacing.sm) {
                if !viewModel.isAudioOnly {
                    BitrateChartView(viewModel: viewModel)
                        .contentShape(Rectangle())
                    GOPStructureView(viewModel: viewModel)
                }

                if viewModel.isAudioOnly || viewModel.extendedInfo?.audioTracks.isEmpty == false {
                    VStack(spacing: DesignSystem.Spacing.lg) {
                        WaveformContainerView(viewModel: viewModel)
                        LoudnessCard(viewModel: viewModel)
                        if viewModel.hasAtmosObjects { AtmosCard(viewModel: viewModel) }
                        SpectrogramCard(viewModel: viewModel)
                        ChannelsCard(viewModel: viewModel)
                    }
                    .padding(.vertical, DesignSystem.Padding.lg)
                }

                if !viewModel.isAudioOnly, viewModel.extendedInfo?.audioTracks.isEmpty == false {
                    SyncAnalysisView(viewModel: viewModel)
                }

                if !viewModel.isAudioOnly, viewModel.extendedInfo != nil {
                    ColorAnalysisView(viewModel: viewModel)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)
            .padding(.bottom, viewModel.isAudioOnly ? 0 : floatingHeight + DesignSystem.Padding.sm)
        }
        .softTopScrollEdge()
        .padding(.bottom, viewModel.isAudioOnly ? floatingHeight : 0)
        .overlay(alignment: .bottom) {
            FloatingTimeline(viewModel: viewModel, isTimelineVisible: viewModel.isAudioOnly ? $isAudioTimelineVisible : $isTimelineVisible)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { floatingHeight = $0 }
        }
    }
}

private struct FloatingTimeline: View {
    @Bindable var viewModel: FramePeekViewModel
    @Binding var isTimelineVisible: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let problem = viewModel.videoProblem {
                IncompleteFileNotice(problem: problem, readableSeconds: viewModel.readableSeconds, durationSeconds: viewModel.durationSeconds)
                    .shadow(color: .black.opacity(0.1), radius: 10, y: 2)
                    .transition(.opacity)
            }

            if isTimelineVisible {
                TimelineView(
                    duration: viewModel.extendedInfo == nil ? 60 : viewModel.durationSeconds,
                    visibleTimeRange: $viewModel.visibleTimeRange,
                    frameRate: viewModel.timecodeRate,
                    isVisible: $isTimelineVisible
                )
                .placeholder(viewModel.extendedInfo == nil)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, DesignSystem.Padding.xl)
                .padding(.bottom, DesignSystem.Padding.xl)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                showButton
                    .padding(.horizontal, DesignSystem.Padding.xl)
                    .padding(.bottom, DesignSystem.Padding.lg)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var showButton: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { isTimelineVisible = true }
        } label: {
            HStack(spacing: DesignSystem.Spacing.xs) {
                Image(systemName: "timeline.selection")
                Text("Show Timeline")
            }
            .font(.caption)
            .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
            .padding(.horizontal, DesignSystem.Padding.md)
            .padding(.vertical, DesignSystem.Padding.sm)
            .card(radius: DesignSystem.CornerRadius.medium)
        }
        .buttonStyle(.plain)
    }
}
