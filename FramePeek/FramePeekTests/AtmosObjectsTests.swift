import Testing
@testable import FramePeekCore

struct AtmosObjectsTests {
    private static let positions: [AtmosObjects.Position?] = [[1, 0, 0], [0.5, 1, 1], nil]

    @Test func positionsAreReadWhereverTheContainerStarts() {
        for shift in 0..<8 {
            #expect(read(packet(shift: shift) { $0.write(0b11, 2) }) == Self.positions, "container starts at bit \(shift)")
        }
    }

    /// A 5.1 bed comes before the objects. It has no positions of its own
    @Test func bedChannelsAreNotObjects() {
        let withBed = packet(fixedCount: 6) {
            $0.write(0b01010, 5) // bed and moving objects
            $0.write(0b0001, 4) // one bed of standard speakers
            $0.write(0b1111000000, 10)
            $0.write(Self.positions.count - 1, 5)
        }
        #expect(read(withBed) == Self.positions)
    }

    /// Wrong counts would shift every field after them
    @Test func countsThatDisagreeGiveNothing() {
        let tooFew = packet(fixedCount: 0) {
            $0.write(0b00010, 5) // only moving objects
            $0.write(Self.positions.count - 2, 5)
        }
        #expect(read(tooFew) == nil)
    }

    @Test func damagedPacketsGiveNothing() {
        let whole = packet { $0.write(0b11, 2) }
        for length in 0..<(whole.count - 1) {
            #expect(read(Array(whole.prefix(length))) == nil, "cut after \(length) bytes")
        }
    }

    @Test func anObjectStaysUntilItsNextMove() {
        var objects = AtmosObjects()
        objects.add([[0, 0, 0]], at: 1)
        objects.add([[0, 0, 0]], at: 2)
        objects.add([[1, 0, 0]], at: 3)
        objects.add([nil], at: 4)

        #expect(objects.moves[0].map(\.time) == [1, 3, 4])
        #expect(objects.position(of: 0, at: 0.9) == nil)
        #expect(objects.position(of: 0, at: 2.9) == [0, 0, 0])
        #expect(objects.position(of: 0, at: 3) == [1, 0, 0])
        #expect(objects.position(of: 0, at: 9) == nil)
    }

    /// Joined programs can have different numbers of objects
    @Test func anObjectIsOffWhenTheNextProgramDoesNotHaveIt() {
        var objects = AtmosObjects()
        objects.add([[0, 0, 0], [1, 1, 1]], at: 0)
        objects.add([[0, 0, 0]], at: 5)
        #expect(objects.position(of: 1, at: 4) == [1, 1, 1])
        #expect(objects.position(of: 1, at: 6) == nil)
    }

    @Test func theSummaryCountsWhatIsAboveAndLeavesOutTheRest() {
        let atmos = AtmosObjects(moves: [
            [.init(time: 0, position: [0, 0, 0]), .init(time: 10, position: [0, 0, 1]), .init(time: 12, position: [1, 0, 0.8]), .init(time: 15, position: nil)],
            [.init(time: 0, position: [1, 0, 0]), .init(time: 14, position: [1, 0, 0.6])]
        ])

        let summary = AtmosOutput(track: 1, atmos: atmos, duration: 20, time: nil)
        #expect(summary.time == 14)
        #expect(summary.objectsAbove == 2)
        #expect(summary.objects.map(\.secondsAbove) == [5, 6])
        #expect(summary.objects.map(\.secondsAround) == [0, 14])

        let end = AtmosOutput(track: 1, atmos: atmos, duration: 20, time: 16)
        #expect(end.objectsAbove == 1)
        #expect(end.objects[0].position == nil)
    }

    /// One leaving as another arrives is one object above, not two
    @Test func theBusiestMomentIsNotASwap() {
        let atmos = AtmosObjects(moves: [
            [.init(time: 5, position: [0, 0, 1])],
            [.init(time: 0, position: [0, 0, 1]), .init(time: 5, position: nil), .init(time: 8, position: [0, 0, 1])]
        ])
        #expect(atmos.busiestMoment == 8)
    }

    private func read(_ packet: [UInt8]) -> [AtmosObjects.Position?]? {
        packet.withUnsafeBytes { atmosPositions(inPacket: $0) }
    }

    /// Writes the fields of ETSI TS 103 420 clause 5.5 in a container of TS 102 366 annex H
    private func packet(shift: Int = 0, fixedCount: Int = 1, program: (inout BitWriter) -> Void) -> [UInt8] {
        var element = BitWriter()
        element.write(0, 1 + 2 + 3 + 6 + 2) // one update, at once
        element.write(1, 1)
        for _ in 0..<fixedCount { element.write(0b0_00_1_0, 5) }
        for position in Self.positions { element.write(object: position) }

        var payload = BitWriter()
        payload.write(0, 2)
        payload.write(fixedCount + Self.positions.count - 1, 5)
        program(&payload)
        payload.write(0, 1)
        payload.write(1, 4) // one element, the objects
        payload.write(1, 4)
        payload.write(size: (element.bits.count + 7) / 8 - 1, 4)
        payload.append(element)

        var container = BitWriter()
        container.write(0, 2 + 3)
        container.write(11, 5)
        container.write(0b00001, 5)
        container.write(size: payload.bytes.count, 8)
        container.append(payload)
        container.write(0, 5)

        var packet = BitWriter()
        packet.write(0x0B77, 16)
        packet.write(0, shift)
        packet.write(0x5838, 16)
        packet.write(container.bytes.count, 16)
        packet.append(container)
        return packet.bytes
    }
}

private struct BitWriter {
    private(set) var bits: [UInt8] = []

    var bytes: [UInt8] {
        stride(from: 0, to: bits.count, by: 8).map { start in
            (0..<8).reduce(0) { $0 << 1 | (start + $1 < bits.count ? bits[start + $1] : 0) }
        }
    }

    mutating func write(_ value: Int, _ count: Int) {
        for bit in (0..<count).reversed() { bits.append(UInt8(value >> bit & 1)) }
    }

    /// A number that goes on in another group of bits when it doesn't fit in one
    mutating func write(size: Int, _ count: Int) {
        guard size >= 1 << count else {
            write(size, count)
            return write(0, 1)
        }
        let rest = size - 1 << count
        write(rest >> count, count)
        write(1, 1)
        write(rest & (1 << count - 1), count)
        write(0, 1)
    }

    mutating func write(object position: AtmosObjects.Position?) {
        guard let position else { return write(0b10, 2) }
        write(0b0_00_1, 4)
        write(Int(position.x * 62), 6)
        write(Int(position.y * 62), 6)
        write(1, 1)
        write(Int(position.z * 15), 4)
        write(0, 1 + 4 + 2 + 1 + 1 + 1)
    }

    /// Fills up to a whole byte
    mutating func append(_ other: BitWriter) {
        bits += other.bits
        write(0, (8 - other.bits.count % 8) % 8)
    }
}
