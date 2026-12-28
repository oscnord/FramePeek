import Foundation

/// Silent progress reporter that outputs nothing
struct QuietProgressReporter: ProgressReporter {
    func reportStart(file: String) {}
    func reportPhase(_ phase: String, file: String) {}
    func reportComplete(file: String) {}
    func reportError(file: String, error: Error) {}
}
