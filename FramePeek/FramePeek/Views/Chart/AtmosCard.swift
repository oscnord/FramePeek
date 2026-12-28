import SwiftUI
import FramePeekCore

/// Where the sounds of a Dolby Atmos track are in the room, and when they are above the listener
struct AtmosCard: View {
    let viewModel: FramePeekViewModel

    /// Stays where the pointer left, so that the room can be turned without losing the moment
    @State private var moment = 0.0
    @State private var angle = ViewAngle.corner

    private var objects: AtmosObjects? { viewModel.measurement?.atmos }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            HStack {
                AudioCardHeader(title: "Dolby Atmos", viewModel: viewModel) {
                    InfoButton {
                        InfoText(title: "Dolby Atmos") {
                            InfoTopic("Position", "Where the mix places each object, not how loud it is. A ring at the front left is the left channel or unused objects: the file doesn't tell them apart.")
                        }
                    }
                }
                viewPicker
            }
            AtmosRoomAtMoment(objects: objects ?? AtmosObjects(), viewModel: viewModel, moment: moment, angle: $angle)
                .overlay(alignment: .topTrailing) { legend }
                .chartMessage(objects == nil && !viewModel.isMeasuringAudio ? "The object positions could not be read" : nil)
            Text("Objects")
                .font(.caption)
                .foregroundStyle(.secondary)
            AudioPlot(viewModel: viewModel, height: 90, marks: laneMarks, hasGrid: false) {
                AtmosLanes(objects: objects ?? AtmosObjects(), domain: viewModel.audioTimeDomain, end: viewModel.durationSeconds)
            }
        }
        .padding(DesignSystem.Padding.lg)
        .card()
        .padding(.horizontal, DesignSystem.Padding.lg)
        .onChange(of: objects?.moves.count, initial: true) { moment = objects?.busiestMoment ?? 0 }
        .onChange(of: viewModel.hoveredTimestamp) { _, time in if let time { moment = time } }
    }

    private var laneMarks: [AudioPlotMark] {
        guard let count = objects?.moves.count, count > 1 else { return [] }
        return [AudioPlotMark(label: "1", position: 1), AudioPlotMark(label: "\(count)", position: 0)]
    }

    private var viewPicker: some View {
        Picker("View", selection: $angle.animation(.snappy)) {
            Text("3D").tag(ViewAngle.corner)
            Text("Top").tag(ViewAngle.top)
            Text("Back").tag(ViewAngle.back)
            Text("Side").tag(ViewAngle.side)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .fixedSize()
    }

    private var legend: some View {
        HStack(spacing: DesignSystem.Spacing.md) {
            Label { Text("Around you") } icon: { Circle().fill(Color.atmosAround).frame(width: 7, height: 7) }
            Label { Text("Above you") } icon: { Circle().fill(Color.atmosAbove).frame(width: 7, height: 7) }
        }
        .labelStyle(CompactLabel())
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

private struct CompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title }
    }
}

private extension Color {
    static let atmosAround = DesignSystem.Colors.Chart.primary
    static let atmosAbove = Color.orange

    static func atmos(_ position: AtmosObjects.Position) -> Color {
        position.isAbove ? atmosAbove : atmosAround
    }
}

private extension AtmosObjects.Position {
    /// Nearer to the ceiling than to the ears
    var isAbove: Bool { z >= 0.5 }
}

private extension AtmosObjects {
    /// When the most objects are above the listener
    var busiestMoment: Double {
        var changes: [(time: Double, change: Int)] = []
        for moves in moves {
            var wasAbove = false
            for move in moves where (move.position?.isAbove ?? false) != wasAbove {
                wasAbove.toggle()
                changes.append((move.time, wasAbove ? 1 : -1))
            }
        }
        var above = 0, most = 0, moment = 0.0
        for change in changes.sorted(by: { $0.time < $1.time }) {
            above += change.change
            guard above > most else { continue }
            (most, moment) = (above, change.time)
        }
        return moment
    }
}

/// Reads the position in the player, which changes on every tick, so it's a view of its own
private struct AtmosRoomAtMoment: View {
    let objects: AtmosObjects
    let viewModel: FramePeekViewModel
    let moment: Double
    @Binding var angle: ViewAngle

    private var time: Double {
        let player = PlayerViewModelManager.shared
        guard viewModel.hoveredTimestamp == nil, player.activeViewModel === viewModel, player.currentPlaybackTime != nil else { return moment }
        return player.precisePlaybackTime
    }

