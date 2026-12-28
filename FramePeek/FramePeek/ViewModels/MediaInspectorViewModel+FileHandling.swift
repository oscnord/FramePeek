import Foundation
import AVFoundation
import SwiftUI
import FramePeekCore

extension FramePeekViewModel {
    /// Call once: another file gets a view model of its own
    func load(_ url: URL) {
        loadSettingsFromUserDefaults()

        // Create separate asset instances for each reader to avoid blocking
        // AVAsset can only have one active AVAssetReader at a time
        let assetForInfo = AVAssetLoader.asset(at: url)
        let assetForThumbnails = AVAssetLoader.asset(at: url)
        let assetForFrames = AVAssetLoader.asset(at: url)

        fileAccess = FileAccess(url)
        currentVideoURL = url
        isAnalyzing = true
        if isAudioOnly { expandedWaveformTracks = [1] }

        // Start all tasks in parallel with detached tasks for true background processing
        infoTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            let info = await getExtendedInfo(url: url, asset: assetForInfo)
            await MainActor.run {
                guard !Task.isCancelled else { return }
                self.extendedInfo = info
                self.showBitrateInInfo()

                if !info.audioTracks.isEmpty {
                    self.expandedWaveformTracks = Set(info.audioTracks.prefix(3).map(\.index))
                    self.startAudioAnalysis()
                    // Start sync analysis automatically when audio tracks are detected
                    if !info.isAudioOnly { self.startSyncAnalysis(audioTracks: info.audioTracks) }
                }
            }
        }

        // Start thumbnail generation (uses evenly distributed times)
        if autoGenerateThumbnails {
            startThumbnailGeneration(asset: assetForThumbnails)
        }

        let frameIndex = Task.detached(priority: .userInitiated) {
            await loadVideoFrameIndex(of: assetForFrames)
        }
        frameIndexTask = frameIndex

        startFrameAnalysis(frameIndex: frameIndex)

        startGOPAnalysis()

        // Start container structure analysis (for MP4/MOV files)
        startContainerAnalysis(url: url)
    }

    /// Ends all work on the file, when its tab goes away
    func close() {
        let tasks = [
            infoTask, framesTask, thumbnailTask, gopTask, frameDetailPreloadTask,
            syncTask, colorAnalysisTask, containerTask
        ]
        tasks.forEach { $0?.cancel() }
        waveformTasks.values.forEach { $0.cancel() }
        measurementTasks.values.forEach { $0.cancel() }
        frameIndexTask?.cancel()
        isAnalyzing = false
    }
}
