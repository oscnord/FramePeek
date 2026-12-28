import AVFoundation
import Foundation

/// Splits a file into groups of pictures at its keyframes.
/// - Parameters:
///   - frames: the frame index, in presentation order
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
    let end = presentationEnd(of: frames)
    return gopRanges(in: frames).map { range in
        GOPSegment(
            startTime: frames[range.lowerBound].pts,
            endTime: range.upperBound < frames.count ? frames[range.upperBound].pts : end,
            frameRange: range
        )
    }
}

/// Trimming can cut the first and last group short, so only the groups between
/// them count
private func gopStructure(of segments: [GOPSegment]) -> GOPStructureType {
    let counts = segments.dropFirst().dropLast().map(\.frameCount).sorted()
    guard counts.count >= 3 else { return .unknown }

    let median = counts[counts.count / 2]
    let isFixed = counts[0] >= median - 1 && counts[counts.count - 1] <= median + 1
    return isFixed ? .fixed(frameCount: median) : .variable
}

/// Fills in the frames of neighbouring groups. Returns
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
            frames: details
        )
    }
}
