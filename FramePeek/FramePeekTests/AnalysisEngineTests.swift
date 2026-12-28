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

    @Test func aSmallColorSampleStillCoversTheWholeFile() async throws {
        var samples: [FrameColorAnalysis] = []
        for await update in analyzeColor(asset: AVURLAsset(url: source), maxSamples: 2) {
            samples = update.samples
        }
        #expect(samples.map(\.time) == [0, 2.5])
    }
}
