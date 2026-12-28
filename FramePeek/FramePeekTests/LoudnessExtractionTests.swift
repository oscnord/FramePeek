import Testing
import Foundation
import AVFoundation
@testable import FramePeekCore

/// End-to-end loudness extraction against the golden fixture
/// (5 s, AAC 440 Hz sine audio track)
struct LoudnessExtractionTests {

    @Test func analysisEngine_includesLoudnessInResult() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/golden-h264.mp4")

        let engine = AnalysisEngine()
        let result = try await engine.analyze(url: url, options: AnalysisOptions(includeLoudness: true))

        let loudness = try #require(result.loudness)
        #expect(loudness.integratedLUFS?.isFinite == true)
    }

    @Test func goldenFixture_producesFiniteLoudness() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/golden-h264.mp4")

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)

        var result: LoudnessResult?
        var shortTermCount = 0
        for await update in analyzeAudio(asset: asset, track: track, measuringLoudness: true) {
            shortTermCount += update.shortTermLoudness.count
            result = update.loudness ?? result
        }

        let final = try #require(result)
        let integrated = try #require(final.integratedLUFS)
        #expect(integrated.isFinite)
        #expect(integrated > -70 && integrated < 0)
        let peak = try #require(final.truePeakDBTP)
        #expect(peak.isFinite && peak < 0)
        #expect(shortTermCount > 0)
    }

    /// WAV files name the surrounds differently from the layout the meter asks for, which silenced them
    @Test(arguments: [kAudioChannelLayoutTag_WAVE_5_1_B, kAudioChannelLayoutTag_WAVE_5_1_A])
    func surroundChannelsAreHeard(layoutTag: AudioChannelLayoutTag) async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeSurroundTone(to: url, layoutTag: layoutTag)

        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        var peak = 0.0
        for await update in analyzeAudio(asset: asset, track: track, waveform: (1, 10), measuringLoudness: true) {
            peak = max(peak, update.waveform.map(\.amplitude).max() ?? 0)
        }
        #expect(abs(peak - 0.5) < 0.01)
    }

    private func writeSurroundTone(to url: URL, layoutTag: AudioChannelLayoutTag) throws {
        let layout = try #require(AVAudioChannelLayout(layoutTag: layoutTag))
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channelLayout: layout)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000))
        buffer.frameLength = 48000
        for frame in 0..<48000 {
            buffer.floatChannelData?[4][frame] = 0.5 * sin(Float(frame) * 0.1)
        }
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    }

    /// Blocked readers once took every thread of the concurrency pool and hung the process
    @Test func moreReadersThanCoresAllFinish() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/golden-h264.mp4")
        let readerCount = ProcessInfo.processInfo.activeProcessorCount * 4

        let finished = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<readerCount {
                group.addTask {
                    let asset = AVURLAsset(url: url)
                    guard let track = await AVAssetLoader.firstTrack(of: asset, mediaType: .audio) else { return false }
                    return await analyzeAudio(asset: asset, track: track, measuringLoudness: true).contains { $0.loudness != nil }
                }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(finished == readerCount)
    }

    @Test func waveformShowsOutOfPhaseStereoInTheRightWindow() throws {
        // One second of silence, then half a second of opposite channels
        let silence = [Float](repeating: 0, count: 200)
        let tone = [Float](repeating: 0, count: 50).flatMap { _ in [0.5, -0.5] as [Float] }
        var peaks = try #require(WaveformPeaks(duration: 2, steps: 4))
        (silence + tone).withUnsafeBufferPointer {
            peaks.add($0, channels: 2, sampleRate: 100, startingAt: 0)
        }
        #expect(peaks.takeRemainingWindows().map(\.amplitude) == [0, 0, 0.5])
    }
}
