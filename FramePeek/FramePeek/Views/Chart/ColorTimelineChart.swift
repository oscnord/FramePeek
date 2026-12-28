import SwiftUI
import Charts
import FramePeekCore

private let maxDisplayPoints = 500

/// One colour measurement over time
struct ColorTimelineChart: View {
    struct Point: Equatable, Identifiable {
        let time: Double
        let value: Double

        var id: Double { time }
    }

    let title: LocalizedStringKey
    let points: [Point]
    let timeRange: ClosedRange<Double>
    let valueRange: ClosedRange<Double>
    let color: Color
    let label: (Double) -> String

    @State private var displayPoints: [Point] = []

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            Text(title)
                .font(.sectionTitle)

            chart
                .padding(.top, DesignSystem.Padding.sm)
                .padding(.bottom, DesignSystem.Padding.lg)
                .frame(height: 150)
        }
        .onChange(of: points, initial: true) {
            displayPoints = downsampleLTTB(points, targetCount: maxDisplayPoints, x: { $0.time }, y: { $0.value })
        }
    }

    private var chart: some View {
        Chart(displayPoints) { point in
            LineMark(x: .value("Time (s)", point.time), y: .value("Value", point.value))
                .foregroundStyle(color)
                .interpolationMethod(.linear)
                .lineStyle(StrokeStyle(lineWidth: DesignSystem.Borders.medium))

            AreaMark(x: .value("Time (s)", point.time), y: .value("Value", point.value))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.3), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.linear)
        }
        .chartYScale(domain: valueRange)
        .chartXScale(domain: timeRange)
        .chartXAxis { timeAxisMarks(duration: timeRange.upperBound - timeRange.lowerBound) }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine().foregroundStyle(DesignSystem.Colors.Chart.gridY)
                AxisTick().foregroundStyle(DesignSystem.Colors.Chart.axisTick)
                AxisValueLabel {
                    if let value = value.as(Double.self) {
                        Text(label(value))
                            .foregroundStyle(DesignSystem.Colors.Chart.axisLabel)
                    }
                }
            }
        }
        .chartPlotStyle { plot in
            plot
                .background(DesignSystem.Colors.Chart.background)
                .clipShape(RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.large, style: .continuous))
        }
    }
}
