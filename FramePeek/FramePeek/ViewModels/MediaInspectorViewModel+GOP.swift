import AVFoundation
import FramePeekCore

extension FramePeekViewModel {
    func analyzeGOPFullFile() {
        startGOPAnalysis()
    }

    func analyzeGOPTimeRange(_ range: ClosedRange<Double>) {
        startGOPAnalysis(overlapping: range)
    }

    func startGOPAnalysis(overlapping range: ClosedRange<Double>? = nil) {
        guard let frameIndex = frameIndexTask else { return }
        gopTask?.cancel()
        clearGOPFrameDetailsCache()
        isAnalyzingGOP = true

        gopTask = Task.detached(priority: .userInitiated) { [weak self] in
            let frames = await frameIndex.value.frames
            let analysis = analyzeGOPs(in: frames, overlapping: range)

            await MainActor.run { [weak self] in
                // A newer file may have started loading; don't overwrite its state
                guard let self, !Task.isCancelled else { return }
                self.gopAnalysis = analysis
                self.isAnalyzingGOP = false
            }
        }
    }

    // MARK: - Selection

    func selectGOP(at index: Int) {
        selectedGOPIndex = index
        selectedGOPFrameDetails = nil
        guard let segment = gopSegment(at: index) else { return }

        if let cached = getCachedGOPFrameDetails(for: segment.id) {
            selectedGOPFrameDetails = cached
            return
        }
        isLoadingGOPFrameDetails = true
        loadGOPFrameDetails(for: [segment])
    }

    func deselectGOP() {
        selectedGOPIndex = nil
        selectedGOPFrameDetails = nil
    }

    private func gopSegment(at index: Int) -> GOPSegment? {
        guard let segments = gopAnalysis?.segments, segments.indices.contains(index) else { return nil }
        return segments[index]
    }

    // MARK: - Frame details

    /// Loads the frames of the visible groups ahead of a click or hover
    func preloadFrameDetailsForVisibleGOPs(indices: [Int]) {
        guard codecSupportsFrameTypes else { return }
        // Loading replaces the previous request, so keep the selected group in it
        let missing = ([selectedGOPIndex].compactMap { $0 } + indices).lazy
            .compactMap { self.gopSegment(at: $0) }
            .filter { self.getCachedGOPFrameDetails(for: $0.id) == nil }
            .prefix(5)
        loadGOPFrameDetails(for: Array(missing))
    }

    /// The frames of one group, with only keyframes told apart when the codec's types can't be read
    func frames(ofGOPAt index: Int) async -> [FrameInfo] {
        guard let segment = gopSegment(at: index), let url = currentVideoURL, let frameIndex = frameIndexTask else { return [] }
        if let cached = getCachedGOPFrameDetails(for: segment.id) { return cached }

        let all = await frameIndex.value.frames
        let details = await Task.detached { await loadFrameDetails(of: [segment], from: all, in: AVURLAsset(url: url))?.first?.frames }.value
        guard let details else {
            return all.filter { $0.pts >= segment.startTime && $0.pts < segment.endTime }
                .map { FrameInfo(time: $0.pts, type: $0.isKeyframe ? .i : .unknown) }
        }
        cacheGOPFrameDetails(details, for: segment.id)
        return details
    }

    private func loadGOPFrameDetails(for segments: [GOPSegment]) {
        guard !segments.isEmpty, let url = currentVideoURL, let frameIndex = frameIndexTask else { return }

        frameDetailPreloadTask?.cancel()
        frameDetailPreloadTask = Task.detached(priority: .userInitiated) { [weak self] in
            let frames = await frameIndex.value.frames
            let asset = AVURLAsset(url: url)

            for segment in segments {
                let details = await loadFrameDetails(of: [segment], from: frames, in: asset)?.first?.frames
                guard !Task.isCancelled else { return }
                await self?.showGOPFrameDetails(details, for: segment.id)
            }
        }
    }

    private func showGOPFrameDetails(_ details: [FrameInfo]?, for id: UUID) {
        codecSupportsFrameTypes = details != nil
        if let details { cacheGOPFrameDetails(details, for: id) }

        guard let index = selectedGOPIndex, gopSegment(at: index)?.id == id else { return }
        selectedGOPFrameDetails = details
        isLoadingGOPFrameDetails = false
    }

    private func clearGOPFrameDetailsCache() {
        frameDetailPreloadTask?.cancel()
        frameDetailPreloadTask = nil
        gopFrameDetailsCache.removeAll()
        selectedGOPIndex = nil
        selectedGOPFrameDetails = nil
        isLoadingGOPFrameDetails = false
        codecSupportsFrameTypes = true
    }
}
