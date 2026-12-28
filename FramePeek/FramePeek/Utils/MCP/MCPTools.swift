import AVFoundation

enum MCPToolError: LocalizedError {
    case unknownTool
    case invalidArguments(String)
    case fileNotFound(String)
    case analysisFailed(String)

    var errorDescription: String? {
        switch self {
        case .unknownTool: return "Unknown tool"
        case .invalidArguments(let detail): return "Invalid arguments: \(detail)"
        case .fileNotFound(let path): return "File not found: \(path)"
        case .analysisFailed(let detail): return "Analysis failed: \(detail)"
        }
    }
}

enum MCPTools {

    static let analysisKinds = ["metadata", "bitrate", "gop", "waveform", "sync", "keyframes", "color", "loudness", "channels", "atmos"]

    static var definitions: [JSONValue] {
        [analyzeMediaDefinition, mediaSummaryDefinition, audioSpectrogramDefinition, inspectContainerDefinition, inspectHLSLadderDefinition]
    }

    private static let pathProperty: JSONValue = .object([
        "type": .string("string"),
        "description": .string("Absolute path to the media file"),
    ])

    private static let audioTrackProperty: JSONValue = .object([
        "type": .string("integer"),
        "minimum": .number(1),
        "description": .string("Audio track to measure, counted from 1 like the index in the metadata. Defaults to 1"),
    ])

