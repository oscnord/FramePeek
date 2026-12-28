import Accelerate
import AVFoundation

/// Highest absolute level across all channels in each window of time
struct WaveformPeaks {
    private let windowSeconds: Double
    private var peaks: [Float]
    private var current = 0
    private var taken = 0

    init?(duration: Double, steps: Int) {
        guard duration > 0, steps > 0 else { return nil }
        windowSeconds = duration / Double(steps)
        peaks = [Float](repeating: 0, count: steps)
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
