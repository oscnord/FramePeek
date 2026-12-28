import Foundation

/// Reports progress to stderr for TTY output
struct TTYProgressReporter: ProgressReporter {
    let verbose: Bool
    private let stderr = FileHandle.standardError
    
    func reportStart(file: String) {
        write("Analyzing: \(file)\n")
    }
    
    func reportPhase(_ phase: String, file: String) {
        guard verbose else { return }
        write("  \(URL(fileURLWithPath: file).lastPathComponent): \(phase)\n")
    }
    
    func reportComplete(file: String) {
        write("  Complete: \(URL(fileURLWithPath: file).lastPathComponent)\n")
    }
    
    func reportError(file: String, error: Error) {
        write("  Error: \(error.localizedDescription)\n")
    }
    
    private func write(_ string: String) {
        if let data = string.data(using: .utf8) {
            stderr.write(data)
        }
    }
}
