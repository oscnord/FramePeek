import AVFoundation
import CoreMedia

/// AVAssetReader blocks its thread while it waits for media. A few readers can
/// occupy every thread Swift concurrency has, and then nothing in the process
/// moves again, so reading gets threads of its own. Decoding a long track takes
/// far longer than listing its samples and must not keep that waiting.
private let readerQueue = makeReaderQueue()
private let decoderQueue = makeReaderQueue()

private func makeReaderQueue() -> OperationQueue {
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = ProcessInfo.processInfo.activeProcessorCount
    queue.qualityOfService = .userInitiated
    return queue
}

/// Passes every sample of a track to `handle`, one at a time and off the calling thread.
/// - Returns: false when the reading was cancelled or stopped by an error
func readSamples(
    of track: AVAssetTrack,
    in asset: AVAsset,
    settings: [String: Any]? = nil,
    handle: @escaping (CMSampleBuffer) -> Void
) async -> Bool {
    guard let reader = try? AVAssetReader(asset: asset) else { return false }
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else { return false }
    reader.add(output)

    let operation = BlockOperation()
    operation.addExecutionBlock { [unowned operation] in
        guard reader.startReading() else { return }
        while !operation.isCancelled, autoreleasepool(invoking: {
            guard let sample = output.copyNextSampleBuffer() else { return false }
            handle(sample)
            return true
        }) {}
        reader.cancelReading()
    }

    return await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
            // Also called for an operation cancelled before it started
            operation.completionBlock = {
                if let error = reader.error {
                    Log.analysis.error("Reading stopped early: \(error.localizedDescription)")
                }
                continuation.resume(returning: reader.status == .completed)
            }
            (settings == nil ? readerQueue : decoderQueue).addOperation(operation)
        }
    } onCancel: {
        operation.cancel()
    }
}

// MARK: - Decoded audio

/// Decodes audio to interleaved floats with the track's own rate and channels
let interleavedFloatSettings: [String: Any] = [
    AVFormatIDKey: kAudioFormatLinearPCM,
    AVLinearPCMBitDepthKey: 32,
    AVLinearPCMIsFloatKey: true,
    AVLinearPCMIsBigEndianKey: false,
    AVLinearPCMIsNonInterleaved: false
]

extension CMSampleBuffer {
    /// Samples decoded with `interleavedFloatSettings`. Does nothing for empty marker buffers.
    func withInterleavedFloats(_ body: (UnsafeBufferPointer<Float>, AudioStreamBasicDescription) -> Void) {
        guard let format = formatDescription?.audioStreamBasicDescription,
              format.mChannelsPerFrame > 0, format.mSampleRate > 0,
              let block = try? dataBuffer?.makeContiguous() else { return }
        try? block.withUnsafeMutableBytes { bytes in
            body(UnsafeBufferPointer(bytes.bindMemory(to: Float.self)), format)
        }
    }
}
