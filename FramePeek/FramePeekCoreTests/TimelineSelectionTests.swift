import Testing
@testable import FramePeekCore

struct TimelineSelectionTests {
    // 100 seconds on 1000 points: ten points a second, starting at x = 10
    private let scale = TimelineScale(duration: 100, width: 1020)

    @Test func draggingOnTheEmptyTrackSelectsInBothDirections() {
        let drag = TimelineDrag(at: 510, selection: nil, scale: scale)
        #expect(drag.range(at: 710, scale: scale) == 50...70)
        #expect(drag.range(at: 310, scale: scale) == 30...50)
        #expect(drag.range(at: 515, scale: scale) == nil)
    }

    @Test func movingKeepsTheLengthAtTheEnds() {
        let drag = TimelineDrag(at: 310, selection: 20...40, scale: scale)
        #expect(drag.range(at: 360, scale: scale) == 25...45)
        #expect(drag.range(at: 5000, scale: scale) == 80...100)
        #expect(drag.range(at: -5000, scale: scale) == 0...20)
    }

    @Test func resizingStopsBeforeTheRangeTurnsInsideOut() {
        let start = TimelineDrag(at: 214, selection: 20...40, scale: scale)
        #expect(start.range(at: 114, scale: scale) == 10...40)
        #expect(start.range(at: 5000, scale: scale) == 39...40)
        let end = TimelineDrag(at: 410, selection: 20...40, scale: scale)
        #expect(end.range(at: 5000, scale: scale) == 20...100)
        #expect(end.range(at: 0, scale: scale) == 20...21)
    }

    @Test func theNearestEdgeOfAShortSelectionIsGrabbed() {
        let drag = TimelineDrag(at: 520, selection: 50...51, scale: scale)
        #expect(drag.range(at: 620, scale: scale) == 50...61)
    }
}