    private static let analyzeMediaDefinition: JSONValue = .object([
                "name": .string("analyze_media"),
                "description": .string("Run selected analyses on a local video or audio file and return the full structured result (metadata, per-second bitrate samples, GOP structure, audio waveforms, A/V sync, keyframe times, color, EBU R128 loudness, channel levels with stereo correlation, Dolby Atmos object positions). Atmos positions go from 0 at the left (x) and front (y) to 1 at the right and back; z is 0 at ear level, 1 at the ceiling and -1 at the floor; how loud an object is isn't known. The result has no atmos when the track isn't Dolby Atmos."),
                "inputSchema": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "path": pathProperty,
                        "include": .object([
                            "type": .string("array"),
                            "items": .object([
                                "type": .string("string"),
                                "enum": .array(analysisKinds.map { .string($0) }),
                            ]),
                            "description": .string("Analyses to run; defaults to [\"metadata\"]"),
                        ]),
                        "audio_track": audioTrackProperty,
                        "atmos_time": .object([
                            "type": .string("number"),
                            "description": .string("Time in seconds to give the Atmos positions for. Defaults to when the most objects are above the listener"),
                        ]),
                        "max_samples": .object([
                            "type": .string("number"),
                            "description": .string("Maximum bitrate samples (1-20000). Defaults to 200, which keeps results compact; raise it only when you need fine-grained data"),
                        ]),
                    ]),
                    "required": .array([.string("path")]),
                ]),
            ])

    private static let mediaSummaryDefinition: JSONValue = .object([
        "name": .string("media_summary"),
        "description": .string("Cheap first call: container, codec and profile, resolution, frame rate, duration, HDR format, audio tracks (and which are Dolby Atmos), and overall bitrate of a local video or audio file. For files with only audio the resolution and frame rate are N/A."),
        "inputSchema": .object([
            "type": .string("object"),
            "properties": .object(["path": pathProperty]),
            "required": .array([.string("path")]),
        ]),
    ])

    private static let audioSpectrogramDefinition: JSONValue = .object([
        "name": .string("audio_spectrogram"),
        "description": .string("Picture of the pitch of an audio track over time, for spotting hum, dropouts and earlier lossy compression (a sharp edge near the top). Time runs from left to right over the whole file, pitch from 0 Hz at the bottom to the frequency given in the text at the top, and level from black (-120 dB) to pale yellow (0 dB)."),
        "inputSchema": .object([
            "type": .string("object"),
            "properties": .object(["path": pathProperty, "audio_track": audioTrackProperty]),
            "required": .array([.string("path")]),
        ]),
    ])

    private static let inspectContainerDefinition: JSONValue = .object([
        "name": .string("inspect_container"),
        "description": .string("Parse the MP4/MOV/CMAF atom tree of a local media file: fourCC, size, and offset per box, nested children capped at 50 per node."),
        "inputSchema": .object([
            "type": .string("object"),
            "properties": .object(["path": pathProperty]),
            "required": .array([.string("path")]),
        ]),
    ])

    private static let inspectHLSLadderDefinition: JSONValue = .object([
        "name": .string("inspect_hls_ladder"),
        "description": .string("QC an HLS ladder from a multivariant playlist (local path or http(s) URL): per-variant declared vs measured bitrates, segment duration compliance, cross-variant keyframe alignment, codec verification, and DRM detection, returned as severity-graded findings."),
        "inputSchema": .object([
            "type": .string("object"),
            "properties": .object([
                "url": .object([
                    "type": .string("string"),
                    "description": .string("Absolute path or http(s) URL to a .m3u8 playlist"),
                ]),
            ]),
            "required": .array([.string("url")]),
        ]),
    ])

    /// - Returns: The content of the tool result
    static func call(name: String, arguments: JSONValue) async -> Result<[JSONValue], Error> {
        do {
            switch name {
            case "analyze_media": return .success([text(try await analyzeMedia(arguments))])
            case "media_summary": return .success([text(try await mediaSummary(arguments))])
            case "audio_spectrogram": return .success(try await audioSpectrogram(arguments))
            case "inspect_container": return .success([text(try await inspectContainer(arguments))])
            case "inspect_hls_ladder": return .success([text(try await inspectHLSLadder(arguments))])
            default: return .failure(MCPToolError.unknownTool)
            }
        } catch {
            return .failure(error)
        }
    }

    static func text(_ text: String) -> JSONValue {
        .object(["type": .string("text"), "text": .string(text)])
    }

    // MARK: - Tools

    private struct AnalyzeMediaParams: Decodable {
        let path: String
        let include: [String]?
        let max_samples: Int?
        let audio_track: Int?
        let atmos_time: Double?
    }

    private static func analyzeMedia(_ arguments: JSONValue) async throws -> String {
        let params: AnalyzeMediaParams = try decode(arguments)
        let url = try validatedFileURL(params.path)

        let include = Set(params.include ?? ["metadata"])
        if let unknown = include.first(where: { !analysisKinds.contains($0) }) {
            throw MCPToolError.invalidArguments("Unknown analysis kind \"\(unknown)\"; expected one of \(analysisKinds.joined(separator: ", "))")
        }

        let options = AnalysisOptions(
            includeMetadata: include.contains("metadata"),
            includeBitrate: include.contains("bitrate"),
            includeGOP: include.contains("gop"),
            includeWaveform: include.contains("waveform"),
            includeSync: include.contains("sync"),
            includeColor: include.contains("color"),
            includeKeyframes: include.contains("keyframes"),
            includeLoudness: include.contains("loudness"),
            includeChannels: include.contains("channels"),
            includeAtmos: include.contains("atmos"),
            audioTrack: params.audio_track ?? 1,
            atmosTime: params.atmos_time,
            maxSamples: min(max(params.max_samples ?? 200, 1), 20_000),
            gopDetectFrameTypes: false  // one entry per frame is too much for a tool result
        )

        do {
            let result = try await AnalysisEngine().analyze(url: url, options: options)
            return try encodeJSON(result)
        } catch {
            throw MCPToolError.analysisFailed(error.localizedDescription)
        }
    }

    private struct PathParams: Decodable {
        let path: String
    }

    private struct MediaSummary: Encodable {
        let container: String?
        let codec: String
        let codecProfile: String?
        let resolution: String
        let frameRate: String
        let durationSeconds: Double?
        let hdrFormat: String?
        let overallBitrate: String
        let audioTracks: [AudioSummary]

        struct AudioSummary: Encodable {
            let codec: String
            let channels: Int
            let channelLayout: String
            let sampleRateHz: Double
            let language: String?
            let isDolbyAtmos: Bool
        }
    }

    private static func mediaSummary(_ arguments: JSONValue) async throws -> String {
        let params: PathParams = try decode(arguments)
        let url = try validatedFileURL(params.path)

        let result: AnalysisResult
        do {
            result = try await AnalysisEngine().analyze(url: url, options: AnalysisOptions(includeMetadata: true))
        } catch {
            throw MCPToolError.analysisFailed(error.localizedDescription)
        }
        guard let info = result.metadata else {
            throw MCPToolError.analysisFailed("No metadata could be extracted")
        }

        let summary = MediaSummary(
            container: info.containerFormat,
            codec: info.codec,
            codecProfile: info.codecProfile,
            resolution: info.resolution,
            frameRate: info.frameRate,
            durationSeconds: Double(info.duration.split(separator: " ").first.map(String.init) ?? ""),
            hdrFormat: info.hdrFormat,
            overallBitrate: info.overallBitrate,
            audioTracks: info.audioTracks.map {
                MediaSummary.AudioSummary(
                    codec: $0.codec,
                    channels: $0.channels,
                    channelLayout: $0.channelLayout,
                    sampleRateHz: $0.sampleRateHz,
                    language: $0.languageCode,
                    isDolbyAtmos: $0.hasAtmosObjects
                )
            }
        )
        return try encodeJSON(summary)
    }

    private struct AudioTrackParams: Decodable {
        let path: String
        let audio_track: Int?
    }

    private static func audioSpectrogram(_ arguments: JSONValue) async throws -> [JSONValue] {
        let params: AudioTrackParams = try decode(arguments)
        let asset = AVAssetLoader.asset(at: try validatedFileURL(params.path))
        let tracks = await AVAssetLoader.tracks(of: asset, mediaType: .audio)
        let number = params.audio_track ?? 1
        guard number >= 1, number <= tracks.count else {
            throw MCPToolError.analysisFailed(AnalysisError.missingAudioTrack(number, count: tracks.count).localizedDescription)
        }

        let duration = await AVAssetLoader.durationSeconds(of: asset)
        var last: AudioUpdate?
        for await update in analyzeAudio(asset: asset, track: tracks[number - 1], scopeDuration: duration) { last = update }
        guard let last, let scope = last.scope, let png = spectrogramImage(scope).flatMap(pngData) else {
            throw MCPToolError.analysisFailed("The audio could not be decoded")
        }

        let seconds = duration * Double(scope.spectrogram.count / AudioScope.rows) / Double(scope.columns)
        let note = last.isFinished ? "" : ". The track could only be read in part"
        return [
            text(String(format: "Audio track %d from 0 to %.2f s, 0 to %.0f Hz", number, seconds, scope.maxFrequency) + note),
            .object(["type": .string("image"), "data": .string(png.base64EncodedString()), "mimeType": .string("image/png")]),
        ]
    }

    private struct AtomSummary: Encodable {
        let fourCC: String
        let size: UInt64
        let offset: UInt64
        let children: [AtomSummary]
        let truncated: Bool
    }

    private struct ContainerSummary: Encodable {
        let format: String
        let fileSize: UInt64
        let isFragmented: Bool
        let atoms: [AtomSummary]
    }

    private static func inspectContainer(_ arguments: JSONValue) async throws -> String {
        let params: PathParams = try decode(arguments)
        let url = try validatedFileURL(params.path)

        guard let result = await ContainerParser.parse(url: url) else {
            throw MCPToolError.analysisFailed("Not a parseable MP4/MOV/CMAF container")
        }

        let summary = ContainerSummary(
            format: result.format.rawValue,
            fileSize: result.fileSize,
            isFragmented: result.isFragmented,
            atoms: result.atoms.map(summarize)
        )
        return try encodeJSON(summary)
    }

    private static func summarize(_ atom: ContainerAtom) -> AtomSummary {
        AtomSummary(
            fourCC: atom.fourCC,
            size: atom.size,
            offset: atom.offset,
            children: atom.children.prefix(50).map(summarize),
            truncated: atom.children.count > 50
        )
    }

    private struct HLSLadderParams: Decodable {
        let url: String
    }

    private struct LadderVariantSummary: Encodable {
        let uri: String
        let declaredBandwidth: Int
        let declaredAverageBandwidth: Int?
        let resolution: String?
        let frameRate: Double?
        let codecs: [String]
        let measuredPeakBitrate: Double?
        let measuredAverageBitrate: Double?
        let segmentCount: Int?
        let averageSegmentDuration: Double?
        let isDRMProtected: Bool
    }

    private struct LadderSummary: Encodable {
        let sourceURL: String
        let isVOD: Bool
        let variants: [LadderVariantSummary]
        let findings: [StreamingFinding]
    }

    private static func inspectHLSLadder(_ arguments: JSONValue) async throws -> String {
        let params: HLSLadderParams = try decode(arguments)

        let url: URL
        if params.url.hasPrefix("http://") || params.url.hasPrefix("https://") {
            guard let remote = URL(string: params.url) else {
                throw MCPToolError.invalidArguments("Not a valid URL: \(params.url)")
            }
            url = remote
        } else {
            url = try validatedFileURL(params.url)
        }

        var analysis: StreamingLadderAnalysis?
        for await progress in analyzeHLSLadder(url: url) {
            if let result = progress.result {
                analysis = result
            }
        }
        guard let analysis else {
            throw MCPToolError.analysisFailed("Ladder analysis produced no result")
        }

        let summary = LadderSummary(
            sourceURL: analysis.sourceURL,
            isVOD: analysis.isVOD,
            variants: analysis.variants.map { variant in
                LadderVariantSummary(
                    uri: variant.uri,
                    declaredBandwidth: variant.declaredBandwidth,
                    declaredAverageBandwidth: variant.declaredAverageBandwidth,
                    resolution: variant.resolutionWidth.flatMap { w in
                        variant.resolutionHeight.map { h in "\(w)x\(h)" }
                    },
                    frameRate: variant.frameRate,
                    codecs: variant.codecs,
                    measuredPeakBitrate: variant.measuredPeakBitrate,
                    measuredAverageBitrate: variant.measuredAverageBitrate,
                    segmentCount: variant.segmentStats?.count,
                    averageSegmentDuration: variant.segmentStats?.averageDuration,
                    isDRMProtected: variant.isDRMProtected
                )
            },
            findings: analysis.findings
        )
        return try encodeJSON(summary)
    }

    // MARK: - Helpers

    private static func decode<T: Decodable>(_ arguments: JSONValue) throws -> T {
        do {
            let data = try JSONEncoder().encode(arguments)
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw MCPToolError.invalidArguments(String(describing: error))
        }
    }

    private static func validatedFileURL(_ path: String) throws -> URL {
        guard path.hasPrefix("/") else {
            throw MCPToolError.invalidArguments("path must be absolute")
        }
        guard FileManager.default.isReadableFile(atPath: path) else {
            throw MCPToolError.fileNotFound(path)
        }
        return URL(fileURLWithPath: path)
    }

    private static func encodeJSON<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        guard let text = String(data: data, encoding: .utf8) else {
            throw MCPToolError.analysisFailed("Result could not be encoded as UTF-8")
        }
        return text
    }
}
