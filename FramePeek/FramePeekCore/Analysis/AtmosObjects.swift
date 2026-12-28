import AVFoundation

/// Where the sounds of a Dolby Atmos track are in the room, as the mixer placed them.
/// macOS decodes only the 5.1 mix for apps, so how loud each of them is isn't known.
public struct AtmosObjects: Sendable {
    /// From the left, front and ear level (0) to the right, back and ceiling (1). The floor is at -1
    public typealias Position = SIMD3<Float>

    public struct Move: Sendable {
        public let time: Double
        /// `nil` while the object is switched off
        public let position: Position?

        public init(time: Double, position: Position?) {
            self.time = time
            self.position = position
        }
    }

    /// Changes of position in order of time, for each object
    public private(set) var moves: [[Move]] = []

    /// When the track ends, which can be before the file does
    var end = Double.infinity

    public init(moves: [[Move]] = []) {
        self.moves = moves
    }

    public func position(of object: Int, at time: Double) -> Position? {
        let moves = moves[object]
        var low = 0, high = moves.count
        while low < high {
            let middle = (low + high) / 2
            if moves[middle].time <= time { low = middle + 1 } else { high = middle }
        }
        return low > 0 ? moves[low - 1].position : nil
    }

    mutating func add(_ positions: [Position?], at time: Double) {
        while moves.count < positions.count { moves.append([]) }
        for (object, position) in positions.enumerated() where moves[object].isEmpty || moves[object].last?.position != position {
            moves[object].append(Move(time: time, position: position))
        }
        for object in positions.count..<moves.count where moves[object].last?.position != nil {
            moves[object].append(Move(time: time, position: nil))
        }
    }
}

extension AtmosObjects.Position {
    /// Nearer to the ceiling than to the ears
    public var isAbove: Bool { z >= 0.5 }
}

extension AtmosObjects {
    /// When the most objects are above the listener
    public var busiestMoment: Double {
        var changes: [(time: Double, change: Int)] = []
        for moves in moves {
            var wasAbove = false
            for move in moves where (move.position?.isAbove ?? false) != wasAbove {
                wasAbove.toggle()
                changes.append((move.time, wasAbove ? 1 : -1))
            }
        }
        var above = 0, most = 0, moment = 0.0
        for change in changes.sorted(by: { ($0.time, $0.change) < ($1.time, $1.change) }) {
            above += change.change
            guard above > most else { continue }
            (most, moment) = (above, change.time)
        }
        return moment
    }

    public struct Stay: Sendable {
        public let start: Double
        public internal(set) var end: Double
        public let isAbove: Bool
    }

    /// When an object is above or around the listener. Not when it is off or rests at the front left, where unused objects are
    public func stays(of object: Int, until end: Double) -> [Stay] {
        let moves = moves[object]
        var stays: [Stay] = []
        for (index, move) in moves.enumerated() {
            guard let position = move.position, position != .zero else { continue }
            let moveEnd = index + 1 < moves.count ? moves[index + 1].time : min(end, self.end)
            if let last = stays.last, last.end == move.time, last.isAbove == position.isAbove {
                stays[stays.count - 1].end = moveEnd
            } else {
                stays.append(Stay(start: move.time, end: moveEnd, isAbove: position.isAbove))
            }
        }
        return stays
    }
}

extension CMFormatDescription {
    /// macOS lists the object-based version of the codec, `ec+3`, only for tracks that have objects
    var hasAtmosObjects: Bool {
        audioFormatList.contains { fourCCToString($0.mASBD.mFormatID) == "ec+3" }
    }
}

/// Reads the positions without decoding the sound
/// - Returns: `nil` when there are none, or when the reading stopped early
public func readAtmosObjects(of track: AVAssetTrack, in asset: AVAsset) async -> AtmosObjects? {
    guard await AVAssetLoader.firstFormatDescription(of: track)?.hasAtmosObjects == true else { return nil }
    var objects = AtmosObjects()
    let isComplete = await readSamples(of: track, in: asset) { sample in
        guard let block = try? sample.dataBuffer?.makeContiguous(), sample.numSamples > 0 else { return }
        let start = sample.presentationTimeStamp.seconds
        let packetSeconds = sample.duration.seconds / Double(sample.numSamples)
        guard start.isFinite, packetSeconds.isFinite else { return }
        objects.end = start + sample.duration.seconds
        try? block.withUnsafeMutableBytes { bytes in
            var offset = 0
            for packet in 0..<sample.numSamples {
                let size = CMSampleBufferGetSampleSize(sample, at: packet)
                defer { offset += size }
                guard offset + size <= bytes.count else { return }
                guard let positions = atmosPositions(inPacket: UnsafeRawBufferPointer(rebasing: bytes[offset..<(offset + size)])) else { continue }
                objects.add(positions, at: start + Double(packet) * packetSeconds)
            }
        }
    }
    return isComplete && !objects.moves.isEmpty ? objects : nil
}

