import Charts
import SwiftUI
import FramePeekCore

/// Marks under a chart that runs over `duration` seconds of video
@AxisContentBuilder func timeAxisMarks(duration: Double) -> some AxisContent {
    AxisMarks(position: .bottom, values: .stride(by: timeAxisStep(for: duration))) { value in
        AxisGridLine().foregroundStyle(DesignSystem.Colors.Chart.grid)
        AxisTick().foregroundStyle(DesignSystem.Colors.Chart.axisTick)
        AxisValueLabel {
            if let time = value.as(Double.self) {
                Text(formatAxisTime(time)).foregroundStyle(DesignSystem.Colors.Chart.axisLabel)
            }
        }
    }
}
