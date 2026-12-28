import SwiftUI
import FramePeekCore

// MARK: - GOP Duration Category

enum GOPDurationCategory {
    case consistent    // Within 10% of average
    case slightlyLong  // 10-30% longer
    case slightlyShort // 10-30% shorter
    case long          // >30% longer
    case short         // >30% shorter

    var color: Color {
        switch self {
        case .consistent: return Color(red: 0.3, green: 0.7, blue: 0.4)    // Soft green
        case .slightlyLong: return Color(red: 0.4, green: 0.6, blue: 0.8)  // Soft blue
        case .slightlyShort: return Color(red: 0.9, green: 0.7, blue: 0.3) // Soft yellow
        case .long: return Color(red: 0.3, green: 0.5, blue: 0.9)          // Blue
        case .short: return Color(red: 0.9, green: 0.5, blue: 0.3)         // Orange
        }
    }

    static func from(variance: Double) -> GOPDurationCategory {
        if abs(variance) < 0.1 {
            return .consistent
        } else if variance > 0.3 {
            return .long
        } else if variance < -0.3 {
            return .short
        } else if variance > 0 {
            return .slightlyLong
        } else {
            return .slightlyShort
        }
    }
}

// MARK: - Processed GOP for Display

struct DisplayGOP: Equatable {
    let startTime: Double
    let endTime: Double
    let duration: Double
    let frameCount: Int
    let originalIndices: ClosedRange<Int>
    let durationVariance: Double // 0 = matches avg, >0 = longer, <0 = shorter

    var isAggregated: Bool { originalIndices.count > 1 }

    init(_ segments: ArraySlice<GOPSegment>, averageDuration: Double) {
        startTime = segments[segments.startIndex].startTime
        endTime = segments[segments.endIndex - 1].endTime
        duration = segments.reduce(0) { $0 + $1.duration }
        frameCount = segments.reduce(0) { $0 + $1.frameCount }
        originalIndices = segments.startIndex...(segments.endIndex - 1)
        durationVariance = averageDuration > 0
            ? (duration / Double(segments.count) - averageDuration) / averageDuration
            : 0
    }
}

extension [DisplayGOP] {
    /// Index of the block that covers `time`. The blocks are in time order and do not overlap.
    func blockIndex(at time: Double) -> Int? {
        let index = lowerBound(in: self, targetTime: time.nextUp, timeKeyPath: \.startTime) - 1
        guard index >= 0, time < self[index].endTime else { return nil }
        return index
    }
}

// MARK: - Data Preparation

func averageGOPDuration(of segments: [GOPSegment]) -> Double {
    let durations = segments.map(\.duration).filter { $0.isFinite && $0 > 0 }
    return durations.isEmpty ? 1.0 : durations.reduce(0, +) / Double(durations.count)
}

/// One block per segment in `domain`, or one per run of segments when there are more than `maxCount`
func displayGOPs(
    of segments: [GOPSegment],
    in domain: ClosedRange<Double>,
    maxCount: Int,
    averageDuration: Double
) -> [DisplayGOP] {
    let visible = segments
        .drop { $0.endTime < domain.lowerBound }
        .prefix { $0.startTime <= domain.upperBound }
    let batchSize = max(1, Int(ceil(Double(visible.count) / Double(maxCount))))

    return stride(from: visible.startIndex, to: visible.endIndex, by: batchSize).map { start in
        DisplayGOP(visible[start..<min(start + batchSize, visible.endIndex)], averageDuration: averageDuration)
    }
}
