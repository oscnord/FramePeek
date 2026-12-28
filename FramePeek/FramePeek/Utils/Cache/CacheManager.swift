import Foundation
import CryptoKit
import Observation

// MARK: - Cache Configuration

private enum CacheConfig {
    static let waveformVersion = 4 // Bumped - new Accelerate-based waveform extractor
    static let maxCacheSizeBytes: Int64 = 1_073_741_824 // 1 GB
    static let cacheDirectoryName = "FramePeek"
    static let waveformSubdirectory = "Waveforms"
    static let waveformFileExtension = "waveform"
}

// MARK: - Generic In-Memory LRU

/// Bounded in-memory LRU cache. Most-recently-used at the tail of `accessOrder`.
public struct LRUCache<Key: Hashable, Value> {
    private var storage: [Key: Value] = [:]
    private var accessOrder: [Key] = []
    public let capacity: Int

    public init(capacity: Int) {
        precondition(capacity > 0, "LRUCache capacity must be positive")
        self.capacity = capacity
    }

    public var keys: Dictionary<Key, Value>.Keys { storage.keys }

    public mutating func get(_ key: Key) -> Value? {
        guard let value = storage[key] else { return nil }
        promote(key)
        return value
    }

    public mutating func set(_ key: Key, _ value: Value) {
        storage[key] = value
        promote(key)
        while accessOrder.count > capacity {
            let evicted = accessOrder.removeFirst()
            storage.removeValue(forKey: evicted)
        }
    }

    public mutating func removeAll() {
        storage.removeAll()
        accessOrder.removeAll()
    }

    private mutating func promote(_ key: Key) {
        if let existingIndex = accessOrder.firstIndex(of: key) {
            accessOrder.remove(at: existingIndex)
        }
        accessOrder.append(key)
    }
}

// MARK: - Cached Data Structures

public struct CachedWaveformData: Codable {
    public let version: Int
    public let samples: [WaveformSample]
    public let isPartial: Bool
    public let partialDurationSeconds: Double?
    public let createdAt: Date
}

// MARK: - Cache Manager

@MainActor
@Observable
public final class CacheManager {
    public static let shared = CacheManager()

    public private(set) var currentCacheSize: Int64 = 0
    public private(set) var isCalculatingSize: Bool = false

    private let fileManager = FileManager.default

    private var cacheBaseURL: URL? {
        fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(CacheConfig.cacheDirectoryName)
    }

    private var waveformCacheURL: URL? {
        cacheBaseURL?.appendingPathComponent(CacheConfig.waveformSubdirectory)
    }

    private init() {
        createCacheDirectoriesIfNeeded()
        Task {
            await recalculateCacheSize()
        }
    }

    // MARK: - Directory Management

    private func createCacheDirectoriesIfNeeded() {
        guard let cacheBaseURL, let waveformCacheURL else { return }
        try? fileManager.createDirectory(at: waveformCacheURL, withIntermediateDirectories: true)

        // Written by versions up to 1.5
        for name in ["GOPAnalysis", "GOPFrameDetails"] {
            try? fileManager.removeItem(at: cacheBaseURL.appendingPathComponent(name))
        }
    }

    // MARK: - Cache Key Generation

    /// Generate a unique cache key based on file path, modification date, size, and cache version
    public func cacheKey(for url: URL) async -> String? {
        do {
            let resourceValues = try url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            guard let modDate = resourceValues.contentModificationDate,
                  let fileSize = resourceValues.fileSize else {
                return nil
            }

            let input = "\(url.path)|\(modDate.timeIntervalSince1970)|\(fileSize)|\(CacheConfig.waveformVersion)"
            let hash = SHA256.hash(data: Data(input.utf8))
            return hash.compactMap { String(format: "%02x", $0) }.joined()
        } catch {
            return nil
        }
    }

    // MARK: - Waveform Cache

    public func loadWaveformCache(for url: URL) async -> CachedWaveformData? {
        guard let key = await cacheKey(for: url),
              let cacheURL = waveformCacheURL else { return nil }

        let fileURL = cacheURL.appendingPathComponent("\(key).\(CacheConfig.waveformFileExtension)")

        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }

