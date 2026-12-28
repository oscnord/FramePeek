import AVFoundation
import CoreMedia

/// Picture types (I/P/B) of the given frames, or nil when the codec is not supported.
///
/// Reads only the slice headers of each frame, so one group of pictures costs
/// a few kilobytes whatever the bitrate.
public func loadFrameTypes(of frames: ArraySlice<IndexedFrame>, in asset: AVURLAsset) async -> [FrameType]? {
    guard let track = await AVAssetLoader.firstTrack(of: asset, mediaType: .video),
          let description = await AVAssetLoader.firstFormatDescription(of: track),
          let parser = FrameTypeParser(description) else { return nil }

    let file = try? FileHandle(forReadingFrom: asset.url)
    defer { try? file?.close() }

    return frames.map { frame in
        let type = frame.type ?? frameType(of: frame, in: file, parser: parser)
        return type == .unknown && frame.isKeyframe ? .i : type
    }
}

private func frameType(of frame: IndexedFrame, in file: FileHandle?, parser: FrameTypeParser) -> FrameType {
    guard let file, let start = frame.fileOffset, !Task.isCancelled else { return .unknown }
    return parser.frameType(frameSize: Int(frame.size)) { offset, buffer in
        pread(file.fileDescriptor, buffer.baseAddress, buffer.count, off_t(start) + off_t(offset))
    }
}

/// Finds the picture type of H.264 and HEVC frames made of length-prefixed NAL units
struct FrameTypeParser {
    private enum Codec {
        case h264
        case hevc
        case intraOnly
    }

    /// Copies bytes at an offset within the frame and returns how many it copied
    typealias ByteSource = (_ offset: Int, _ buffer: UnsafeMutableRawBufferPointer) -> Int

    /// Enough for a length prefix, a NAL header and the first slice header fields
    private static let headerBytes = 64

    private let codec: Codec
    private let nalLengthSize: Int

    init?(_ description: CMFormatDescription) {
        var lengthSize: Int32 = 0
        if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            description, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
            parameterSetCountOut: nil, nalUnitHeaderLengthOut: &lengthSize
        ) == noErr {
            codec = .h264
        } else if CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
            description, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
            parameterSetCountOut: nil, nalUnitHeaderLengthOut: &lengthSize
        ) == noErr {
            codec = .hevc
        } else if intraOnlyCodecs.contains(fourCCToString(CMFormatDescriptionGetMediaSubType(description))) {
            codec = .intraOnly
        } else {
            return nil
        }
        nalLengthSize = Int(lengthSize)
    }

    /// The type that describes the whole picture: B if any slice is B, else P if
    /// any slice is P. A picture is only I when every slice is.
    func frameType(frameSize: Int, read: ByteSource) -> FrameType {
        guard codec != .intraOnly else { return .i }
        var slices: Set<FrameType> = []

        withUnsafeTemporaryAllocation(byteCount: Self.headerBytes, alignment: 1) { buffer in
            var offset = 0
            while offset + nalLengthSize < frameSize {
                let count = read(offset, UnsafeMutableRawBufferPointer(rebasing: buffer[..<min(buffer.count, frameSize - offset)]))
                guard count > nalLengthSize else { return }

                let nalLength = buffer[..<nalLengthSize].reduce(0) { $0 << 8 | Int($1) }
                guard nalLength > 0 else { return }

                let nal = buffer[nalLengthSize..<min(count, nalLengthSize + nalLength)]
                if let type = codec == .h264 ? h264SliceType(nal) : hevcSliceType(nal) { slices.insert(type) }
                offset += nalLengthSize + nalLength
            }
        }
        return [.b, .p, .i].first(where: slices.contains) ?? .unknown
    }

    private func h264SliceType(_ nal: Slice<UnsafeMutableRawBufferPointer>) -> FrameType? {
        guard let header = nal.first else { return nil }
        if header & 0x1F == 5 { return .i }
        guard header & 0x1F == 1 else { return nil }

        var reader = BitReader(removingEmulationPrevention(from: nal), byteOffset: 1)
        guard reader.readUE() != nil, let sliceType = reader.readUE() else { return nil }  // first_mb_in_slice, slice_type
        switch sliceType % 5 {
        case 1: return .b
        case 2, 4: return .i
        default: return .p
        }
    }

    private func hevcSliceType(_ nal: Slice<UnsafeMutableRawBufferPointer>) -> FrameType? {
        guard nal.count > 2, let header = nal.first else { return nil }
        let nalType = header >> 1 & 0x3F
        let layer = (header & 1) << 5 | nal[nal.startIndex + 1] >> 3
        guard layer == 0 else { return nil }  // the second eye of spatial video
        if (16...21).contains(nalType) { return .i }
        guard nalType <= 9 else { return nil }

        // Later segments start with an address whose width needs the SPS,
        // so only the first segment of a picture is read
        var reader = BitReader(removingEmulationPrevention(from: nal), byteOffset: 2)
        guard reader.readBit() == 1, reader.readUE() != nil else { return nil }  // slice_pic_parameter_set_id
        switch reader.readUE() {
        case 0: return .b
        case 1: return .p
        case 2: return .i
        default: return nil
        }
    }
}

private func removingEmulationPrevention(from nal: Slice<UnsafeMutableRawBufferPointer>) -> [UInt8] {
    var bytes: [UInt8] = []
    bytes.reserveCapacity(nal.count)
    var zeros = 0
    for byte in nal {
        if zeros >= 2, byte == 3 {
            zeros = 0
            continue
        }
        bytes.append(byte)
        zeros = byte == 0 ? zeros + 1 : 0
    }
    return bytes
}

private let intraOnlyCodecs: Set<String> = [
    "apch", "apcn", "apcs", "apco", "ap4h", "ap4x",  // ProRes
    "aprn", "aprh",                                  // ProRes RAW
    "AVdn", "AVdh",                                  // DNxHD, DNxHR
    "mjpa", "mjpb", "jpeg",                          // Motion JPEG
    "dvc ", "dvcp", "dvpp",                          // DV
    "raw ", "v210",                                  // Uncompressed
    "CFHD",                                          // CineForm
    "mjp2"                                           // JPEG 2000
]
