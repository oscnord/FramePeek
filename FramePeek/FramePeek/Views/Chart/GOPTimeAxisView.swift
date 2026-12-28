import SwiftUI
import FramePeekCore

struct GOPTimeAxisView: View, Equatable {
    let domainStart: Double
    let domainEnd: Double

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let domainDuration = max(0.001, domainEnd - domainStart)

            Canvas { context, size in
                // Axis line
                var linePath = Path()
                linePath.move(to: CGPoint(x: 0, y: 0))
                linePath.addLine(to: CGPoint(x: size.width, y: 0))
                context.stroke(linePath, with: .color(DesignSystem.Colors.Chart.axisTick), lineWidth: 1)

                // Time labels
                let tickCount = 5
                for i in 0...tickCount {
                    let ratio = Double(i) / Double(tickCount)
                    let time = domainStart + ratio * domainDuration
                    let x = CGFloat(ratio) * width

                    // Tick mark
                    var tickPath = Path()
                    tickPath.move(to: CGPoint(x: x, y: 0))
                    tickPath.addLine(to: CGPoint(x: x, y: 4))
                    context.stroke(tickPath, with: .color(DesignSystem.Colors.Chart.axisTick), lineWidth: 1)

                    // Label
                    let text = formatClock(time)
                    let textX: CGFloat
                    if i == 0 {
                        textX = 0
                    } else if i == tickCount {
                        textX = x - 40
                    } else {
                        textX = x - 20
                    }

                    context.draw(
                        Text(text).font(.system(size: 10, design: .monospaced)).foregroundStyle(DesignSystem.Colors.Chart.axisLabel),
                        at: CGPoint(x: textX + 20, y: 14)
                    )
                }
            }
        }
    }
}
