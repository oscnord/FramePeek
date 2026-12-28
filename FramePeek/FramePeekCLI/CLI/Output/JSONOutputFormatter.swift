import Foundation
import FramePeekCore

/// Formats analysis results as JSON
struct JSONOutputFormatter: OutputFormatter {
    let pretty: Bool
    
    func format(results: [FileAnalysisResult]) throws -> String {
        let output = CLIOutput(
            version: "1.0",
            generatedAt: ISO8601DateFormatter().string(from: Date.now),
            files: results.map { CLIFileOutput(path: $0.path, error: $0.error, result: $0.result) }
        )
        
        let encoder = JSONEncoder()
        if pretty {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        }
        encoder.dateEncodingStrategy = .iso8601
        
        let data = try encoder.encode(output)
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}

// MARK: - CLI Output Models

struct CLIOutput: Encodable {
    let version: String
    let generatedAt: String
    let files: [CLIFileOutput]
}

/// The analysis result with the path as given on the command line, or the error
struct CLIFileOutput: Encodable {
    let path: String
    let error: String?
    let result: AnalysisResult?

    private enum CodingKeys: String, CodingKey {
        case path, error
    }

    func encode(to encoder: Encoder) throws {
        try result?.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(path, forKey: .path)
        try container.encodeIfPresent(error, forKey: .error)
    }
}
