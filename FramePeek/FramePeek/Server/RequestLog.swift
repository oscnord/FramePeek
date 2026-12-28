import Foundation
import Observation

/// A single logged API request
struct RequestLogEntry: Identifiable, Sendable {
    let id: UUID
    let timestamp: Date
    let method: String
    let path: String
    let statusCode: Int
    let duration: TimeInterval
    let isWebhook: Bool
    let webhookAttempts: Int?
    let webhookError: String?
    
    init(
        method: String,
        path: String,
        statusCode: Int,
        duration: TimeInterval,
        isWebhook: Bool = false,
        webhookAttempts: Int? = nil,
        webhookError: String? = nil
    ) {
        self.id = UUID()
        self.timestamp = Date.now
        self.method = method
        self.path = path
        self.statusCode = statusCode
        self.duration = duration
        self.isWebhook = isWebhook
        self.webhookAttempts = webhookAttempts
        self.webhookError = webhookError
    }
    
    /// Formatted timestamp
    var timeString: String {
        Self.timeFormatter.string(from: timestamp)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
    
    /// Formatted duration
    var durationString: String {
        if duration < 0.001 {
            return "<1ms"
        } else if duration < 1 {
            return String(format: "%.0fms", duration * 1000)
        } else {
            return String(format: "%.2fs", duration)
        }
    }
    
    /// Status code category
    var statusCategory: StatusCategory {
        switch statusCode {
        case 200..<300: return .success
        case 400..<500: return .clientError
        case 500..<600: return .serverError
        default: return .other
        }
    }
    
    enum StatusCategory {
        case success
        case clientError
        case serverError
        case other
    }
}

/// Manages the request log with a fixed capacity
@MainActor
@Observable
final class RequestLogger {
    private(set) var entries: [RequestLogEntry] = []
    
    let maxEntries: Int
    
    init(maxEntries: Int = 20) {
        self.maxEntries = maxEntries
    }
    
    /// Log a new request
    func log(_ entry: RequestLogEntry) {
        entries.insert(entry, at: 0)
        
        // Trim to max entries
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
    }
    
    /// Log a request with parameters
    func log(
        method: String,
        path: String,
        statusCode: Int,
        duration: TimeInterval
    ) {
        let entry = RequestLogEntry(
            method: method,
            path: path,
            statusCode: statusCode,
            duration: duration
        )
        log(entry)
    }
    
    /// Clear all entries
    func clear() {
        entries.removeAll()
    }
    
    /// Log a webhook delivery attempt
    func logWebhook(
        url: String,
        success: Bool,
        attempts: Int,
        statusCode: Int?,
        error: String?
    ) {
        let entry = RequestLogEntry(
            method: "HOOK",
            path: url,
            statusCode: statusCode ?? (success ? 200 : 0),
            duration: 0,
            isWebhook: true,
            webhookAttempts: attempts,
            webhookError: error
        )
        log(entry)
    }
}
