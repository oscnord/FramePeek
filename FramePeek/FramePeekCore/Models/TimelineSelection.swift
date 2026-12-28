import Foundation

/// Places the times of a video on a track
public struct TimelineScale: Equatable, Sendable {
    private static let inset = 10.0

    public let duration: Double
    public let width: Double

    public init(duration: Double, width: Double) {
        self.duration = duration
        self.width = width
    }

    private var usableWidth: Double { max(1, width - 2 * Self.inset) }

    public func x(_ time: Double) -> Double {
        Self.inset + time / duration * usableWidth
    }

    public func time(at x: Double) -> Double {
        min(max((x - Self.inset) / usableWidth, 0), 1) * duration
    }

    /// Times with a label, leaving room for the one at the end
    public var labels: [Double] {
        stride(from: 0, to: duration, by: timeAxisStep(for: duration))
            .filter { x(duration) - x($0) >= 40 }
    }

    /// Whether the range shows less than the whole video
    public func isZoomed(_ range: ClosedRange<Double>) -> Bool {
        let tolerance = max(0.1, duration * 0.001)
        return range.lowerBound > tolerance || range.upperBound < duration - tolerance
    }
}

/// A drag on the timeline: selects a new range, or moves or resizes the selected one
public struct TimelineDrag: Equatable, Sendable {
    private enum Action: Equatable {
        case select
        case move(ClosedRange<Double>)
        case moveStart(ClosedRange<Double>)
        case moveEnd(ClosedRange<Double>)
    }

    private let action: Action
    private let origin: Double

    public init(at x: Double, selection: ClosedRange<Double>?, scale: TimelineScale) {
        origin = scale.time(at: x)
        action = selection.map { Self.action(at: x, selection: $0, scale: scale) } ?? .select
    }

    private static func action(at x: Double, selection: ClosedRange<Double>, scale: TimelineScale) -> Action {
        let start = scale.x(selection.lowerBound), end = scale.x(selection.upperBound)
        if min(abs(x - start), abs(x - end)) <= 6 {
            return abs(x - start) < abs(x - end) ? .moveStart(selection) : .moveEnd(selection)
        }
        return (start...end).contains(x) ? .move(selection) : .select
    }

    public var isResize: Bool {
        switch action {
        case .moveStart, .moveEnd: true
        case .select, .move: false
        }
    }

    /// The range that the drag gives at `x`, or nil while it is too short to select
    public func range(at x: Double, scale: TimelineScale) -> ClosedRange<Double>? {
        let time = scale.time(at: x)
        let shortest = scale.duration * 0.01
        switch action {
        case .select:
            guard abs(time - origin) > shortest else { return nil }
            return min(time, origin)...max(time, origin)
        case .move(let range):
            let length = range.upperBound - range.lowerBound
            let start = min(max(range.lowerBound + time - origin, 0), scale.duration - length)
            return start...(start + length)
        case .moveStart(let range):
            return min(max(range.lowerBound + time - origin, 0), range.upperBound - shortest)...range.upperBound
        case .moveEnd(let range):
            return range.lowerBound...max(min(range.upperBound + time - origin, scale.duration), range.lowerBound + shortest)
        }
    }
}