// MARK: - Bitstream (ETSI TS 103 420 and TS 102 366 annex H)

/// The positions are in a container of their own that can start at any bit of the packet
func atmosPositions(inPacket packet: UnsafeRawBufferPointer) -> [AtmosObjects.Position?]? {
    guard packet.count > 4 else { return nil }
    for byte in 1..<(packet.count - 1) where containerSyncBytes[Int(packet[byte])] {
        let window = UInt32(packet[byte - 1]) << 16 | UInt32(packet[byte]) << 8 | UInt32(packet[byte + 1])
        for shift in 0..<8 where window >> (8 - shift) & 0xFFFF == containerSync {
            var bits = FieldReader(Array(packet[(byte + 1)...]), bitOffset: shift)
            if let positions = readContainer(&bits) { return positions }
        }
    }
    return nil
}

private let containerSync: UInt32 = 0x5838
/// Values of the byte in the middle of the sync word, for a fast search
private let containerSyncBytes: [Bool] = {
    var isMiddle = [Bool](repeating: false, count: 256)
    for shift in 0..<8 { isMiddle[Int((containerSync << (8 - shift)) >> 8 & 0xFF)] = true }
    return isMiddle
}()

private struct FieldReader {
    private var bits: BitReader
    private let bitCount: Int
    /// Set when more was read than there is
    private(set) var isPastEnd = false

    init(_ bytes: [UInt8], bitOffset: Int) {
        bits = BitReader(bytes)
        bits.skipBits(bitOffset)
        bitCount = bytes.count * 8
    }

    var position: Int { bits.byteOffset * 8 + bits.bitOffset }
    var remaining: Int { bitCount - position }

    mutating func read(_ count: Int) -> Int {
        guard let value = bits.readBits(count) else {
            isPastEnd = true
            return 0
        }
        return Int(value)
    }

    mutating func skip(_ count: Int) {
        guard count >= 0, bits.skipBits(min(count, bitCount)), count <= bitCount else { return isPastEnd = true }
    }

    mutating func flag() -> Bool { read(1) == 1 }

    mutating func variable(_ count: Int) -> Int {
        var value = read(count)
        while flag(), !isPastEnd, value < 1 << 24 { value = (value + 1) << count + read(count) }
        return value
    }
}

private let positionsPayload = 11

private func readContainer(_ bits: inout FieldReader) -> [AtmosObjects.Position?]? {
    let length = bits.read(16) * 8
    guard length > 0, length <= bits.remaining else { return nil }
    guard bits.read(2) == 0 else { return nil }
    _ = bits.read(3)
    while !bits.isPastEnd {
        var payload = bits.read(5)
        guard payload != 0 else { return nil }
        if payload == 31 { payload += bits.variable(5) }
        skipPayloadConfiguration(&bits)
        let end = bits.variable(8) * 8 + bits.position
        if payload == positionsPayload { return readPositions(&bits, end: end) }
        bits.skip(end - bits.position)
    }
    return nil
}

private func skipPayloadConfiguration(_ bits: inout FieldReader) {
    let hasOffset = bits.flag()
    if hasOffset { _ = bits.read(12) }
    if bits.flag() { _ = bits.variable(11) }
    if bits.flag() { _ = bits.variable(2) }
    if bits.flag() { _ = bits.read(8) }
    guard !bits.flag() else { return }
    let isAligned = !hasOffset && bits.flag()
    if isAligned { _ = bits.read(2) }
    if hasOffset || isAligned { _ = bits.read(7) }
}

private func readPositions(_ bits: inout FieldReader, end: Int) -> [AtmosObjects.Position?]? {
    if bits.read(2) == 3 { _ = bits.read(3) }
    var count = bits.read(5) + 1
    if count == 32 { count += bits.read(7) }
    // Reading the counts wrongly would shift every position after them
    guard let fixedCount = readFixedChannelCount(&bits, objectCount: count) else { return nil }
    let hasAlternates = bits.flag()
    var elements = bits.read(4)
    if elements == 15 { elements += bits.read(5) }

    for _ in 0..<elements where !bits.isPastEnd {
        let kind = bits.read(4)
        let elementEnd = (bits.variable(4) + 1) * 8 + bits.position
        if hasAlternates { _ = bits.read(4) }
        _ = bits.flag()
        if kind == 1 {
            let positions = readObjects(&bits, count: count, fixedCount: fixedCount)
            // Every field has to be understood for the ones after it to be right
            guard !bits.isPastEnd, bits.position <= elementEnd, elementEnd <= end else { return nil }
            return positions
        }
        bits.skip(elementEnd - bits.position)
    }
    return nil
}

