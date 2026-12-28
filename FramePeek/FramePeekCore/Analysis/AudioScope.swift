import Accelerate

/// What an audio track looks like beyond its loudness: pitch over time, the level of every channel, and how alike left and right are
public struct AudioScope: Sendable {
    public struct ChannelLevel: Sendable {
        public let peakDB: Double
        public let averageDB: Double
        /// Lossy codecs leave a trace of noise in an empty channel
        public var isSilent: Bool { peakDB < -80 }
    }

    public static let rows = 256
    /// Quietest level that is drawn
    public static let floorDB = -120.0

    /// Column by column from the start, each with `rows` levels from the lowest pitch up: 0 is `floorDB`, 255 is full scale
    public internal(set) var spectrogram: [UInt8] = []
    /// Number of columns when the whole track has been read
    public let columns: Int
    public let maxFrequency: Double
    public internal(set) var channels: [ChannelLevel] = []
    /// One value per column from -1, opposite, to 1, the same. Only for two channels, `nan` where it is silent
    public internal(set) var correlation: [Float] = []
}

/// Feed it all samples of a track in order
final class AudioScopeMeter {
    private static let size = 2048
    private static let half = size / 2

    private let channelCount: Int
    private let framesPerColumn: Double
    private let startFrame: Double
    private let setup = vDSP_create_fftsetup(vDSP_Length(log2(Float(size))), FFTRadix(kFFTRadix2))!
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)

    private(set) var scope: AudioScope
    private var block: [Float]
    private var blockFill = 0
    private var framesRead = 0

    private var column = 0
    private var columnPower = [Float](repeating: 0, count: half)
    private var columnBlocks = 0
    private var columnProducts: (cross: Float, left: Float, right: Float) = (0, 0, 0)

    private var energies: [Double]
    private var peaks: [Float]

    private var windowed = [Float](repeating: 0, count: size)
    private var real = [Float](repeating: 0, count: half)
    private var imaginary = [Float](repeating: 0, count: half)
    private var power = [Float](repeating: 0, count: half)

    /// - Parameters:
    ///   - duration: of the file, which the columns cover
    ///   - start: when the track begins in it
    init(sampleRate: Double, channelCount: Int, duration: Double, start: Double) {
        startFrame = start * sampleRate
        self.channelCount = channelCount
        let blocks = Int(duration * sampleRate) / Self.size
        let columns = min(max(blocks, 1), 1000)
        framesPerColumn = max(duration * sampleRate, 1) / Double(columns)
        scope = AudioScope(columns: columns, maxFrequency: sampleRate / 2)
        block = [Float](repeating: 0, count: Self.size * channelCount)
        energies = [Double](repeating: 0, count: channelCount)
        peaks = [Float](repeating: 0, count: channelCount)
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    func process(_ samples: UnsafeBufferPointer<Float>) {
        guard let start = samples.baseAddress else { return }
        let frames = samples.count / channelCount
        var read = 0
        while read < frames {
            let count = min(Self.size - blockFill, frames - read)
            block.withUnsafeMutableBufferPointer {
                ($0.baseAddress! + blockFill * channelCount).update(from: start + read * channelCount, count: count * channelCount)
            }
            blockFill += count
            read += count
            if blockFill == Self.size { finishBlock() }
        }
    }

    /// Levels so far
    func current() -> AudioScope {
        scope.channels = zip(peaks, energies).map {
            .init(peakDB: 20 * log10(Double($0)), averageDB: 10 * log10($1 / Double(max(framesRead, 1))))
        }
        return scope
    }

    func finish() -> AudioScope {
        if blockFill > 0 {
            vDSP.clear(&block[(blockFill * channelCount)...])
            finishBlock()
        }
        if columnBlocks > 0 { finishColumn() }
        return current()
    }

    private func finishBlock() {
        let target = min(Int((startFrame + Double(framesRead)) / framesPerColumn), scope.columns - 1)
        while column < target { finishColumn() }

        block.withUnsafeBufferPointer { samples in
            let base = samples.baseAddress!
            let stride = vDSP_Stride(channelCount), count = vDSP_Length(Self.size)
            for channel in 0..<channelCount {
                var energy: Float = 0, peak: Float = 0
                vDSP_svesq(base + channel, stride, &energy, count)
                vDSP_maxmgv(base + channel, stride, &peak, count)
                guard energy.isFinite else { continue }
                energies[channel] += Double(energy)
                peaks[channel] = max(peaks[channel], peak)
                if channel == 0 { columnProducts.left += energy }
                if channel == 1 { columnProducts.right += energy }
                if energy > 0 { addSpectrum(base + channel, stride: stride) }
            }
            guard channelCount == 2 else { return }
            var cross: Float = 0
            vDSP_dotpr(base, stride, base + 1, stride, &cross, count)
            if cross.isFinite { columnProducts.cross += cross }
        }
        columnBlocks += 1
        framesRead += blockFill
        blockFill = 0
    }

    private func addSpectrum(_ samples: UnsafePointer<Float>, stride: vDSP_Stride) {
        vDSP_vmul(samples, stride, window, 1, &windowed, 1, vDSP_Length(Self.size))
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                windowed.withUnsafeBytes {
                    vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(Self.half))
                }
                vDSP_fft_zrip(setup, &split, 1, vDSP_Length(log2(Float(Self.size))), FFTDirection(FFT_FORWARD))
                split.imagp[0] = 0
                vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(Self.half))
            }
        }
        vDSP.add(columnPower, power, result: &columnPower)
    }

    private func finishColumn() {
        // A full scale tone gives half the size times the window's average of a half, doubled by zrip
        let fullScale = pow(Float(Self.size) / 2, 2)
        let scale = 1 / (fullScale * Float(max(columnBlocks, 1) * channelCount))
        let perRow = Self.half / AudioScope.rows
        for row in 0..<AudioScope.rows {
            let loudest = vDSP.maximum(columnPower[(row * perRow)..<((row + 1) * perRow)])
            let level = 10 * log10(loudest * scale + 1e-20)
            scope.spectrogram.append(UInt8(min(max((level / Float(-AudioScope.floorDB) + 1) * 255, 0), 255)))
        }
        if channelCount == 2 {
            let energy = (columnProducts.left * columnProducts.right).squareRoot()
            scope.correlation.append(energy > 1e-6 ? columnProducts.cross / energy : .nan)
        }
        vDSP.clear(&columnPower)
        columnBlocks = 0
        columnProducts = (0, 0, 0)
        column += 1
    }
}
