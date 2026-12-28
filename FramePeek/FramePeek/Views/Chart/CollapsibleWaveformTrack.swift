import SwiftUI
import FramePeekCore

struct CollapsibleWaveformTrack: View {
    let track: AudioTrackInfo
    let viewModel: FramePeekViewModel

    private var isExpanded: Bool { viewModel.expandedWaveformTracks.contains(track.index) }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            Button(action: toggle) { header }
                .buttonStyle(.plain)
                .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            if isExpanded {
                AudioWaveformView(track: track, viewModel: viewModel, height: 80)
            }
        }
    }

    private func toggle() {
        withAnimation(.snappy(duration: 0.2)) {
            guard !isExpanded else { return _ = viewModel.expandedWaveformTracks.remove(track.index) }
            viewModel.expandedWaveformTracks.insert(track.index)
        }
        viewModel.extractWaveform(trackIndex: track.index)
    }

    private var header: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .frame(width: 12, height: 12)
                .animation(nil, value: isExpanded)

            VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                Text("Track \(track.index)")
                    .font(.sectionTitle)
                Text(track.displayString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }
}
