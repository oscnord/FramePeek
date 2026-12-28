import Accelerate
import AVFoundation

private let updateIntervalSeconds = 0.15

/// Peak level of an audio track over time, in `maxSamples` equal steps.
///
/// Updates arrive while the file is being read. The last one has `isFinished`
/// set, unless the reading was cancelled or stopped by an error.
public func extractWaveformFast(
    asset: AVAsset,
    audioTrack: AVAssetTrack,
    durationSeconds: Double,
    maxSamples: Int = 2000
) -> AsyncStream<WaveformUpdate> {
    AsyncStream { continuation in
        let task = Task.detached(priority: .userInitiated) {
            defer { continuation.finish() }
            guard durationSeconds > 0, maxSamples > 0 else { return }

            var peaks = WaveformPeaks(windowSeconds: durationSeconds / Double(maxSamples), windowCount: maxSamples)
            var lastUpdate = Date.now

            let isComplete = await readSamples(of: audioTrack, in: asset, settings: interleavedFloatSettings) { sample in
                sample.withInterleavedFloats { floats, format in
                    peaks.add(
                        floats,
                        channels: Int(format.mChannelsPerFrame),
                        sampleRate: format.mSampleRate,
                        startingAt: sample.presentationTimeStamp.seconds
                    )
                }
                guard Date.now.timeIntervalSince(lastUpdate) >= updateIntervalSeconds else { return }
                continuation.yield(WaveformUpdate(appendedSamples: peaks.takeFinishedWindows(), isFinished: false))
                lastUpdate = .now
            }
            continuation.yield(WaveformUpdate(appendedSamples: peaks.takeRemainingWindows(), isFinished: isComplete))
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}

/// Highest absolute level across all channels in each window of time
struct WaveformPeaks {
    private let windowSeconds: Double
    private var peaks: [Float]
    private var current = 0
    private var taken = 0

    init(windowSeconds: Double, windowCount: Int) {
        self.windowSeconds = windowSeconds
        peaks = [Float](repeating: 0, count: windowCount)
    }

    mutating func add(_ samples: UnsafeBufferPointer<Float>, channels: Int, sampleRate: Double, startingAt start: Double) {
        guard start.isFinite, let base = samples.baseAddress else { return }
        let frameCount = samples.count / channels
        var frame = 0

        while frame < frameCount {
            let time = start + Double(frame) / sampleRate
            current = min(max(Int(time / windowSeconds), current), peaks.count - 1)
            let end = min(frameCount, max(frame + 1, firstFrame(afterWindow: current, sampleRate: sampleRate, start: start)))

            var peak: Float = 0
            vDSP_maxmgv(base + frame * channels, 1, &peak, vDSP_Length((end - frame) * channels))
            peaks[current] = max(peaks[current], peak)
            frame = end
        }
    }

    private func firstFrame(afterWindow window: Int, sampleRate: Double, start: Double) -> Int {
        guard window < peaks.count - 1 else { return .max }
        return Int(((Double(window + 1) * windowSeconds - start) * sampleRate).rounded(.up))
    }

    /// Windows that later samples cannot change
    mutating func takeFinishedWindows() -> [WaveformSample] {
        take(upTo: current)
    }

    mutating func takeRemainingWindows() -> [WaveformSample] {
        take(upTo: current + 1)
    }

    private mutating func take(upTo end: Int) -> [WaveformSample] {
        defer { taken = end }
        return (taken..<end).map { window in
            let level = Double(min(peaks[window], 1))
            return WaveformSample(
                time: (Double(window) + 0.5) * windowSeconds,
                amplitude: level,
                minAmplitude: level,
                maxAmplitude: level
            )
        }
    }
}
