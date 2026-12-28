import Foundation
import Testing
@testable import FramePeekCore

struct AudioScopeTests {
    private let sampleRate = 48000.0

    /// 6 kHz at half of full scale, and nothing in a third channel
    @Test func tonesAreShownAtTheirPitchAndLevel() throws {
        let scope = measure(seconds: 2, channels: 3) { frame, channel in
            [0.5, 0.5, 0][channel] * sin(2 * .pi * 6000 * Double(frame) / sampleRate)
        }

        #expect(scope.spectrogram.count == scope.columns * AudioScope.rows)
        let column = scope.spectrogram.prefix(AudioScope.rows)
        let loudest = try #require(column.indices.max { column[$0] < column[$1] })
        #expect(loudest == 6000 * AudioScope.rows / 24000)

        #expect(abs(scope.channels[0].peakDB - -6) < 0.1)
        #expect(abs(scope.channels[0].averageDB - -9) < 0.1)
        #expect(scope.channels.map(\.isSilent) == [false, false, true])
    }

    @Test(arguments: [1.0, -1.0]) func correlationIsTheSignOfTheOtherChannel(sign: Double) {
        let scope = measure(seconds: 1, channels: 2) { frame, channel in
            [1, sign][channel] * 0.5 * sin(2 * .pi * 1000 * Double(frame) / sampleRate)
        }
        #expect(!scope.correlation.isEmpty)
        #expect(scope.correlation.allSatisfy { abs(Double($0) - sign) < 0.01 })
    }

    @Test func quietPassagesCountLessInTheOverallCorrelation() throws {
        let scope = measure(seconds: 2, channels: 2) { frame, channel in
            let isLoud = frame < 48000
            return (isLoud ? 0.5 : channel == 0 ? 0.005 : -0.005) * sin(2 * .pi * 1000 * Double(frame) / sampleRate)
        }
        #expect(try #require(scope.overallCorrelation) > 0.99)
    }

    /// Float files can hold samples that are not numbers
    @Test(arguments: [Double.nan, .infinity]) func damagedSamplesAreLeftOut(damage: Double) {
        let scope = measure(seconds: 1, channels: 2) { frame, _ in frame == 20000 ? damage : 0.5 }
        #expect(abs(scope.channels[0].peakDB - -6) < 0.1)
        #expect(scope.channels[0].averageDB.isFinite)
    }

    /// Two channels of the same tone must not look louder than one
    @Test func theSpectrogramDoesNotDependOnTheNumberOfChannels() {
        let tone = { (frame: Int, _: Int) in 0.5 * sin(2 * .pi * 1000 * Double(frame) / sampleRate) }
        #expect(measure(seconds: 1, channels: 1, tone).spectrogram == measure(seconds: 1, channels: 2, tone).spectrogram)
    }

    @Test func aTrackThatStartsLateIsDrawnWhereItIsHeard() throws {
        let scope = measure(seconds: 2, startingAt: 2, channels: 1) { frame, _ in 0.5 * sin(2 * .pi * 1000 * Double(frame) / sampleRate) }
        let firstSound = try #require(scope.spectrogram.firstIndex { $0 > 200 }) / AudioScope.rows
        #expect(abs(firstSound - scope.columns / 2) <= 1)
    }

    @Test func aSoundShorterThanOneBlockIsHeard() {
        let scope = measure(seconds: 0.02, channels: 1) { _, _ in 0.5 }
        #expect(abs(scope.channels[0].averageDB - -6) < 0.1)
    }

    /// JSON has no infinity, and one such value would leave the file without any result
    @Test func silenceCanBeWrittenAsJSON() throws {
        let output = ChannelsOutput(track: 1, scope: measure(seconds: 1, channels: 2) { _, _ in 0 })
        #expect(output.channels.allSatisfy { $0.isSilent && $0.peakDB == nil })
        #expect(output.stereoCorrelation == nil)
        _ = try JSONEncoder().encode(output)
    }

    private func measure(seconds: Double, startingAt start: Double = 0, channels: Int, _ sample: (Int, Int) -> Double) -> AudioScope {
        let frames = Int(seconds * sampleRate)
        let samples = (0..<frames * channels).map { Float(sample($0 / channels, $0 % channels)) }
        let meter = AudioScopeMeter(sampleRate: sampleRate, channelCount: channels, duration: start + seconds)
        samples.withUnsafeBufferPointer { meter.process($0, startingAt: start) }
        return meter.finish()
    }
}
