import AVFoundation
import Foundation

/// Splits a file into groups of pictures at its keyframes.
/// - Parameters:
///   - frames: the frame index, in decode order
///   - range: keeps only the groups that overlap this part of the file
public func analyzeGOPs(in frames: [IndexedFrame], overlapping range: ClosedRange<Double>? = nil) -> GOPAnalysisResult {
    let allSegments = gopSegments(in: frames)
    let segments = allSegments.filter { segment in
        range.map { segment.endTime > $0.lowerBound && segment.startTime <= $0.upperBound } ?? true
    }
    let structure = gopStructure(of: allSegments)

    return GOPAnalysisResult(
        segments: segments,
        isPreview: range != nil,
        scannedUntilSeconds: segments.last?.endTime ?? 0,
        isFinished: true,
        structureType: structure,
        representativeGOP: segments.first { $0.frameCount == structure.fixedFrameCount }
    )
}

private func gopSegments(in frames: [IndexedFrame]) -> [GOPSegment] {
    guard !frames.isEmpty else { return [] }
    let times = frames.map(\.pts).sorted()
    let end = times[times.count - 1] + (FrameIntervals(sortedTimes: times)?.average ?? 0)

    // A trimmed file can start in the middle of a group
    let starts = [0] + frames.indices.dropFirst().filter { frames[$0].isKeyframe }
    let ends = starts.dropFirst() + [frames.count]

    return zip(starts, ends).map { first, next in
        GOPSegment(
            startTime: frames[first].pts,
            endTime: next < frames.count ? frames[next].pts : end,
            frameRange: first..<next
        )
    }
}

/// Trimming can cut the first and last group short, and open groups make the
/// first one shorter than the rest, so only the groups between them count
private func gopStructure(of segments: [GOPSegment]) -> GOPStructureType {
    let counts = segments.dropFirst().dropLast().map(\.frameCount).sorted()
    guard counts.count >= 3 else { return .unknown }

    let median = counts[counts.count / 2]
    let isFixed = counts[0] >= median - 1 && counts[counts.count - 1] <= median + 1
    return isFixed ? .fixed(frameCount: median) : .variable
}

/// Fills in the frames of neighbouring groups, in presentation order. Returns
/// nil when the codec's picture types cannot be read.
public func loadFrameDetails(
    of segments: [GOPSegment],
    from frames: [IndexedFrame],
    in asset: AVURLAsset
) async -> [GOPSegment]? {
    guard let first = segments.first?.frameRange.lowerBound,
          let end = segments.last?.frameRange.upperBound,
          first >= 0, end <= frames.count,
          let types = await loadFrameTypes(of: frames[first..<end], in: asset) else { return nil }

    return segments.map { segment in
        let details = segment.frameRange.map { index in
            FrameInfo(time: frames[index].pts, type: types[index - first], size: frames[index].size)
        }
        return GOPSegment(
            id: segment.id,
            startTime: segment.startTime,
            endTime: segment.endTime,
            frameRange: segment.frameRange,
            frames: details.sorted { $0.time < $1.time }
        )
    }
}
