import AVFoundation
import FramePeekCore

/// The track that is measured first and that the cache holds the waveform of
private let mainTrackIndex = 1

/// Loudness, spectrogram and channel levels of one track, growing while the track is read
struct AudioMeasurement {
    var loudness: LoudnessResult?
    var shortTermLoudness: [LoudnessSample] = []
    var scope: AudioScope?
    var atmos: AtmosObjects?
    var isFinished = false
    /// False while the track is read, and for good when an error stopped the reading
    var isComplete = false
    var isUnreadable: Bool { isFinished && scope == nil }
    var isCutShort: Bool { isFinished && !isComplete && scope != nil }
}

extension FramePeekViewModel {
    /// Of the track that is chosen in the audio cards
    var measurement: AudioMeasurement? { measurements[measuredTrack] }
    var hasAtmosObjects: Bool { measurement?.atmos != nil || extendedInfo?.audioTracks.first { $0.index == measuredTrack }?.hasAtmosObjects == true }
    var isMeasuringAudio: Bool { extendedInfo == nil || measurement?.isFinished == false }
    /// The part of the file that the audio charts show
    var audioTimeDomain: ClosedRange<Double> { visibleTimeRange ?? 0...max(durationSeconds, 0.001) }

    /// Draws the open waveforms and measures the main track, which is read once for both
    func startAudioAnalysis() {
        measure(track: mainTrackIndex)
        extractExpandedWaveforms()
    }

    /// Shows the measurements of a track in the audio cards. Each track is read once, and finishes even when another is chosen
    func measure(track trackIndex: Int) {
        measuredTrack = trackIndex
        guard measurements[trackIndex] == nil else { return }
        measurements[trackIndex] = AudioMeasurement()
        readAudio(trackIndex: trackIndex, drawingWaveform: needsWaveform(trackIndex), measuring: true)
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
    func extractWaveform(trackIndex: Int, ignoringCache: Bool = false) {
        guard needsWaveform(trackIndex) else { return }
        readAudio(trackIndex: trackIndex, drawingWaveform: true, measuring: false, ignoringCache: ignoringCache)
    }

    private func needsWaveform(_ trackIndex: Int) -> Bool {
        waveformData[trackIndex] == nil && waveformTasks[trackIndex] == nil
    }

    private func readAudio(trackIndex: Int, drawingWaveform: Bool, measuring: Bool, ignoringCache: Bool = false) {
        guard let url = currentVideoURL else { return }
        let duration = durationSeconds
        let usesCache = drawingWaveform && trackIndex == mainTrackIndex

        let task = Task.detached(priority: .userInitiated) { [weak self] in
            let cached = usesCache && !ignoringCache ? await CacheManager.shared.loadWaveformCache(for: url)?.samples : nil
            if let cached {
                await self?.showWaveform(cached, trackIndex: trackIndex, isFromCache: true)
                await self?.finishWaveform(trackIndex: trackIndex)
            }
            let drawsWaveform = drawingWaveform && cached == nil
            guard drawsWaveform || measuring else { return }

            let asset = AVAssetLoader.asset(at: url)
            var samples: [WaveformSample] = []
            var isComplete = false
            if let track = await AVAssetLoader.tracks(of: asset, mediaType: .audio).dropFirst(trackIndex - 1).first {
                async let showsAtmos: Void = {
                    guard measuring, let atmos = await readAtmosObjects(of: track, in: asset) else { return }
                    await self?.showAtmos(atmos, trackIndex: trackIndex)
                }()
                let updates = analyzeAudio(
                    asset: asset,
                    track: track,
                    waveform: drawsWaveform ? (duration, 2000) : nil,
                    measuringLoudness: measuring,
                    scopeDuration: measuring ? duration : nil
                )
                for await update in updates {
                    samples += update.waveform
                    isComplete = update.isFinished
                    if drawsWaveform { await self?.showWaveform(samples, trackIndex: trackIndex, isFromCache: false) }
                    if measuring { await self?.showMeasurement(update, trackIndex: trackIndex) }
                }
                await showsAtmos
            }
            if drawsWaveform { await self?.finishWaveform(trackIndex: trackIndex) }
            if measuring { await self?.finishMeasurement(trackIndex: trackIndex) }

            if drawsWaveform, usesCache, isComplete {
                await CacheManager.shared.saveWaveformCache(for: url, samples: samples)
            }
        }
        if measuring { measurementTasks[trackIndex] = task }
        guard drawingWaveform else { return }
        waveformLoadedFromCache = false
        isExtractingWaveforms = true
        waveformTasks[trackIndex] = task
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

    private func showMeasurement(_ update: AudioUpdate, trackIndex: Int) {
        guard !Task.isCancelled else { return }
        measurements[trackIndex]?.shortTermLoudness += update.shortTermLoudness
        measurements[trackIndex]?.loudness = update.loudness
        measurements[trackIndex]?.scope = update.scope
        measurements[trackIndex]?.isComplete = update.isFinished
    }

    private func showAtmos(_ atmos: AtmosObjects, trackIndex: Int) {
        guard !Task.isCancelled else { return }
        measurements[trackIndex]?.atmos = atmos
    }

    private func finishMeasurement(trackIndex: Int) {
        measurements[trackIndex]?.isFinished = true
        measurementTasks[trackIndex] = nil
    }
}
