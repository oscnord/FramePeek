import Foundation
import Testing
@testable import FramePeekCore

struct GOPAnalyzerTests {

    /// Frames at 25 fps in decode order, one keyframe at the start of each group
    private func frames(groups: [Int]) -> [IndexedFrame] {
        var frames: [IndexedFrame] = []
        for count in groups {
            for position in 0..<count {
                frames.append(IndexedFrame(pts: Double(frames.count) / 25, size: 1000, isKeyframe: position == 0))
            }
        }
        return frames
    }

    @Test(arguments: [
        ([25, 25, 25, 25, 7], GOPStructureType.fixed(frameCount: 25)),
        ([22, 25, 25, 25, 25], .fixed(frameCount: 25)),
        ([25, 25, 12, 25, 25], .variable),
        ([25, 25, 25], .unknown)
    ])
    func shortFirstAndLastGroupsDoNotDecideTheStructure(groups: [Int], expected: GOPStructureType) {
        #expect(analyzeGOPs(in: frames(groups: groups)).structureType == expected)
    }

    @Test func aRangeLateInTheFileFindsItsGroups() {
        let result = analyzeGOPs(in: frames(groups: Array(repeating: 25, count: 100)), overlapping: 90.5...92.5)
        #expect(result.segments.map(\.startTime) == [90, 91, 92])
    }

    @Test func engineReportsFrameTypesForMP4() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/golden-h264.mp4")
        let result = try await AnalysisEngine().analyze(url: url, options: AnalysisOptions(includeMetadata: false, includeGOP: true))
        let gop = try #require(result.gop)

        #expect(gop.structureType == "fixed")
        #expect(gop.segments?.first?.frames?.map(\.type).joined() == "IBBBPBBBPBBBPPBBPBBBPBBBPBBBPP")
    }
}
