import Foundation

/// Protocol for reporting analysis progress
protocol ProgressReporter: Sendable {
    func reportStart(file: String)
    func reportPhase(_ phase: String, file: String)
    func reportComplete(file: String)
    func reportError(file: String, error: Error)
}
