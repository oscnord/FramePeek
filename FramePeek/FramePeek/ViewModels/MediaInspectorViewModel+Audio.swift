import AVFoundation
import FramePeekCore

/// The track that loudness is measured for and that the cache holds the waveform of
private let mainTrackIndex = 1

extension FramePeekViewModel {
    /// Draws the open waveforms and measures the loudness of the main track, which is read once for both
    func startAudioAnalysis() {
        isAnalyzingLoudness = true
        loudnessTask = extractWaveform(trackIndex: mainTrackIndex, measuringLoudness: true)
        extractExpandedWaveforms()
    }

    func refreshWaveforms() {
        waveformTasks.values.forEach { $0.cancel() }
        waveformTasks.removeAll()
        waveformData.removeAll()
        extractExpandedWaveforms(ignoringCache: true)
    }

    private func extractExpandedWaveforms(ignoringCache: Bool = false) {
        for trackIndex in expandedWaveformTracks.sorted() {
            extractWaveform(trackIndex: trackIndex, ignoringCache: ignoringCache)
        }
    }

    /// Does nothing when the track's waveform is already there or on its way
    /// - Parameter trackIndex: counted from 1, like `AudioTrackInfo.index`
    @discardableResult
    func extractWaveform(trackIndex: Int, ignoringCache: Bool = false, measuringLoudness: Bool = false) -> Task<Void, Never>? {
        guard waveformData[trackIndex] == nil, waveformTasks[trackIndex] == nil, let url = currentVideoURL else { return nil }
        let duration = durationSeconds
        let usesCache = trackIndex == mainTrackIndex
        waveformLoadedFromCache = false
        isExtractingWaveforms = true

        let task = Task.detached(priority: .userInitiated) { [weak self] in
            let cached = usesCache && !ignoringCache ? await CacheManager.shared.loadWaveformCache(for: url)?.samples : nil
            if let cached {
                await self?.showWaveform(cached, trackIndex: trackIndex, isFromCache: true)
                await self?.finishWaveform(trackIndex: trackIndex)
            }
            guard cached == nil || measuringLoudness else { return }

            let asset = AVAssetLoader.asset(at: url)
            var samples: [WaveformSample] = []
            var isComplete = false
            if let track = await AVAssetLoader.tracks(of: asset, mediaType: .audio).dropFirst(trackIndex - 1).first {
                let updates = analyzeAudio(
                    asset: asset,
                    track: track,
                    waveform: cached == nil ? (duration, 2000) : nil,
                    measuringLoudness: measuringLoudness
                )
                for await update in updates {
                    samples += update.waveform
                    isComplete = update.isFinished
                    if cached == nil { await self?.showWaveform(samples, trackIndex: trackIndex, isFromCache: false) }
                    if measuringLoudness { await self?.showLoudness(update) }
                }
            }
            if cached == nil { await self?.finishWaveform(trackIndex: trackIndex) }
            if measuringLoudness { await self?.finishLoudness() }

            if usesCache, cached == nil, isComplete {
                await CacheManager.shared.saveWaveformCache(for: url, samples: samples)
            }
        }
        waveformTasks[trackIndex] = task
        return task
    }

    // Refreshing cancels a task and starts another, which owns the state from then on

    private func showWaveform(_ samples: [WaveformSample], trackIndex: Int, isFromCache: Bool) {
        guard !Task.isCancelled else { return }
        waveformData[trackIndex] = samples
        waveformLoadedFromCache = isFromCache
    }

    private func finishWaveform(trackIndex: Int) {
        guard !Task.isCancelled else { return }
        waveformTasks[trackIndex] = nil
        isExtractingWaveforms = !waveformTasks.isEmpty
    }

    private func showLoudness(_ update: AudioUpdate) {
        guard !Task.isCancelled else { return }
        shortTermLoudness += update.shortTermLoudness
        if let result = update.loudness { loudnessResult = result }
    }

    private func finishLoudness() {
        guard !Task.isCancelled else { return }
        isAnalyzingLoudness = false
        loudnessTask = nil
    }
}