    var body: some View {
        let positions = objects.moves.indices.compactMap { objects.position(of: $0, at: time) }
        let above = positions.count(where: \.isAbove)
        AtmosRoom(objects: objects, time: time, angle: $angle)
            .frame(height: 280)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: formatClock(time)).font(.title3.weight(.semibold)).monospacedDigit()
                    Text("\(above) of \(positions.count) objects above you").font(.caption).foregroundStyle(.secondary)
                }
                .opacity(positions.isEmpty ? 0 : 1)
            }
    }
}

/// Where the room is seen from
private struct ViewAngle: Hashable {
    var turn: Double
    var tilt: Double

    static let corner = ViewAngle(turn: -0.45, tilt: 0.42)
    static let top = ViewAngle(turn: 0, tilt: .pi / 2)
    static let back = ViewAngle(turn: 0, tilt: 0)
    static let side = ViewAngle(turn: .pi / 2, tilt: 0)

    func dragged(by distance: CGSize) -> ViewAngle {
        ViewAngle(turn: turn + distance.width / 200, tilt: min(max(tilt + distance.height / 200, 0), .pi / 2))
    }
}

/// Drag to turn it
private struct AtmosRoom: View {
    let objects: AtmosObjects
    let time: Double

    @Binding var angle: ViewAngle
    @GestureState private var drag = CGSize.zero

    var body: some View {
        let shown = angle.dragged(by: drag)
        AtmosScene(objects: objects, time: time, turn: shown.turn, tilt: shown.tilt)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .updating($drag) { value, drag, _ in drag = value.translation }
                    .onEnded { angle = angle.dragged(by: $0.translation) }
            )
            .help("Drag to turn the room")
            .accessibilityHidden(true)
    }
}

private struct AtmosScene: View, Animatable {
    let objects: AtmosObjects
    let time: Double
    var turn: Double
    var tilt: Double

