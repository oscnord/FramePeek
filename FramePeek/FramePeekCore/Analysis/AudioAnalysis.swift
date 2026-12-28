import AVFoundation

private let updateIntervalSeconds = 0.2

public struct AudioUpdate: Sendable {
    /// Measured since the last update
    public let waveform: [WaveformSample]
    public let shortTermLoudness: [LoudnessSample]
    /// Only in the last update, and only when the whole track was read
    public let loudness: LoudnessResult?
    public let isFinished: Bool
}

/// Reads an audio track once for its waveform, its loudness or both. macOS decodes one track at a time,
/// so two readers of the same track take twice as long as one.
///
/// Updates arrive while the file is being read. The last one has `isFinished`
/// set, unless the reading was cancelled or stopped by an error.
///
/// - Parameter waveform: Length of the track in seconds, and the number of equal steps to give the peak level of
public func analyzeAudio(
    asset: AVAsset,
    track: AVAssetTrack,
    waveform: (duration: Double, steps: Int)? = nil,
    measuringLoudness: Bool = false
) -> AsyncStream<AudioUpdate> {
    AsyncStream { continuation in
        let task = Task.detached(priority: .userInitiated) {
            var peaks = waveform.flatMap(WaveformPeaks.init)
            var meter: LoudnessMeter?
            var lastUpdate = Date.now

            let settings = measuringLoudness ? await loudnessSettings(for: track) : interleavedFloatSettings
            let isComplete = await readSamples(of: track, in: asset, settings: settings) { sample in
                sample.withInterleavedFloats { floats, format in
                    let channels = Int(format.mChannelsPerFrame)
                    peaks?.add(
                        floats,
                        channels: channels,
                        sampleRate: format.mSampleRate,
                        startingAt: sample.presentationTimeStamp.seconds
                    )
                    guard measuringLoudness else { return }
                    let current = meter ?? LoudnessMeter(sampleRate: format.mSampleRate, channelCount: channels)
                    meter = current
                    current.process(interleaved: floats, frameCount: floats.count / current.channelCount)
                }
                guard Date.now.timeIntervalSince(lastUpdate) >= updateIntervalSeconds else { return }
                continuation.yield(AudioUpdate(
                    waveform: peaks?.takeFinishedWindows() ?? [],
                    shortTermLoudness: meter?.drainNewShortTermSamples() ?? [],
                    loudness: nil,
                    isFinished: false
                ))
                lastUpdate = .now
            }

            continuation.yield(AudioUpdate(
                waveform: peaks?.takeRemainingWindows() ?? [],
                shortTermLoudness: meter?.drainNewShortTermSamples() ?? [],
                loudness: isComplete ? meter?.finish() : nil,
                isFinished: isComplete
            ))
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}
