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
            let frameRate = usualFrameRate(of: frames)
            let allSamples = aggregateBitrate(of: frames, mode: .second)
            let stats = BitrateStats(samples: allSamples, average: averageBitrate(of: frames))
            let displaySamples = downsampleWithPeakPreservation(samples: allSamples, targetCount: maxSamples)

            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.samples = displaySamples
                self.bitrateStats = allSamples.isEmpty ? nil : stats
                self.measuredFrameRate = frameRate
                self.effectiveFPS = intervals.map { 1.0 / $0.average }
                self.minInterval = intervals?.min
                self.maxInterval = intervals?.max
                self.videoProblem = index.problem
                self.keyframeTimes = keyframeTimes
                self.readableSeconds = presentationEnd(of: frames)
                self.isAnalyzing = false
                self.showBitrateInInfo()
            }
        }
    }

    /// Called when either the file info or the bitrate finishes, whichever is last
    func showBitrateInInfo() {
        guard let bitrateStats else { return }
        if extendedInfo?.trackBitrate == nil {
            let seconds = durationSeconds
            if let measuredFrameRate { extendedInfo?.correctFrameRate(measured: measuredFrameRate) }
            extendedInfo?.setVideoBitrate(bitrateStats.average, seconds: seconds)
        }
        extendedInfo?.maxBitrate = String(format: "%.0f kb/s", bitrateStats.max / 1000)
        extendedInfo?.minBitrate = String(format: "%.0f kb/s", bitrateStats.min / 1000)
    }
}