    private static let trailSeconds = 4.0

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(turn, tilt) }
        set { (turn, tilt) = (newValue.first, newValue.second) }
    }

    var body: some View {
        Canvas { context, size in
            let camera = Camera(size: size, turn: turn, tilt: tilt)
            drawRoom(in: context, camera: camera)
            drawTrails(in: context, camera: camera)
            drawObjects(in: context, camera: camera)
        }
    }

    private func drawRoom(in context: GraphicsContext, camera: Camera) {
        let edge = GraphicsContext.Shading.color(.primary.opacity(0.18))
        func corners(_ z: Float) -> [AtmosObjects.Position] { [[0, 0, z], [1, 0, z], [1, 1, z], [0, 1, z]] }
        context.fill(camera.polygon(corners(0)), with: .color(.primary.opacity(0.05)))
        for step in [Float(0.25), 0.5, 0.75] {
            context.stroke(camera.line([step, 0, 0], [step, 1, 0]), with: .color(.primary.opacity(0.07)))
            context.stroke(camera.line([0, step, 0], [1, step, 0]), with: .color(.primary.opacity(0.07)))
        }
        context.stroke(camera.polygon(corners(0)), with: edge)
        context.stroke(camera.polygon(corners(1)), with: edge)
        for (low, high) in zip(corners(0), corners(1)) { context.stroke(camera.line(low, high), with: edge) }

        let screen = camera.polygon([[0.15, 0, 0.12], [0.85, 0, 0.12], [0.85, 0, 0.85], [0.15, 0, 0.85]])
        context.fill(screen, with: .color(.primary.opacity(0.08)))
        if screen.boundingRect.width > 60 {
            context.draw(Text("Screen").font(.caption2).foregroundStyle(.secondary), at: camera.point([0.5, 0, 0.48]))
        }

        let listener = camera.point([0.5, 0.5, 0])
        context.draw(Text(Image(systemName: "person.fill")).font(.callout).foregroundStyle(.secondary), at: listener)
    }

    private func drawTrails(in context: GraphicsContext, camera: Camera) {
        for object in objects.moves.indices {
            var last = objects.position(of: object, at: time)
            for step in 1...40 {
                let age = Double(step) / 40
                let position = objects.position(of: object, at: time - age * Self.trailSeconds)
                defer { last = position }
                // A jump is another sound in the same object, not a movement
                guard let position, let last, position != last, distance(position, last) < 0.3 else { continue }
                context.stroke(camera.line(position, last), with: .color(.atmos(position).opacity(0.6 * (1 - age))), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
    }

    private func drawObjects(in context: GraphicsContext, camera: Camera) {
        let positions = objects.moves.indices.compactMap { objects.position(of: $0, at: time) }
        let groups = Dictionary(grouping: positions) { $0 }.sorted { camera.depth($0.key) > camera.depth($1.key) }
        for (position, members) in groups {
            let point = camera.point(position), color = Color.atmos(position)
            if position.z > 0.05 {
                context.stroke(camera.line(position, [position.x, position.y, 0]), with: .color(color.opacity(0.4)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            let radius = 5 * camera.scale(at: position)
            let dot = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
            // The left channel or objects that nobody uses: the file doesn't tell them apart
            guard position != .zero else {
                context.stroke(dot, with: .color(color), lineWidth: 1.5)
                continue
            }
            context.fill(dot, with: .color(color))
            guard members.count > 1 else { continue }
            context.draw(Text(verbatim: "\(members.count)").font(.caption2).foregroundStyle(.secondary), at: CGPoint(x: point.x + radius + 3, y: point.y), anchor: .leading)
        }
    }
}

private func distance(_ a: AtmosObjects.Position, _ b: AtmosObjects.Position) -> Float {
    let step = a - b
    return (step * step).sum().squareRoot()
}

/// Places points of the room in the picture
private struct Camera {
    let size: CGSize
    let turn: Double
    let tilt: Double

    /// To the right, up, and away from the viewer
    private func place(_ p: AtmosObjects.Position) -> SIMD3<Double> {
        let x = Double(p.x) - 0.5, back = (Double(p.y) - 0.5) * 1.15, z = Double(p.z) * 0.5 - 0.2
        let right = x * cos(turn) - back * sin(turn)
        let near = x * sin(turn) + back * cos(turn)
        return [right, z * cos(tilt) - near * sin(tilt), -near * cos(tilt) - z * sin(tilt)]
    }

    func scale(at p: AtmosObjects.Position) -> Double { 3 / (3 + place(p).z) }
    func depth(_ p: AtmosObjects.Position) -> Double { place(p).z }

    func point(_ p: AtmosObjects.Position) -> CGPoint {
        let placed = place(p), zoom = min(size.width / 1.8, size.height / 1.45) * scale(at: p)
        return CGPoint(x: size.width / 2 + placed.x * zoom, y: size.height / 2 - placed.y * zoom)
    }

    func line(_ a: AtmosObjects.Position, _ b: AtmosObjects.Position) -> Path {
        Path { $0.move(to: point(a)); $0.addLine(to: point(b)) }
    }

    func polygon(_ corners: [AtmosObjects.Position]) -> Path {
        Path { $0.addLines(corners.map(point)); $0.closeSubpath() }
    }
}

/// One row for each object, in the color of its height. Empty where it is off or rests at the front left, where unused objects are
private struct AtmosLanes: View {
    let objects: AtmosObjects
    let domain: ClosedRange<Double>
    let end: Double

    var body: some View {
        Canvas { context, size in
            let widthOfSecond = size.width / (domain.upperBound - domain.lowerBound)
            let laneHeight = size.height / CGFloat(max(objects.moves.count, 1))
            for (object, moves) in objects.moves.enumerated() {
                for stay in stays(of: moves, until: end) where stay.end > domain.lowerBound && stay.start < domain.upperBound {
                    let lane = CGRect(
                        x: (stay.start - domain.lowerBound) * widthOfSecond, y: CGFloat(object) * laneHeight + 1,
                        width: max((stay.end - stay.start) * widthOfSecond, 0.5), height: laneHeight - 2
                    )
                    context.fill(Path(lane), with: .color(stay.isAbove ? .atmosAbove : .atmosAround.opacity(0.45)))
                }
            }
        }
        .background(DesignSystem.Colors.Chart.background)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.small, style: .continuous))
        .accessibilityHidden(true)
    }
}

private struct Stay {
    let start: Double
    var end: Double
    let isAbove: Bool
}

/// Joins the moves between which an object stays above or around the listener
private func stays(of moves: [AtmosObjects.Move], until end: Double) -> [Stay] {
    var stays: [Stay] = []
    for (index, move) in moves.enumerated() {
        guard let position = move.position, position != .zero else { continue }
        let moveEnd = index + 1 < moves.count ? moves[index + 1].time : end
        if let last = stays.last, last.end == move.time, last.isAbove == position.isAbove {
            stays[stays.count - 1].end = moveEnd
        } else {
            stays.append(Stay(start: move.time, end: moveEnd, isAbove: position.isAbove))
        }
    }
    return stays
}
