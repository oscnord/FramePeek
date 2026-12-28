import Foundation

/// A single bitrate measurement sample
public struct BitrateSample: Identifiable, Codable, Sendable {
    public let id: UUID
    public let time: Double        // seconds (end time of this sample window)
    public let bitrate: Double     // bits per second
    public let duration: Double    // duration of this sample window in seconds (for weighted averaging)

    public init(id: UUID = UUID(), time: Double, bitrate: Double, duration: Double = 0) {
        self.id = id
        self.time = time
        self.bitrate = bitrate
        self.duration = duration
    }
}
