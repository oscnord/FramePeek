import Foundation
import Observation

private let maxFileCount = 10
private let filesKey = "recentFiles"
private let pathsKey = "recentFileURLs"

/// Recently opened files. The app is sandboxed, so each is kept as a bookmark that carries the right to open it again.
@MainActor
@Observable
final class FileHistoryManager {
    static let shared = FileHistoryManager()

    private struct RecentFile {
        let url: URL
        let bookmark: Data
    }

    private var files: [RecentFile]

    private init() {
        let bookmarks = UserDefaults.standard.array(forKey: filesKey) as? [Data]
        files = bookmarks?.compactMap(Self.recentFile(from:)) ?? Self.filesSavedAsPaths()
    }

    /// Leaves out files that are gone
    var validFiles: [URL] {
        files.map(\.url).filter { url in
            withExtendedLifetime(FileAccess(url)) { FileManager.default.fileExists(atPath: url.path) }
        }
    }

    func addFile(_ url: URL) {
        let known = files.first { $0.url == url }
        files.removeAll { $0.url == url }
        if let file = known ?? Self.recentFile(for: url) {
            files.insert(file, at: 0)
        }
        files = Array(files.prefix(maxFileCount))
        save()
    }

    func clearHistory() {
        files.removeAll()
        save()
    }

    private func save() {
        UserDefaults.standard.set(files.map(\.bookmark), forKey: filesKey)
    }

    private static func recentFile(for url: URL) -> RecentFile? {
        guard let bookmark = try? url.bookmarkData(options: .withSecurityScope) else { return nil }
        return RecentFile(url: url, bookmark: bookmark)
    }

    private static func recentFile(from bookmark: Data) -> RecentFile? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: [.withSecurityScope, .withoutUI, .withoutMounting],
            bookmarkDataIsStale: &isStale
        ) else { return nil }
        return RecentFile(url: url, bookmark: bookmark)
    }

    /// Up to version 1.5 only the paths were saved
    private static func filesSavedAsPaths() -> [RecentFile] {
        guard let data = UserDefaults.standard.data(forKey: pathsKey),
              let paths = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return paths.compactMap { URL(string: $0) }.compactMap(recentFile(for:))
    }
}

/// Recent files can only be read while access to them is claimed. A view model holds the claim for
/// its file, so that the player keeps it when the main window closes.
final class FileAccess {
    private let url: URL
    private let isClaimed: Bool

    init(_ url: URL) {
        self.url = url
        isClaimed = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if isClaimed { url.stopAccessingSecurityScopedResource() }
    }
}
