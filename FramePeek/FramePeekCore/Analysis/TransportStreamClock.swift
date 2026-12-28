import Foundation

private let packetSize = 188
private let syncByte: UInt8 = 0x47
private let ticksPerSecond = 90_000
/// The standard asks for a clock value at least every 0.1 seconds
private let maxClockStep = ticksPerSecond

/// Whether the clock of an MPEG transport stream jumps, as it does where two
/// recordings are joined or where the 33-bit counter starts over. AVFoundation
/// stops reading there without reporting an error.
func transportStreamClockJumps(in url: URL) -> Bool {
    guard let file = try? Data(contentsOf: url, options: .alwaysMapped) else { return false }
    return file.withUnsafeBytes { bytes in
        // Blu-ray files put a 4-byte timestamp in front of every packet
        guard let (start, stride) = [(0, packetSize), (4, packetSize + 4)].first(where: { start, stride in
            bytes.count > start + 2 * stride && (0..<3).allSatisfy { bytes[start + $0 * stride] == syncByte }
        }) else { return false }

        var lastClock: [Int: Int] = [:]
        for packet in Swift.stride(from: start, through: bytes.count - packetSize, by: stride) {
            guard let clock = clockValue(in: UnsafeRawBufferPointer(rebasing: bytes[packet..<(packet + packetSize)])) else { continue }
            let stream = Int(bytes[packet + 1] & 0x1F) << 8 | Int(bytes[packet + 2])
            if let last = lastClock[stream], !(0...maxClockStep).contains(clock - last) { return true }
            lastClock[stream] = clock
        }
        return false
    }
}

/// The program clock reference, in 90 kHz ticks, of the few packets that carry one
private func clockValue(in packet: UnsafeRawBufferPointer) -> Int? {
    let hasAdaptationField = packet[3] & 0x20 != 0
    guard packet[0] == syncByte, hasAdaptationField, packet[4] >= 7, packet[5] & 0x10 != 0 else { return nil }
    return packet[6..<10].reduce(0) { $0 << 8 | Int($1) } << 1 | Int(packet[10] >> 7)
}
