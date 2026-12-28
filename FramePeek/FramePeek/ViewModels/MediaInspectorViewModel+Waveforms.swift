import AVFoundation
import FramePeekCore

/// The cache holds one waveform per file
private let cachedTrackIndex = 1

extension FramePeekViewModel {
    func extractExpandedWaveforms(ignoringCache: Bool = false) {
        for trackIndex in expandedWaveformTracks.sorted() {
            extractWaveform(trackIndex: trackIndex, ignoringCache: ignoringCache)
        }
    }

    /// Does nothing when the track's waveform is already there or on its way
    /// - Parameter trackIndex: counted from 1, like `AudioTrackInfo.index`
    func extractWaveform(trackIndex: Int, ignoringCache: Bool = false) {
        guard waveformData[trackIndex] == nil, waveformTasks[trackIndex] == nil, let url = currentVideoURL else { return }
        let duration = durationSeconds
        waveformLoadedFromCache = false
        isExtractingWaveforms = true

        waveformTasks[trackIndex] = Task.detached(priority: .userInitiated) { [weak self] in
            if !ignoringCache, trackIndex == cachedTrackIndex,
               let cached = await CacheManager.shared.loadWaveformCache(for: url) {
                await self?.showWaveform(cached.samples, trackIndex: trackIndex, isFromCache: true)
                await self?.finishWaveform(trackIndex: trackIndex)
                return
            }

            let asset = AVURLAsset(url: url)
            var samples: [WaveformSample] = []
            var isComplete = false
            if let track = await AVAssetLoader.tracks(of: asset, mediaType: .audio).dropFirst(trackIndex - 1).first {
                for await update in extractWaveformFast(asset: asset, audioTrack: track, durationSeconds: duration) {
                    samples += update.appendedSamples
                    isComplete = update.isFinished
                    await self?.showWaveform(samples, trackIndex: trackIndex, isFromCache: false)
                }
            }
            await self?.finishWaveform(trackIndex: trackIndex)

            if isComplete, trackIndex == cachedTrackIndex {
                await CacheManager.shared.saveWaveformCache(for: url, samples: samples)
            }
        }
    }

    func refreshWaveforms() {
        waveformTasks.values.forEach { $0.cancel() }
        waveformTasks.removeAll()
        waveformData.removeAll()
        extractExpandedWaveforms(ignoringCache: true)
    }

    private func showWaveform(_ samples: [WaveformSample], trackIndex: Int, isFromCache: Bool) {
        // A newer file may have started loading; don't overwrite its state
        guard !Task.isCancelled else { return }
        waveformData[trackIndex] = samples
        waveformLoadedFromCache = isFromCache
    }

    private func finishWaveform(trackIndex: Int) {
        guard !Task.isCancelled else { return }
        waveformTasks[trackIndex] = nil
        isExtractingWaveforms = !waveformTasks.isEmpty
    }
}
