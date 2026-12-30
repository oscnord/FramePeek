import SwiftUI
import UniformTypeIdentifiers
import AppKit
import FramePeekCore

/// The main window
struct FramePeek: View {
    @State private var tabManager = TabManager()
    @State private var columnVisibility = ColumnLayout.sidebarVisibility
    /// Read once, since the edge would move when the ideal width changes
    @State private var inspectorIdealWidth = ColumnLayout.inspectorWidth
    @State private var isDropTargeted = false
    @State private var isTimelineVisible = true

    @AppStorage("inspector.visible") private var isInspectorVisible = true
    @AppStorage("hasSeenWelcomeV1") private var hasSeenWelcome = false

    @Environment(\.controlActiveState) private var controlActiveState

    private var viewModel: FramePeekViewModel { tabManager.currentTab.viewModel }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarTabBarView(tabManager: tabManager)
                .toolbar { newTabButton }
                .navigationSplitViewColumnWidth(min: 200, ideal: 200)
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle("")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar { toolbarContent }
        .background { WindowConfigurator() }
        .sheet(item: $tabManager.sheet, content: sheet)
        // Files from Finder and the Dock come to this window instead of a new one
        .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        .onOpenURL { url in
            TabManager.active = tabManager
            tabManager.openInNewTab(url)
        }
        .onChange(of: columnVisibility) { ColumnLayout.sidebarVisibility = columnVisibility }
        .onChange(of: tabManager.currentTab.id) {
            PlayerViewModelManager.shared.setActiveViewModel(viewModel)
        }
        .onChange(of: controlActiveState) {
            if controlActiveState == .key { TabManager.active = tabManager }
        }
        .onAppear {
            TabManager.active = tabManager
            guard !hasSeenWelcome else { return }
            tabManager.sheet = .welcome
            hasSeenWelcome = true
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch tabManager.selection {
        case .server:
            ServerTabView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .streaming:
            StreamingTabView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .tab(let id):
            tabContent(id)
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: openDroppedFile)
                .animation(.easeInOut(duration: 0.15), value: viewModel.extendedInfo != nil)
                .animation(.easeInOut(duration: 0.12), value: id)
                .inspector(isPresented: $isInspectorVisible) { inspector(id) }
        }
    }

    /// The tab's id makes SwiftUI build new views when the tab changes, so that no view state follows along
    private func tabContent(_ id: UUID) -> some View {
        ZStack {
            if tabManager.currentTab.isEmpty {
                EmptyMainState(onFileSelected: tabManager.open, onOpenFile: tabManager.pickFile, isDropTargeted: isDropTargeted)
                    .transition(.opacity)
            } else if viewModel.isFileUnanalyzable, let info = viewModel.extendedInfo {
                UnanalyzableFileView(
                    fileName: info.fileName,
                    hasVideoTrack: info.resolution != "N/A" && info.codec != "Unknown",
                    hasValidDuration: viewModel.durationSeconds > 0 && viewModel.durationSeconds.isFinite
                )
                .transition(.opacity)
            } else {
                FileAnalysisView(viewModel: viewModel, isTimelineVisible: $isTimelineVisible)
                    .id(id)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func inspector(_ id: UUID) -> some View {
        InfoInspectorView(viewModel: viewModel)
            .id(id)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { ColumnLayout.inspectorWidth = $0 }
            .inspectorColumnWidth(
                min: ColumnLayout.inspectorWidths.lowerBound,
                ideal: inspectorIdealWidth,
                max: ColumnLayout.inspectorWidths.upperBound
            )
    }

    @ViewBuilder
    private func sheet(_ sheet: MainSheet) -> some View {
        switch sheet {
        case .about:
            AboutView()
        case .welcome:
            WelcomeSheetView()
        case .openIn(let url):
            TabChoiceDialog(
                fileName: url.lastPathComponent,
                onChooseCurrentTab: {
                    tabManager.sheet = nil
                    tabManager.openInCurrentTab(url)
                },
                onChooseNewTab: {
                    tabManager.sheet = nil
                    tabManager.openInNewTab(url)
                }
            )
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            SettingsButton()
        }

        ToolbarItem(placement: .confirmationAction) {
            OpenMenu(tabManager: tabManager)
        }

        ToolbarItem(placement: .confirmationAction) {
            Spacer()
        }

        ToolbarItem(placement: .confirmationAction) {
            Button {
                withAnimation { isInspectorVisible.toggle() }
            } label: {
                Label(isInspectorVisible ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.right")
            }
            .keyboardShortcut("i", modifiers: [.command])
        }
    }

    private var newTabButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button {
                tabManager.addTab()
            } label: {
                Label("New Tab", systemImage: "plus.square.on.square")
            }
            .keyboardShortcut("t", modifiers: [.command])
        }
    }

    private func openDroppedFile(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
            Task { @MainActor in tabManager.open(url) }
        }
        return true
    }
}

private struct SettingsButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            openWindow(id: "settings")
        } label: {
            Label("Settings", systemImage: "gearshape")
        }
    }
}

private struct OpenMenu: View {
    let tabManager: TabManager

    @State private var fileHistory = FileHistoryManager.shared

    var body: some View {
        let recentFiles = fileHistory.validFiles
        Menu {
            Button(action: tabManager.pickFile) {
                Label("Open…", systemImage: "folder")
            }

            if !recentFiles.isEmpty {
                Divider()

                ForEach(recentFiles, id: \.self) { url in
                    Button(url.lastPathComponent) { tabManager.open(url) }
                }

                Divider()

                Button(role: .destructive, action: fileHistory.clearHistory) {
                    Label("Clear History", systemImage: "trash")
                }
            }
        } label: {
            Label("Open…", systemImage: "folder")
        }
    }
}

/// Sidebar and inspector geometry the user last set, restored on the next launch.
private enum ColumnLayout {
    static let inspectorWidths: ClosedRange<CGFloat> = 320...600

    private static let defaultInspectorWidth: CGFloat = 425
    private static let inspectorWidthKey = "inspector.width"
    private static let sidebarCollapsedKey = "sidebar.collapsed"

    static var inspectorWidth: CGFloat {
        get {
            let stored = CGFloat(UserDefaults.standard.double(forKey: inspectorWidthKey))
            return stored > 0 ? clamped(stored) : defaultInspectorWidth
        }
        set {
            guard newValue > 0 else { return }
            UserDefaults.standard.set(Double(clamped(newValue)), forKey: inspectorWidthKey)
        }
    }

    static var sidebarVisibility: NavigationSplitViewVisibility {
        get { UserDefaults.standard.bool(forKey: sidebarCollapsedKey) ? .detailOnly : .automatic }
        set { UserDefaults.standard.set(newValue == .detailOnly, forKey: sidebarCollapsedKey) }
    }

    private static func clamped(_ width: CGFloat) -> CGFloat {
        min(max(width, inspectorWidths.lowerBound), inspectorWidths.upperBound)
    }
}

private struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        Task { @MainActor in
            view.window?.tabbingMode = .disallowed
            view.window?.titleVisibility = .hidden
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        nsView.window?.tabbingMode = .disallowed
        nsView.window?.titleVisibility = .hidden
    }
}

#Preview {
    FramePeek()
}
