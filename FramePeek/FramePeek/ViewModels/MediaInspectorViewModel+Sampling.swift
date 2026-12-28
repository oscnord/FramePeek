import Foundation
import FramePeekCore

extension FramePeekViewModel {
    func startFrameAnalysis(frameIndex: Task<VideoFrameIndex, Never>) {
        let maxSamples = max(maxPointsTarget, 2)

        framesTask = Task.detached(priority: .userInitiated) { [weak self] in
            let index = await frameIndex.value
            let frames = index.frames
            let keyframeTimes = frames.filter(\.isKeyframe).map(\.pts)
            let intervals = FrameIntervals(sortedTimes: frames.map(\.pts))
            let allSamples = aggregateBitrate(of: frames, mode: .second)
            let stats = BitrateStats(samples: allSamples, average: averageBitrate(of: frames))
            let displaySamples = downsampleWithPeakPreservation(samples: allSamples, targetCount: maxSamples)

            await MainActor.run { [weak self] in
                // A newer file may have started loading; don't overwrite its state
                guard let self, !Task.isCancelled else { return }
                self.samples = displaySamples
                self.bitrateStats = allSamples.isEmpty ? nil : stats
                self.effectiveFPS = intervals.map { 1.0 / $0.average }
                self.minInterval = intervals?.min
                self.maxInterval = intervals?.max
                self.videoProblem = index.problem
                self.keyframeTimes = keyframeTimes
                self.readableSeconds = presentationEnd(of: frames)
                self.isAnalyzing = false
                self.showBitrateRangeInInfo()
            }
        }
    }

    /// Called when either the file info or the bitrate finishes, whichever is last
    func showBitrateRangeInInfo() {
        guard let bitrateStats else { return }
        extendedInfo?.maxBitrate = String(format: "%.0f kb/s", bitrateStats.max / 1000)
        extendedInfo?.minBitrate = String(format: "%.0f kb/s", bitrateStats.min / 1000)
    }
}
