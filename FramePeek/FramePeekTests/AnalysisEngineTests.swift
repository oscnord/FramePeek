import AVFoundation
import Foundation
import Testing
@testable import FramePeekCore

/// `golden-h264.mp4` is 5 s long with a keyframe every second
struct AnalysisEngineTests {

    private let source = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/golden-h264.mp4")

    private func withTemporaryDirectory(_ body: (URL) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try await body(directory)
    }

    @Test func aFileCutShortIsReportedAsIncomplete() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appendingPathComponent("cut.mp4")
            try Data(contentsOf: source).prefix(120_000).write(to: file)

            let options = AnalysisOptions(includeMetadata: false, includeKeyframes: true)
            let cut = try await AnalysisEngine().analyze(url: file, options: options)
            let whole = try await AnalysisEngine().analyze(url: source, options: options)

            #expect(cut.warnings?.count == 1)
            #expect(try #require(cut.keyframes).count < 5)
            #expect(whole.warnings == nil)
        }
    }

    @Test func thumbnailsAreWrittenToTheDirectory() async throws {
        try await withTemporaryDirectory { directory in
            let options = AnalysisOptions(
                includeMetadata: false, includeThumbnails: true,
                thumbnailCount: 3, thumbnailOutputDirectory: directory
            )
            let thumbnails = try #require(try await AnalysisEngine().analyze(url: source, options: options).thumbnails)

            #expect(thumbnails.count == 3)
            #expect(thumbnails.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        }
    }

    /// macOS gives the natural size of an MP4 with the pixel shape already applied
    @Test func widePixelsAreCountedOnce() async throws {
        let file = source.deletingLastPathComponent().appendingPathComponent("anamorphic-pal.mp4")
        let metadata = try #require(try await AnalysisEngine().analyze(url: file, options: .metadataOnly).metadata)

        #expect(metadata.resolution == "720x576")
        #expect(metadata.displayAspectRatio == "16:9")
    }

    /// macOS refuses the extension, and adds the length in the track headers to that of the fragments
    @Test func aCMAFFileThatStatesItsLengthTwiceIsReadLikeAnyOther() async throws {
        let original = source.deletingLastPathComponent().appendingPathComponent("golden-fmp4.mp4")
        var data = try Data(contentsOf: original)
        var position = data.startIndex
        while let header = data.range(of: Data("mdhd".utf8), in: position..<data.endIndex) {
            let timescale = data[header.upperBound + 12..<header.upperBound + 16].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            let length = withUnsafeBytes(of: (timescale * 5).bigEndian) { Data($0) }
            data.replaceSubrange(header.upperBound + 16..<header.upperBound + 20, with: length)
            position = header.upperBound
        }

        try await withTemporaryDirectory { directory in
            let file = directory.appendingPathComponent("golden.cmfv")
            try data.write(to: file)
            let options = AnalysisOptions(includeMetadata: true, includeSync: true)
            let expected = try await AnalysisEngine().analyze(url: original, options: options)
            let result = try await AnalysisEngine().analyze(url: file, options: options)

            #expect(result.metadata?.duration == expected.metadata?.duration)
            #expect(result.metadata?.frameRate == expected.metadata?.frameRate)
            #expect(result.metadata?.trackBitrate == expected.metadata?.trackBitrate)
            #expect(result.sync?.video.duration == expected.sync?.video.duration)
        }
    }

    /// Its packets add up to 1453 kbit in 5 s, while AVFoundation says 36 kb/s
    @Test func theBitrateOfATransportStreamIsMeasuredOrLeftOut() async throws {
        let file = source.deletingLastPathComponent().appendingPathComponent("golden.ts")
        let quick = try #require(try await AnalysisEngine().analyze(url: file, options: .metadataOnly).metadata)
        let options = AnalysisOptions(includeMetadata: true, includeBitrate: true)
        let measured = try #require(try await AnalysisEngine().analyze(url: file, options: options).metadata)

        #expect(quick.trackBitrate == nil)
        #expect(quick.audioTracks.first?.bitrateKbps == nil)
        #expect(measured.trackBitrate == "291 kb/s")
    }

    /// Joining clips leaves a gap at each cut, and MPEG timestamps round 23.976 to 23.974
    @Test(arguments: [(24 / 1.001, 23.974), (30, 29.518), (60 / 1.001, 59.96)])
    func theFrameRateOfAStreamIsOneThatVideoIsMadeIn(rate: Double, reported: Double) throws {
        let ticks = (0..<600).map { (Double($0) * 90_000 / rate + Double($0 / 150) * 4_000).rounded() }
        let frames = ticks.map { IndexedFrame(pts: $0 / 90_000, duration: 1 / rate, size: 1, isKeyframe: false, fileOffset: nil) }

        let measured = try #require(usualFrameRate(of: frames))
        #expect((standardFrameRate(near: reported) ?? standardFrameRate(near: measured)) == rate)
    }

    @Test func aFileThatCanBeReadButNotPlayedIsAnalysed() async throws {
        let file = source.deletingLastPathComponent().appendingPathComponent("h264.avi")
        let options = AnalysisOptions(includeMetadata: false, includeKeyframes: true)

        #expect(try await AnalysisEngine().analyze(url: file, options: options).keyframes?.map(\.time) == [0, 1])
    }

    @Test func aSmallColorSampleStillCoversTheWholeFile() async throws {
        var samples: [FrameColorAnalysis] = []
        for await update in analyzeColor(asset: AVURLAsset(url: source), maxSamples: 2) {
            samples = update.samples
        }
        #expect(samples.map(\.time) == [0, 2.5])
    }
}
