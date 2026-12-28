import SwiftUI
import FramePeekCore

struct WaveformContainerView: View {
    let viewModel: FramePeekViewModel

    private var tracks: [AudioTrackInfo] {
        viewModel.extendedInfo?.audioTracks ?? [.placeholder]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            header
            if tracks.count == 1 {
                singleTrack(tracks[0])
            } else {
                ForEach(tracks, id: \.index) { CollapsibleWaveformTrack(track: $0, viewModel: viewModel) }
            }
        }
        .padding(DesignSystem.Padding.lg)
        .card()
        .padding(.horizontal, DesignSystem.Padding.lg)
    }

    @ViewBuilder private func singleTrack(_ track: AudioTrackInfo) -> some View {
        Text(track.displayString)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .placeholder(viewModel.extendedInfo == nil)
        AudioWaveformView(track: track, viewModel: viewModel, height: viewModel.isAudioOnly ? 160 : 80)
    }

    private var header: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            Text("Audio").font(.headline)
            if tracks.count > 1 {
                Text(verbatim: "(\(tracks.count))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !viewModel.waveformData.isEmpty, !viewModel.isExtractingWaveforms { refreshButton }
        }
        .frame(height: 20)
    }

    private var refreshButton: some View {
        Button(action: viewModel.refreshWaveforms) {
            HStack(spacing: 3) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9))
                if viewModel.waveformLoadedFromCache {
                    Text("Cached")
                        .font(.system(size: 10))
                }
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .tinted(.secondary, radius: 4)
        }
        .buttonStyle(.plain)
        .help(String(localized: "Refresh waveform data"))
    }
}
