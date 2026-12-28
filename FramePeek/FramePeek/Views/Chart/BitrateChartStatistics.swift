import Foundation
import FramePeekCore

struct BitrateChartStatistics {
    let samples: [BitrateSample]

    let maxBitrateKbps: Double
    let avgBitrateKbps: Double
    let stdDevKbps: Double

    init(samples: [BitrateSample], stats: BitrateStats?) {
        self.samples = samples
        maxBitrateKbps = (stats?.max ?? 1000) / 1000
        avgBitrateKbps = (stats?.average ?? 0) / 1000
        stdDevKbps = (stats?.stdDev ?? 0) / 1000
    }

    var maxTime: Double {
        samples.map(\.time).max() ?? 0
    }

    var headerPeakText: String {
        if samples.isEmpty { return "—" }
        return "\(maxBitrateKbps.formatted(.number.precision(.fractionLength(0)))) kb/s"
    }

    var headerDurationText: String {
        if samples.isEmpty { return "—" }
        return "\(maxTime.formatted(.number.precision(.fractionLength(0)))) s"
    }

    var headerAvgText: String {
        if samples.isEmpty { return "—" }
        return "\(avgBitrateKbps.formatted(.number.precision(.fractionLength(0)))) kb/s"
    }

    var headerStdDevText: String {
        if samples.isEmpty { return "—" }
        return "±\(stdDevKbps.formatted(.number.precision(.fractionLength(0))))"
    }

    func niceStep(forMax max: Double, targetTicks: Int) -> Double {
        guard max > 0, targetTicks > 0 else { return 1 }
        let rough = max / Double(targetTicks)
        let magnitude = pow(10.0, floor(log10(rough)))
        let residual = rough / magnitude

        let nice: Double
        if residual < 1.5 { nice = 1 } else if residual < 3 { nice = 2 } else if residual < 7 { nice = 5 } else { nice = 10 }

        return nice * magnitude
    }
}
