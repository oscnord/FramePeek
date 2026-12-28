import SwiftUI

// MARK: - Video Metadata Section (Static)

struct VideoMetadataSectionView: View, Equatable {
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
            OverlaySeparator("·")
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
                OverlaySeparator("·")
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

struct AudioTrackMetadataView: View, Equatable {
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
            OverlaySeparator("·")
            Text(channelLayout)
                .font(.caption)
            OverlaySeparator("·")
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
                OverlaySeparator("·")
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

struct OverlaySeparator: View {
    private let symbol: LocalizedStringKey

    init(_ symbol: LocalizedStringKey) {
        self.symbol = symbol
    }

    var body: some View {
        Text(symbol)
            .foregroundStyle(.tertiary)
    }
}