/// Channels that belong to a speaker come before the objects that can move
private func readFixedChannelCount(_ bits: inout FieldReader, objectCount: Int) -> Int? {
    if bits.flag() { return bits.read(1) }
    let content = bits.read(4)
    var count = 0
    if content & 0b1000 != 0 {
        _ = bits.flag()
        let beds = bits.flag() ? bits.read(3) + 2 : 1
        for _ in 0..<beds { count += readBedChannelCount(&bits) }
    }
    if content & 0b0100 != 0 { count += [4, 8, 10, 14, 15, 30, 0, 0][bits.read(3)] }
    var movingCount = 0
    if content & 0b0010 != 0 {
        movingCount = bits.read(5) + 1
        if movingCount == 32 { movingCount += bits.read(7) }
    }
    if content & 0b0001 != 0 { bits.skip((bits.read(4) + 1) * 8) }
    return count + movingCount == objectCount ? count : nil
}

private func readBedChannelCount(_ bits: inout FieldReader) -> Int {
    if bits.flag() { return 1 }
    guard bits.flag() else { return bits.read(17).nonzeroBitCount }
    let speakers = bits.read(10)
    let channelsOfSpeakers = [1, 2, 2, 2, 2, 2, 2, 1, 1, 2]
    return channelsOfSpeakers.enumerated().reduce(0) { $0 + (speakers >> $1.offset & 1) * $1.element }
}

private func readObjects(_ bits: inout FieldReader, count: Int, fixedCount: Int) -> [AtmosObjects.Position?] {
    switch bits.read(2) {
    case 1: _ = bits.read(2)
    case 2: _ = bits.read(5)
    default: break
    }
    let updates = bits.read(3) + 1
    for _ in 0..<updates {
        _ = bits.read(6)
        guard bits.read(2) == 3 else { continue }
        _ = bits.read(bits.flag() ? 4 : 11)
    }
    if !bits.flag() { _ = bits.read(5) }

    var positions: [AtmosObjects.Position?] = []
    for object in 0..<count {
        var coded: SIMD3<Int>?
        var isActive = false
        for update in 0..<updates {
            isActive = !bits.flag()
            if isActive { skipGainAndPriority(&bits, isFirst: update == 0) }
            if isActive, object >= fixedCount { readPlacement(&bits, isFirst: update == 0, position: &coded) }
            if bits.flag() { bits.skip((bits.read(4) + 1) * 8) }
        }
        guard object >= fixedCount else { continue }
        positions.append(isActive ? coded.map(roomPosition) : nil)
    }
    return positions
}

/// 1 when all follows, 3 when flags say which parts do
private func readStatus(_ bits: inout FieldReader, isFirst: Bool) -> Int {
    isFirst ? 1 : bits.read(2)
}

private func skipGainAndPriority(_ bits: inout FieldReader, isFirst: Bool) {
    let status = readStatus(&bits, isFirst: isFirst)
    guard status & 1 != 0 else { return }
    let parts = status == 1 ? 0b11 : bits.read(2)
    if parts & 0b10 != 0, bits.read(2) == 2 { _ = bits.read(6) }
    if parts & 0b01 != 0, !bits.flag() { _ = bits.read(5) }
}

private func readPlacement(_ bits: inout FieldReader, isFirst: Bool, position: inout SIMD3<Int>?) {
    let status = readStatus(&bits, isFirst: isFirst)
    guard status & 1 != 0 else { return }
    let parts = status == 1 ? 0b1111 : bits.read(4)
    if parts & 0b1000 != 0 {
        if !isFirst, bits.flag() {
            position = (position ?? .zero) &+ SIMD3(signedStep(&bits), signedStep(&bits), signedStep(&bits))
        } else {
            let x = bits.read(6), y = bits.read(6)
            let sign = bits.flag() ? 1 : -1
            position = SIMD3(x, y, sign * bits.read(4))
        }
        if bits.flag(), !bits.flag() { _ = bits.read(4) }
    }
    if parts & 0b0100 != 0 { _ = bits.read(4) }
    if parts & 0b0010 != 0 {
        switch bits.read(2) {
        case 1: _ = bits.read(5)
        case 2: _ = bits.read(15)
        default: break
        }
    }
    if parts & 0b0001 != 0, bits.flag() { _ = bits.read(5) }
    _ = bits.flag()
}

private func signedStep(_ bits: inout FieldReader) -> Int {
    let value = bits.read(3)
    return value > 3 ? value - 8 : value
}

private func roomPosition(_ coded: SIMD3<Int>) -> AtmosObjects.Position {
    AtmosObjects.Position(min(max(Float(coded.x) / 62, 0), 1), min(max(Float(coded.y) / 62, 0), 1), min(max(Float(coded.z) / 15, -1), 1))
}
