import Foundation

/// Bitrate over time for the whole file
/// - Parameter frames: frames in presentation order
public func aggregateBitrate(
    of frames: [IndexedFrame],
    mode: BitrateVisualizationMode,
    averageFPS: Double?
) -> [BitrateSample] {
    guard let last = frames.last else { return [] }
    let end = last.pts + 1.0 / (averageFPS ?? 30.0)

    switch mode {
    case .second: return bitratePerSecond(of: frames, end: end)
    case .frame: return bitrateAroundEachFrame(of: frames, end: end)
    case .gop: return bitratePerGOP(of: frames, end: end)
    }
}

private func bitrateSample(at time: Double, bytes: Int64, duration: Double) -> BitrateSample {
    BitrateSample(time: time, bitrate: Double(bytes) * 8.0 / duration, duration: duration)
}

/// One sample per second. The last one also covers a remainder shorter than
/// half a second, which would otherwise show up as a false peak or dip.
private func bitratePerSecond(of frames: [IndexedFrame], end: Double) -> [BitrateSample] {
    let start = frames[0].pts
    let lastBucket = max(1, Int((end - start).rounded())) - 1
    var bytes = [Int64](repeating: 0, count: lastBucket + 1)
    for frame in frames {
        bytes[min(Int(frame.pts - start), lastBucket)] += frame.size
    }

    return bytes.enumerated().compactMap { index, total in
        guard total > 0 else { return nil }
        let bucketStart = start + Double(index)
        let duration = index == lastBucket ? end - bucketStart : 1.0
        return bitrateSample(at: bucketStart + 0.5, bytes: total, duration: duration)
    }
}

/// One sample per frame, averaged over the second around it
private func bitrateAroundEachFrame(of frames: [IndexedFrame], end: Double) -> [BitrateSample] {
    let start = frames[0].pts
    var first = 0
    var next = 0
    var bytes: Int64 = 0

    return frames.map { frame in
        while next < frames.count, frames[next].pts < frame.pts + 0.5 {
            bytes += frames[next].size
            next += 1
        }
        while frames[first].pts < frame.pts - 0.5 {
            bytes -= frames[first].size
            first += 1
        }
        let window = min(end, frame.pts + 0.5) - max(start, frame.pts - 0.5)
        return bitrateSample(at: frame.pts, bytes: bytes, duration: window)
    }
}

/// One sample per group of pictures, placed at its last frame
private func bitratePerGOP(of frames: [IndexedFrame], end: Double) -> [BitrateSample] {
    let starts = [0] + frames.indices.dropFirst().filter { frames[$0].isKeyframe }
    let ends = starts.dropFirst() + [frames.count]

    return zip(starts, ends).map { first, next in
        let gopEnd = next < frames.count ? frames[next].pts : end
        let bytes = frames[first..<next].reduce(0) { $0 + $1.size }
        return bitrateSample(at: frames[next - 1].pts, bytes: bytes, duration: gopEnd - frames[first].pts)
    }
}

// MARK: - Peak-Preserving Downsampling

/// Downsamples to at most `targetCount` samples, keeping the highest peaks above a threshold
public func downsampleWithPeakPreservation(
    samples: [BitrateSample],
    targetCount: Int,
    peakThreshold: Double = 1.2  // Peaks must be 20% above average
) -> [BitrateSample] {
    guard samples.count > targetCount, targetCount >= 2 else { return samples }

    // Calculate average bitrate
    let avgBitrate = samples.map(\.bitrate).reduce(0, +) / Double(samples.count)
    let threshold = avgBitrate * peakThreshold

    var peakIndices: [Int] = []
    for i in 1..<(samples.count - 1) {
        if samples[i].bitrate > samples[i-1].bitrate &&
           samples[i].bitrate > samples[i+1].bitrate &&
           samples[i].bitrate > threshold {
            peakIndices.append(i)
        }
    }

    // The first and last samples are always kept, so peaks share the rest
    let peakBudget = targetCount - 2
    if peakIndices.count > peakBudget {
        peakIndices.sort { samples[$0].bitrate > samples[$1].bitrate }
        peakIndices.removeLast(peakIndices.count - peakBudget)
    }

    // Always include first and last
    var includedIndices = Set<Int>([0, samples.count - 1])
    includedIndices.formUnion(peakIndices)

    // Fill remaining slots uniformly
    if includedIndices.count < targetCount {
        let remaining = targetCount - includedIndices.count
        let available = (0..<samples.count).filter { !includedIndices.contains($0) }

        if !available.isEmpty && remaining > 0 {
            let step = Double(available.count) / Double(remaining + 1)

            for i in 1...remaining {
                let idx = min(Int(round(Double(i) * step)), available.count - 1)
                includedIndices.insert(available[idx])
            }
        }
    }

    return includedIndices.sorted().map { samples[$0] }
}
