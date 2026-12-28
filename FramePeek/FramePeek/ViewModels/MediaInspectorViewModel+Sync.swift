import AVFoundation
import Foundation
import FramePeekCore

extension FramePeekViewModel {
    /// Starts audio/video sync analysis when audio tracks are detected
    func startSyncAnalysis(audioTracks: [AudioTrackInfo]) {
        guard !audioTracks.isEmpty, let url = currentVideoURL, let frameIndex = frameIndexTask else { return }

        syncTask?.cancel()
        isAnalyzingSync = true
        syncAnalysisResult = nil
        frameTimingSamples = []

        syncTask = Task.detached(priority: .userInitiated) { [weak self] in
            let frames = await frameIndex.value.frames
            let timing = FramePeekCore.frameTimingSamples(of: frames, maxSamples: 500)
            let result = await analyzeAudioVideoSync(asset: AVURLAsset(url: url), frames: frames)

            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.frameTimingSamples = timing
                self.syncAnalysisResult = result
                self.isAnalyzingSync = false
                self.syncTask = nil
            }
        }
    }

    /// Cancels sync analysis
    func cancelSyncAnalysis() {
        syncTask?.cancel()
        syncTask = nil
        isAnalyzingSync = false
    }
}
