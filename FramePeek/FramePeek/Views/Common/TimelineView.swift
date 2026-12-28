import SwiftUI
import FramePeekCore

/// Overview of the whole video. Dragging on it selects the part that the charts show.
struct TimelineView: View {
    let duration: Double
    @Binding var visibleTimeRange: ClosedRange<Double>?
    var frameRate: Double?
    @Binding var isVisible: Bool

    /// Range under the pointer while selecting or moving. The charts follow when the mouse is let go.
    @State private var draggedRange: ClosedRange<Double>?

    private var selection: ClosedRange<Double>? {
        guard let range = draggedRange ?? visibleTimeRange else { return nil }
        return TimelineScale(duration: duration, width: 0).isZoomed(range) ? range : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            header
                .padding(.horizontal, DesignSystem.Padding.lg)
                .padding(.top, DesignSystem.Padding.lg)

            GeometryReader { geometry in
                TimelineTrack(
                    scale: TimelineScale(duration: duration, width: geometry.size.width),
                    frameRate: frameRate,
                    selection: selection,
                    visibleTimeRange: $visibleTimeRange,
                    draggedRange: $draggedRange
                )
            }
            .frame(height: 32)
            .padding(.leading, DesignSystem.Padding.lg)
            .padding(.trailing, DesignSystem.Padding.xl)
            .padding(.bottom, DesignSystem.Padding.lg)
        }
        .liquidGlassBackground(in: .rect(cornerRadius: DesignSystem.CornerRadius.xlarge))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.xlarge, style: .continuous)
                .strokeBorder(.separator.opacity(0.35), lineWidth: DesignSystem.Borders.thin)
        )
        .shadow(color: .black.opacity(0.1), radius: 10, y: 2)
        .accessibilityLabel(String(localized: "Timeline zoom control"))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            HStack(spacing: DesignSystem.Spacing.xs) {
                Image(systemName: "timeline.selection")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Timeline")
                    .font(.sectionTitle)
                Text("(affects all charts)")
                    .font(.caption2)
                    .foregroundStyle(DesignSystem.Colors.Semantic.tertiary)
            }

            Spacer()

            if let selection {
                Text("\(formatTimeForChart(selection.lowerBound, frameRate: frameRate)) – \(formatTimeForChart(selection.upperBound, frameRate: frameRate))")
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                ResetButton {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { visibleTimeRange = nil }
                }
            }

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { isVisible = false }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(minWidth: 24, minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.horizontal, DesignSystem.Padding.md)
            .padding(.vertical, DesignSystem.Padding.sm)
            .help("Hide Timeline")
        }
    }
}

private struct ResetButton: View {
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 9, weight: .semibold))
                Text("Reset")
                    .font(.system(size: 8, weight: .medium))
            }
            .foregroundStyle(isHovering ? .white : DesignSystem.Colors.Chart.primary)
            .padding(.horizontal, DesignSystem.Padding.sm)
            .padding(.vertical, 3)
            .background {
                RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small, style: .continuous)
                    .fill(DesignSystem.Colors.Chart.primary.opacity(isHovering ? 1 : 0.12))
                    .strokeBorder(DesignSystem.Colors.Chart.primary.opacity(0.25), lineWidth: DesignSystem.Borders.thin)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onHover { isHovering = $0 }
        .help("Reset Timeline")
    }
}

private struct TimelineTrack: View {
    let scale: TimelineScale
    let frameRate: Double?
    let selection: ClosedRange<Double>?
    @Binding var visibleTimeRange: ClosedRange<Double>?
    @Binding var draggedRange: ClosedRange<Double>?

    @State private var drag: TimelineDrag?
    @GestureState private var isDragging = false

    private static let centre = 6.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear

            Rectangle()
                .fill(Color.secondary.opacity(0.08))
                .frame(height: 2)
                .position(x: scale.width / 2, y: Self.centre)

            if scale.duration > 0 {
                ForEach(scale.labels, id: \.self) { mark(at: $0, label: formatAxisTime($0)) }
                mark(at: scale.duration, label: formatAxisTime(scale.duration.rounded()))
                TimelinePlayhead(scale: scale)
            }

            if let selection {
                selectionBox(selection)
                handle(at: selection.lowerBound)
                handle(at: selection.upperBound)
            }
        }
        .contentShape(Rectangle())
        .gesture(dragGesture)
        .onChange(of: isDragging) {
            if !isDragging { cancelDrag() }
        }
    }

    @ViewBuilder
    private func mark(at time: Double, label: String) -> some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.3))
            .frame(width: DesignSystem.Borders.thin, height: 10)
            .position(x: scale.x(time), y: Self.centre)
        Text(label)
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(Color.secondary.opacity(0.7))
            .fixedSize()
            .position(x: scale.x(time), y: 20)
    }

    private func selectionBox(_ range: ClosedRange<Double>) -> some View {
        let start = scale.x(range.lowerBound), width = scale.x(range.upperBound) - start
        return Rectangle()
            .fill(DesignSystem.Colors.Chart.primary.opacity(0.2))
            .strokeBorder(DesignSystem.Colors.Chart.primary.opacity(0.6), lineWidth: DesignSystem.Borders.medium)
            .overlay {
                if width > 110 {
                    HStack {
                        boundary(range.lowerBound)
                        Spacer()
                        boundary(range.upperBound)
                    }
                    .padding(.horizontal, 3)
                }
            }
            .frame(width: width, height: 10)
            .position(x: start + width / 2, y: Self.centre)
    }

    private func boundary(_ time: Double) -> some View {
        Text(formatTimeForChart(time, frameRate: frameRate))
            .font(.system(size: 7, weight: .semibold))
            .foregroundStyle(.white)
            .fixedSize()
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
            .background(DesignSystem.Colors.Chart.primary.opacity(0.95), in: .rect(cornerRadius: 2))
    }

    private func handle(at time: Double) -> some View {
        Rectangle()
            .fill(DesignSystem.Colors.Chart.secondary)
            .frame(width: 2, height: 14)
            .padding(.horizontal, 5)
            .contentShape(Rectangle())
            .pointerStyle(.columnResize)
            .position(x: scale.x(time), y: Self.centre)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { value in
                guard scale.duration > 0 else { return }
                let drag = drag ?? TimelineDrag(at: value.startLocation.x, selection: selection, scale: scale)
                self.drag = drag
                show(drag.range(at: value.location.x, scale: scale), live: drag.isResize)
            }
            .onEnded { _ in
                // A tap gesture never sees its clicks next to a drag that starts at once
                if NSApp.currentEvent?.clickCount == 2 {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { visibleTimeRange = nil }
                } else if let draggedRange {
                    visibleTimeRange = draggedRange
                }
                cancelDrag()
            }
    }

    private func cancelDrag() {
        draggedRange = nil
        drag = nil
    }

    /// The charts follow a resize as it happens, other drags when they end
    private func show(_ range: ClosedRange<Double>?, live: Bool) {
        if live {
            visibleTimeRange = range
        } else {
            draggedRange = range
        }
    }
}

private struct TimelinePlayhead: View {
    let scale: TimelineScale

    var body: some View {
        if let time = PlayerViewModelManager.shared.currentPlaybackTime, (0...scale.duration).contains(time) {
            Rectangle()
                .fill(.blue.opacity(0.9))
                .frame(width: 3, height: 10)
                .position(x: scale.x(time), y: 6)
        }
    }
}
