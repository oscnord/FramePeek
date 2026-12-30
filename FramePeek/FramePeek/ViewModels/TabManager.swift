import SwiftUI
import FramePeekCore

@MainActor
struct TabItem: Identifiable {
    nonisolated let id = UUID()
    let viewModel = FramePeekViewModel()

    var isEmpty: Bool { viewModel.currentVideoURL == nil }
    var displayName: String { viewModel.currentVideoURL?.lastPathComponent ?? String(localized: "Untitled") }
}

enum SidebarSelection: Hashable {
    case tab(UUID)
    case server
    case streaming
}

enum MainSheet: Identifiable {
    case about
    case welcome
    case openIn(URL)

    var id: String {
        switch self {
        case .about: "about"
        case .welcome: "welcome"
        case .openIn(let url): url.absoluteString
        }
    }
}

/// What one main window shows. Always holds at least one tab.
@MainActor
@Observable
final class TabManager {
    /// The main window that was used last, which the menu bar acts on
    static weak var active: TabManager?

    private(set) var tabs: [TabItem]
    private(set) var currentTab: TabItem
    var selection: SidebarSelection {
        didSet { showSelectedTab() }
    }
    var sheet: MainSheet?

    init() {
        let tab = TabItem()
        tabs = [tab]
        currentTab = tab
        selection = .tab(tab.id)
    }

    private func showSelectedTab() {
        guard case .tab(let id) = selection, let tab = tabs.first(where: { $0.id == id }) else { return }
        currentTab = tab
    }

    @discardableResult
    func addTab() -> TabItem {
        let tab = TabItem()
        tabs.append(tab)
        selection = .tab(tab.id)
        return tab
    }

    // MARK: - Opening files

    func pickFile() {
        guard let url = chooseMediaFile() else { return }
        open(url)
    }

    /// Uses an empty tab if there is one, otherwise what the settings say
    func open(_ url: URL) {
        guard !tabs.contains(where: \.isEmpty) else { return openInNewTab(url) }

        let behavior = UserDefaults.standard.string(forKey: "fileOpeningBehavior").flatMap(FileOpeningBehavior.init)
        switch behavior ?? .prompt {
        case .prompt: sheet = .openIn(url)
        case .newTab: openInNewTab(url)
        case .currentTab: openInCurrentTab(url)
        }
    }

    /// Uses an empty tab if there is one. Never replaces a file, since Finder can open several in a row.
    func openInNewTab(_ url: URL) {
        FileHistoryManager.shared.addFile(url)
        let tab = tabs.first(where: \.isEmpty) ?? addTab()
        selection = .tab(tab.id)
        tab.viewModel.load(url)
    }

    func openInCurrentTab(_ url: URL) {
        FileHistoryManager.shared.addFile(url)
        currentTab.viewModel.close()
        let tab = TabItem()
        tabs = tabs.map { $0.id == currentTab.id ? tab : $0 }
        selection = .tab(tab.id)
        tab.viewModel.load(url)
    }

    // MARK: - Closing tabs

    func closeTab(_ id: UUID) {
        close { $0.id == id }
    }

    func closeOtherTabs(keeping id: UUID) {
        close { $0.id != id }
        selection = .tab(id)
    }

    func hasTabsToTheRight(of id: UUID) -> Bool {
        tabs.last?.id != id
    }

    func closeTabsToTheRight(of id: UUID) {
        let kept = Set(tabs.prefix { $0.id != id }.map(\.id) + [id])
        close { !kept.contains($0.id) }
        selection = .tab(id)
    }

    private func close(where shouldClose: (TabItem) -> Bool) {
        let index = tabs.firstIndex { $0.id == currentTab.id } ?? 0
        tabs.filter(shouldClose).forEach { $0.viewModel.close() }

        let remaining = tabs.filter { !shouldClose($0) }
        tabs = remaining.isEmpty ? [TabItem()] : remaining
        guard !tabs.contains(where: { $0.id == currentTab.id }) else { return }

        currentTab = tabs[min(index, tabs.count - 1)]
        if case .tab = selection { selection = .tab(currentTab.id) }
    }
}
