import SwiftUI
import FramePeekCore

struct QuickSummaryCard: View {
    let info: ExtendedVideoInfo

    var body: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ], spacing: 10) {
                if info.isAudioOnly {
                    SummaryItem(label: "Channels", value: info.audioTracks.shared(\.channelLayout), icon: "speaker.wave.2")
                } else {
                    SummaryItem(label: "Resolution", value: info.resolution, icon: "rectangle.on.rectangle")
                }
                SummaryItem(label: "Duration", value: info.durationFormatted, icon: "clock")
                SummaryItem(label: "Codec", value: info.isAudioOnly ? info.audioTracks.shared(\.codecDisplayName) : info.codec, icon: "cpu")
                if info.isAudioOnly {
                    SummaryItem(label: "Sample Rate", value: info.audioTracks.shared(\.sampleRate), icon: "waveform.path")
                } else {
                    SummaryItem(label: "FPS", value: info.frameRate, icon: "speedometer")
                }
                SummaryItem(label: "Size", value: info.fileSize, icon: "doc")
                SummaryItem(label: "Bitrate", value: info.overallBitrate, icon: "arrow.up.arrow.down")
            }
        }
        .padding(DesignSystem.Padding.md) // Use design system padding for consistency
    }
}

struct SummaryItem: View {
    let label: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 14)
                .unredacted()

            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .unredacted()
                Text(value)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .help(value)
            }

            Spacer(minLength: 0)
        }
    }
}
