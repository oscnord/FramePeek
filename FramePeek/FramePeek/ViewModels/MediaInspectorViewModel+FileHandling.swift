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
        let assetForInfo = AVURLAsset(url: url)
        let assetForThumbnails = AVURLAsset(url: url)
        let assetForFrames = AVURLAsset(url: url)

        fileAccess = FileAccess(url)
        currentVideoURL = url
        isAnalyzing = true

        // Start all tasks in parallel with detached tasks for true background processing
        infoTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            let info = await getExtendedInfo(url: url, asset: assetForInfo)
            let duration = info.durationSeconds ?? 0
            await MainActor.run {
                guard !Task.isCancelled else { return }
                self.extendedInfo = info
                self.durationSeconds = duration
                self.showBitrateRangeInInfo()

                if !info.audioTracks.isEmpty {
                    self.expandedWaveformTracks = Set(info.audioTracks.prefix(3).map(\.index))
                    self.startAudioAnalysis()
                    // Start sync analysis automatically when audio tracks are detected
                    self.startSyncAnalysis(audioTracks: info.audioTracks)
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
            syncTask, loudnessTask, colorAnalysisTask, containerTask
        ]
        tasks.forEach { $0?.cancel() }
        waveformTasks.values.forEach { $0.cancel() }
        frameIndexTask?.cancel()
        isAnalyzing = false
    }
}

/// Recent files can only be read while access to them is claimed. The view model holds the claim, so
/// that the player keeps it when the main window closes.
final class FileAccess {
    private let url: URL
    private let isClaimed: Bool

    init(_ url: URL) {
        self.url = url
        isClaimed = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if isClaimed { url.stopAccessingSecurityScopedResource() }
    }
}
