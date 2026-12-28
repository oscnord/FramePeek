import AppKit

/// From black through purple and orange to pale yellow, a little brighter with every step
public let spectrogramColors: [SIMD3<UInt8>] = {
    let stops: [SIMD3<Double>] = [[0, 0, 4], [28, 16, 68], [79, 18, 123], [129, 37, 129], [181, 54, 122], [229, 80, 100], [251, 135, 97], [254, 194, 135], [252, 253, 191]]
    return (0...255).map { level in
        let position = Double(level) / 255 * Double(stops.count - 1)
        let index = min(Int(position), stops.count - 2)
        return SIMD3<UInt8>(stops[index] + (stops[index + 1] - stops[index]) * (position - Double(index)))
    }
}()

public func spectrogramImage(_ scope: AudioScope) -> CGImage? {
    let rows = AudioScope.rows, columns = scope.spectrogram.count / rows
    guard columns > 0 else { return nil }
    var pixels = [UInt8](repeating: 255, count: columns * rows * 4)
    for column in 0..<columns {
        for row in 0..<rows {
            let color = spectrogramColors[Int(scope.spectrogram[column * rows + row])]
            let pixel = ((rows - 1 - row) * columns + column) * 4
            pixels[pixel] = color.x
            pixels[pixel + 1] = color.y
            pixels[pixel + 2] = color.z
        }
    }
    guard let provider = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    return CGImage(
        width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4, space: space,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
        decode: nil, shouldInterpolate: true, intent: .defaultIntent
    )
}

func pngData(_ image: CGImage) -> Data? {
    NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
}
