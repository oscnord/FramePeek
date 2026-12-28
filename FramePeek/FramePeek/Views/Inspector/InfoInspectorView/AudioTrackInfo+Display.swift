import Foundation
import FramePeekCore

extension AudioTrackInfo {
    /// Stands in for the track of a file that is still being opened
    static let placeholder = AudioTrackInfo(
        index: 1, codec: "aac", codecDisplayName: "AAC", channels: 2, channelLayout: "Stereo",
        sampleRateHz: 48_000, bitrateKbps: 128, languageCode: "eng"
    )

    var sampleRate: String { sampleRateHz > 0 ? String(format: "%.1f kHz", sampleRateHz / 1000) : "" }
    var bitrate: String { bitrateKbps.map { $0 > 0 ? String(format: "%.0f kb/s", $0) : "" } ?? "" }
    var language: String { languageCode.map { $0 == "und" ? "" : $0.uppercased() } ?? "" }

    var shortName: String {
        String(localized: "Track \(index)") + (language.isEmpty ? "" : " · \(language)")
    }

    var displayString: String {
        [codecDisplayName, channelLayout, sampleRate, bitrate, language].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

extension [AudioTrackInfo] {
    /// What the tracks have in common
    func shared(_ value: KeyPath<AudioTrackInfo, String>) -> String {
        let values = Set(map { $0[keyPath: value] })
        return values.count == 1 ? values.first! : String(localized: "Mixed")
    }
}

extension ExtendedVideoInfo {
    var isAudioOnly: Bool { resolution == "N/A" && !audioTracks.isEmpty }

    var subtitle: String {
        guard isAudioOnly else { return "\(resolution) • \(codec)" }
        let codec = audioTracks.shared(\.codecDisplayName)
        guard audioTracks.count > 1 else { return "\(audioTracks[0].channelLayout) • \(codec)" }
        return String(localized: "\(audioTracks.count) audio tracks") + " • \(codec)"
    }
}