        do {
            let cached = try await Self.readPlist(CachedWaveformData.self, from: fileURL)

            // Version check
            guard cached.version == CacheConfig.waveformVersion else {
                try? fileManager.removeItem(at: fileURL)
                return nil
            }

            return cached
        } catch {
            try? fileManager.removeItem(at: fileURL)
            return nil
        }
    }

    public func saveWaveformCache(
        for url: URL,
        samples: [WaveformSample],
        isPartial: Bool = false,
        partialDurationSeconds: Double? = nil
    ) async {
        guard let key = await cacheKey(for: url),
              let cacheURL = waveformCacheURL else { return }

        let cached = CachedWaveformData(
            version: CacheConfig.waveformVersion,
            samples: samples,
            isPartial: isPartial,
            partialDurationSeconds: partialDurationSeconds,
            createdAt: Date.now
        )

        let fileURL = cacheURL.appendingPathComponent("\(key).\(CacheConfig.waveformFileExtension)")

        do {
            try await Self.writePlist(cached, to: fileURL)
            await enforceLimitAndRecalculateSize()
        } catch {
            // Cache write failed - not critical
        }
    }

    // MARK: - Cache Size Management

    public func recalculateCacheSize() async {
        guard let directories = cacheDirectories() else { return }

        isCalculatingSize = true
        defer { isCalculatingSize = false }

        currentCacheSize = await Task.detached(priority: .utility) { [fileManager] in
            directories.reduce(Int64(0)) { $0 + Self.directorySize(at: $1, fileManager: fileManager) }
        }.value
    }

    /// One directory walk per cache write: measures, evicts oldest files if
    /// over the limit, and publishes the resulting size. Runs off the main actor.
    private func enforceLimitAndRecalculateSize() async {
        guard let directories = cacheDirectories() else { return }

        isCalculatingSize = true
        defer { isCalculatingSize = false }

        currentCacheSize = await Task.detached(priority: .utility) { [fileManager] in
            Self.enforceLimitAndMeasure(directories: directories, fileManager: fileManager)
        }.value
    }

    private func cacheDirectories() -> [URL]? {
        waveformCacheURL.map { [$0] }
    }

    private nonisolated static func enforceLimitAndMeasure(directories: [URL], fileManager: FileManager) -> Int64 {
        var allFiles: [(url: URL, date: Date, size: Int64)] = []

        for cacheURL in directories {
            guard let enumerator = fileManager.enumerator(
                at: cacheURL,
                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for case let fileURL as URL in enumerator {
                if let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                   let date = values.contentModificationDate,
                   let size = values.fileSize {
                    allFiles.append((url: fileURL, date: date, size: Int64(size)))
                }
            }
        }

        var totalSize = allFiles.reduce(Int64(0)) { $0 + $1.size }
        guard totalSize > CacheConfig.maxCacheSizeBytes else { return totalSize }

        // Remove oldest files until at 90% of the limit
        allFiles.sort { $0.date < $1.date }
        let targetSize = CacheConfig.maxCacheSizeBytes * 9 / 10

        for file in allFiles {
            guard totalSize > targetSize else { break }
            try? fileManager.removeItem(at: file.url)
            totalSize -= file.size
        }
        return totalSize
    }

    private nonisolated static func directorySize(at url: URL, fileManager: FileManager) -> Int64 {
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var size: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let fileSize = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                size += Int64(fileSize)
            }
        }
        return size
    }

    private nonisolated static func readPlist<T: Decodable>(_ type: T.Type, from fileURL: URL) async throws -> T {
        try await Task.detached(priority: .userInitiated) {
            try PropertyListDecoder().decode(T.self, from: Data(contentsOf: fileURL))
        }.value
    }

    private nonisolated static func writePlist<T: Encodable>(_ value: T, to fileURL: URL) async throws {
        try await Task.detached(priority: .utility) {
            let data = try PropertyListEncoder().encode(value)
            try data.write(to: fileURL)
        }.value
    }

    // MARK: - Clear Cache

    public func clearAllCaches() async {
        if let waveformURL = waveformCacheURL {
            try? fileManager.removeItem(at: waveformURL)
        }

        createCacheDirectoriesIfNeeded()
        await recalculateCacheSize()
    }

    public func clearWaveformCache() async {
        if let waveformURL = waveformCacheURL {
            try? fileManager.removeItem(at: waveformURL)
            try? fileManager.createDirectory(at: waveformURL, withIntermediateDirectories: true)
        }
        await recalculateCacheSize()
    }

    // MARK: - Formatted Size

    public var formattedCacheSize: String {
        ByteCountFormatter.string(fromByteCount: currentCacheSize, countStyle: .file)
    }
}
