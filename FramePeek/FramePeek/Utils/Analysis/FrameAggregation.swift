import Foundation

/// Times that should be a whole number of seconds apart can miss it by a rounding error
private let timeTolerance = 1e-6

/// Broken timestamps can claim a length of centuries
private let maxTimeBuckets = 1_000_000.0

/// When the last frame leaves the screen
/// - Parameter frames: frames in presentation order
public func presentationEnd(of frames: [IndexedFrame]) -> Double {
    guard let last = frames.last else { return 0 }
    let end = frames.reduce(last.pts) { max($0, $1.pts + $1.duration) }
    guard end <= last.pts else { return end }
    return last.pts + (FrameIntervals(sortedTimes: frames.map(\.pts))?.average ?? 1.0 / 30)
}

/// Splits frames at the keyframes. In open groups the frames shown before a
/// keyframe belong to the group before it, though they are stored after it.
/// - Parameter frames: frames in presentation order
func gopRanges(in frames: [IndexedFrame]) -> [Range<Int>] {
    guard !frames.isEmpty else { return [] }
    // A trimmed file can start in the middle of a group
    var starts = [0]
    for index in frames.indices where frames[index].isKeyframe && frames[index].pts > frames[starts[starts.count - 1]].pts {
        starts.append(index)
    }
    return zip(starts, starts.dropFirst() + [frames.count]).map { $0..<$1 }
}

/// Total size over total length, whatever the buckets of the chart
/// - Parameter frames: frames in presentation order
public func averageBitrate(of frames: [IndexedFrame]) -> Double {
    guard let first = frames.first else { return 0 }
    return bitrate(of: frames[...], duration: presentationEnd(of: frames) - first.pts)
}

/// Bitrate over time for the whole file
/// - Parameter frames: frames in presentation order
public func aggregateBitrate(of frames: [IndexedFrame], mode: BitrateVisualizationMode) -> [BitrateSample] {
    guard !frames.isEmpty else { return [] }
    let end = presentationEnd(of: frames)

    switch mode {
    case .second: return bitratePerSecond(of: frames, end: end)
    case .frame: return bitrateAroundEachFrame(of: frames, end: end)
    case .gop: return bitratePerGOP(of: frames, end: end)
    }
}

private func bitrate(of frames: ArraySlice<IndexedFrame>, duration: Double) -> Double {
    Double(frames.reduce(0) { $0 + $1.size }) * 8 / duration
}

/// One sample per second, zero where nothing is stored. The last one also covers
/// a remainder shorter than half a second, which would otherwise show up as a
/// false peak or dip.
private func bitratePerSecond(of frames: [IndexedFrame], end: Double) -> [BitrateSample] {
    let start = frames[0].pts
    let length = max(1, ((end - start) / maxTimeBuckets).rounded(.up))
    let lastBucket = max(1, Int(((end - start) / length).rounded())) - 1
    var bytes = [Int64](repeating: 0, count: lastBucket + 1)
    for frame in frames {
        bytes[min(Int((frame.pts - start + timeTolerance) / length), lastBucket)] += frame.size
    }

    return bytes.enumerated().map { index, total in
        let bucketStart = start + Double(index) * length
        let duration = index == lastBucket ? end - bucketStart : length
        return BitrateSample(time: bucketStart + length / 2, bitrate: Double(total) * 8 / duration, duration: duration)
    }
}

/// One sample per frame, averaged over the second around it
private func bitrateAroundEachFrame(of frames: [IndexedFrame], end: Double) -> [BitrateSample] {
    let start = frames[0].pts
    var first = 0
    var next = 0
    var bytes: Int64 = 0

    return frames.map { frame in
        while next < frames.count, frames[next].pts < frame.pts + 0.5 - timeTolerance {
            bytes += frames[next].size
            next += 1
        }
        while frames[first].pts < frame.pts - 0.5 - timeTolerance {
            bytes -= frames[first].size
            first += 1
        }
        let window = min(end, frame.pts + 0.5) - max(start, frame.pts - 0.5)
        return BitrateSample(time: frame.pts, bitrate: Double(bytes) * 8 / window, duration: window)
    }
}

/// One sample per group of pictures, placed at its last frame
private func bitratePerGOP(of frames: [IndexedFrame], end: Double) -> [BitrateSample] {
    gopRanges(in: frames).map { range in
        let gopEnd = range.upperBound < frames.count ? frames[range.upperBound].pts : end
        let duration = gopEnd - frames[range.lowerBound].pts
        return BitrateSample(
            time: frames[range.upperBound - 1].pts,
            bitrate: bitrate(of: frames[range], duration: duration),
            duration: duration
        )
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
