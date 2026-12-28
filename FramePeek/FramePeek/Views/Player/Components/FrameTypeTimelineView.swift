import SwiftUI
import FramePeekCore

/// One bar per frame: tall for I, medium for P, short for B, and gray when the type is not known
struct FrameTypeStrip: View {
    let types: [FrameType]

    var body: some View {
        Canvas { context, size in
            let perColumn = max(1, Int((CGFloat(types.count) * 2 / size.width).rounded(.up)))
            let step = size.width / CGFloat(max(types.count, 1)) * CGFloat(perColumn)
            let gap: CGFloat = step >= 3 ? 1 : 0
            for (column, start) in stride(from: 0, to: types.count, by: perColumn).enumerated() {
                // Long groups share columns: tallest first, so that every type in a column shows
                let shared = Set(types[start..<min(start + perColumn, types.count)]).sorted { $0.barHeight > $1.barHeight }
                for type in shared {
                    let height = size.height * type.barHeight
                    let bar = CGRect(x: CGFloat(column) * step, y: size.height - height, width: step - gap, height: height)
                    context.fill(Path(bar), with: .color(type.color))
                }
            }
        }
    }
}

extension FrameType {
    var color: Color {
        switch self {
        case .i: DesignSystem.Colors.FrameType.i
        case .p: DesignSystem.Colors.FrameType.p
        case .b: DesignSystem.Colors.FrameType.b
        case .unknown: DesignSystem.Colors.FrameType.unknown
        }
    }

    fileprivate var barHeight: CGFloat {
        switch self {
        case .i: 1
        case .p: 0.65
        case .b: 0.4
        case .unknown: 0.3
        }
    }
}

/// The group of pictures that is playing: its number, the current frame's type and all of its frames
struct CurrentGOPView: View {
    let viewModel: FramePeekViewModel
    let index: Int
    let segment: GOPSegment
    let count: Int
    let time: Double
    @State private var loaded: (index: Int, frames: [FrameInfo])?

    private var frames: [FrameInfo]? { loaded?.index == index ? loaded?.frames : nil }
    private var types: [FrameType] {
        frames?.map(\.type) ?? [.i] + Array(repeating: .unknown, count: max(0, segment.frameCount - 1))
    }
    private var knowsTypes: Bool { !types.dropFirst().contains(.unknown) }
    private var isLoading: Bool { frames == nil }
    private var currentFrame: Int {
        guard let frames else { return Int((time - segment.startTime) / max(segment.duration, 0.001) * Double(segment.frameCount)) }
        return max(0, lowerBound(in: frames, targetTime: time + 0.001, timeKeyPath: \.time) - 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            HStack(spacing: DesignSystem.Spacing.sm) {
                Text("GOP").font(.caption2).foregroundStyle(.secondary)
                Text("\(index + 1)/\(count)").font(.caption).monospacedDigit()
                if knowsTypes, types.indices.contains(currentFrame) {
                    FrameTypeBadge(frameType: types[currentFrame])
                } else {
                    FrameTypeBadge(frameType: .i).hidden()
                }
            }
            wholeGroup
        }
        .task(id: index) {
            let current = await viewModel.frames(ofGOPAt: index)
            guard !Task.isCancelled else { return }
            loaded = (index, current)
            _ = await viewModel.frames(ofGOPAt: index + 1)
        }
    }

    private var wholeGroup: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            FrameTypeStrip(types: types)
                .frame(width: 132, height: 16)
                .overlay(alignment: .leading) {
                    let step = 132 / CGFloat(max(types.count, 1))
                    Capsule().fill(.white).frame(width: 2, height: 22)
                        .shadow(color: .black.opacity(0.5), radius: 1)
                        .offset(x: (CGFloat(currentFrame) + 0.5) * step - 1)
                }
                .padding(.vertical, 3)
            FrameTypeLegend(knowsTypes: knowsTypes || isLoading)
        }
    }
}

struct FrameTypeLegend: View {
    let knowsTypes: Bool

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            if knowsTypes {
                ForEach([FrameType.i, .p, .b], id: \.self) { item($0, $0.rawValue) }
            } else {
                item(.i, String(localized: "Keyframe"))
                item(.unknown, String(localized: "Type unknown"))
            }
        }
    }

    private func item(_ type: FrameType, _ label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(type.color).frame(width: 6, height: 6)
            Text(label).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
        }
    }
}
