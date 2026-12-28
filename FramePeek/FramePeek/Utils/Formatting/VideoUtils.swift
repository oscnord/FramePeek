import Foundation
import AVFoundation

// MARK: - File Size Utilities

/// Returns formatted file size string (e.g., "123.45 MiB")
public func getFileSizeString(for url: URL) -> String {
    guard let size = getFileSizeBytes(for: url) else { return "Unknown" }
    return String(format: "%.2f MiB", Double(size) / 1_048_576)
}

/// Returns the size in bytes of the file, or of the file a symbolic link points to
public func getFileSizeBytes(for url: URL) -> UInt64? {
    do {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.resolvingSymlinksInPath().path)
        return attrs[.size] as? UInt64
    } catch {
        Log.media.error("Error getting file size: \(error.localizedDescription)")
        return nil
    }
}

// MARK: - Bitrate Calculation

/// Calculates overall bitrate from file size and duration
public func getOverallBitrateString(asset: AVAsset, fileURL: URL) async -> String {
    guard let seconds = try? await asset.load(.duration).seconds, seconds.isFinite, seconds > 0,
          let size = getFileSizeBytes(for: fileURL) else { return "Unknown" }
    return String(format: "%.0f kb/s", Double(size) * 8 / seconds / 1000)
}
