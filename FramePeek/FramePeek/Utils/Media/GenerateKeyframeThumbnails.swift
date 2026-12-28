import AVFoundation
import AppKit
import CoreImage

/// Binary search for nearest value in a sorted array of Doubles.
/// - Complexity: O(log n)
private func findNearestTime(in sortedTimes: [Double], target: Double) -> Double? {
    guard !sortedTimes.isEmpty else { return nil }

    var low = 0
    var high = sortedTimes.count - 1

    while low < high {
        let mid = low + (high - low) / 2
        if sortedTimes[mid] < target {
            low = mid + 1
        } else {
            high = mid
        }
    }

    // low is the first element >= target. Check if previous is closer.
    if low > 0 {
        let distCurrent = abs(sortedTimes[low] - target)
        let distPrev = abs(sortedTimes[low - 1] - target)
        return distPrev <= distCurrent ? sortedTimes[low - 1] : sortedTimes[low]
    }
    return sortedTimes[low]
}

private let sRGBColorSpace = CGColorSpace(name: CGColorSpace.sRGB)

// CIContext setup is expensive (Metal pipeline); one shared instance for all
// thumbnails. CIContext is documented thread-safe.
private let sRGBConversionContext: CIContext? = sRGBColorSpace.map {
    CIContext(options: [.outputColorSpace: $0])
}

private func convertToSRGBSimple(_ cgImage: CGImage) -> CGImage? {
    guard let sRGBColorSpace, let context = sRGBConversionContext else {
        return cgImage
    }

    if let colorSpace = cgImage.colorSpace, CFEqual(colorSpace, sRGBColorSpace) {
        return cgImage
    }

    let ciImage = CIImage(cgImage: cgImage)
    return context.createCGImage(ciImage, from: ciImage.extent, format: .BGRA8, colorSpace: sRGBColorSpace)
}

/// Spreads `count` thumbnails over the whole video, each on the keyframe closest to its place
private func evenlySpread(_ keyframeTimes: [Double], count: Int, duration: Double) -> [Double] {
    let keyframeTimes = keyframeTimes.sorted()
    guard keyframeTimes.count > count, let first = keyframeTimes.first, let last = keyframeTimes.last else { return keyframeTimes }

    let interval = duration / Double(count - 1)
    let nearest = (0..<count).compactMap { findNearestTime(in: keyframeTimes, target: Double($0) * interval) }
    return Set([first] + nearest + [last]).sorted()
}

/// Generates thumbnails in batches, in the order of time
public func GenerateKeyframeThumbnailsStream(
    asset: AVAsset,
    keyframeTimes: [Double],
    maxThumbnails: Int = 150,
    batchSize: Int = 10,
    thumbnailSize: CGSize = CGSize(width: 192, height: 120)
) -> AsyncStream<[KeyframeThumbnail]> {
    AsyncStream { continuation in
        let task = Task.detached(priority: .userInitiated) {
            defer { continuation.finish() }
            let duration = await AVAssetLoader.durationSeconds(of: asset)
            guard duration > 0 else { return }

            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = thumbnailSize
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.2, preferredTimescale: 600)
            generator.apertureMode = .productionAperture
            defer { generator.cancelAllCGImageGeneration() }

            let times = evenlySpread(keyframeTimes, count: max(2, maxThumbnails), duration: duration)
                .map { CMTime(seconds: $0, preferredTimescale: 600) }
            var batch: [KeyframeThumbnail] = []
            for await result in generator.images(for: times) {
                if Task.isCancelled { return }
                guard case .success(let time, let image, _) = result else { continue }
                batch.append(KeyframeThumbnail(time: time.seconds, image: NSImage(cgImage: convertToSRGBSimple(image) ?? image, size: .zero)))
                guard batch.count >= batchSize else { continue }
                continuation.yield(batch)
                batch = []
            }
            if !batch.isEmpty { continuation.yield(batch) }
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}
