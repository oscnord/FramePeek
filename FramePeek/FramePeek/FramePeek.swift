import SwiftUI
import UniformTypeIdentifiers
import AppKit
import FramePeekCore

struct FramePeek: View {
    @Environment(FramePeekViewModel.self) var appViewModel
    @Environment(\.openWindow) private var openWindow
    @State private var tabManager = TabManager()
    @State private var fileHistory = FileHistoryManager.shared

    @State private var showTabChoiceDialog: Bool = false
    @State private var tabChoiceURL: URL?
    @State private var isProcessing: Bool = false
    @State private var columnVisibility: NavigationSplitViewVisibility = ColumnLayout.sidebarVisibility
    @State private var inspectorIdealWidth: CGFloat = ColumnLayout.inspectorWidth
    @AppStorage("inspector.visible") private var isInspectorVisible: Bool = true
    @State private var isTimelineVisible: Bool = true
    @State private var floatingHeight: CGFloat = 0
    @State private var showServerTab: Bool = false
    @State private var showStreamingTab: Bool = false
    @State private var showWelcomeSheet: Bool = false
    @State private var isDropTargeted: Bool = false
    
    @AppStorage("hasSeenWelcomeV1") private var hasSeenWelcome: Bool = false

    private var currentViewModel: FramePeekViewModel? {
        tabManager.currentViewModel
    }

    var body: some View {
        @Bindable var appViewModel = appViewModel
        contentWithObservers
            .sheet(isPresented: $showTabChoiceDialog) {
                tabChoiceSheet
            }
            .sheet(isPresented: $appViewModel.showAboutView) {
                AboutView()
            }
            .sheet(isPresented: $showWelcomeSheet) {
                WelcomeSheetView()
            }
            .onAppear {
                if !hasSeenWelcome {
                    showWelcomeSheet = true
                    hasSeenWelcome = true
                }
            }
            .background {
                WindowConfigurator()
            }
            .onChange(of: appViewModel.showSettingsView) { _, newValue in
                if newValue {
                    openWindow(id: "settings")
                    // Reload settings for all tabs when settings window opens
                    for tab in tabManager.tabs {
                        tab.viewModel.loadSettingsFromUserDefaults()
                    }
                    // Reset the flag so it can be triggered again
                    appViewModel.showSettingsView = false
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .menuOpenFile)) { _ in
                if let untitledTab = tabManager.findUntitledTab() {
                    tabManager.switchToTab(id: untitledTab.id)
                }
                currentViewModel?.pickFile()
            }
            .onReceive(NotificationCenter.default.publisher(for: .menuOpenRecentFile)) { notification in
                if let url = notification.object as? URL {
                    openFileInAppropriateTab(url: url)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .menuShowWelcome)) { _ in
                showWelcomeSheet = true
            }
    }

    private var contentWithObservers: some View {
        contentWithDialogObservers
            .background {
                // Hidden view that observes all tabs' viewModels for extendedInfo changes
                ForEach(tabManager.tabs) { tab in
                    TabNameObserver(tab: tab, tabManager: tabManager)
                        .hidden()
                }
            }
    }

    private var contentWithFileObservers: some View {
        contentWithProcessingObservers
            .onChange(of: tabManager.tabs) {
                // Update tab names for all tabs when tabs array changes
                Task { @MainActor in
                    updateAllTabNames()
                }
            }
            .onChange(of: currentViewModel?.extendedInfo?.fileName) {
                Task { @MainActor in
                    handleExtendedInfoChange()
                }
            }
            .onChange(of: currentViewModel?.pendingURL) {
                Task { @MainActor in
                    handlePendingURLChange()
                }
            }
    }

    private var contentWithDialogObservers: some View {
        contentWithFileObservers
            .onChange(of: currentViewModel?.showTabChoiceDialog) {
                Task { @MainActor in
                    handleTabChoiceDialogChange()
                }
            }
            .onChange(of: currentViewModel?.pendingURLForTabChoice) {
                Task { @MainActor in
                    handlePendingURLForTabChoiceChange()
                }
            }
            .onChange(of: currentViewModel?.shouldOpenInNewTab) {
                Task { @MainActor in
                    handleShouldOpenInNewTabChange()
                }
            }
    }

    private var contentWithProcessingObservers: some View {
        mainContent
            .toolbar { toolbarContent }
            .animation(.spring(response: 0.7, dampingFraction: 0.8), value: isProcessing)
            .onChange(of: currentViewModel?.isAnalyzing) {
                Task { @MainActor in
                    updateProcessingState()
                }
            }
            .onChange(of: currentViewModel?.isGeneratingThumbnails) {
                Task { @MainActor in
                    updateProcessingState()
                }
            }
            .onChange(of: tabManager.selectedTabId) {
                Task { @MainActor in
                    updateProcessingState()
                    // Update player window if it's open
                    if let currentViewModel = currentViewModel {
                        PlayerViewModelManager.shared.setActiveViewModel(currentViewModel)
                    }
                }
            }
            .onAppear {
                Task { @MainActor in
                    updateProcessingState()
                }
            }
    }

    private var mainContent: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarTabBarView(tabManager: tabManager, showServerTab: $showServerTab, showStreamingTab: $showStreamingTab)
                .toolbar { newTabToolbarContent }
                .navigationSplitViewColumnWidth(min: 200, ideal: 200)
        } detail: {
            if showServerTab {
                // Server Tab View
                ServerTabView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if showStreamingTab {
                StreamingTabView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
            // Main content area
            ZStack {
                if let viewModel = currentViewModel, viewModel.extendedInfo != nil {
                    if viewModel.isFileUnanalyzable {
                        // File loaded but cannot be analyzed
                        UnanalyzableFileView(
                            fileName: viewModel.extendedInfo?.fileName ?? "Unknown",
                            hasVideoTrack: viewModel.extendedInfo?.resolution != "N/A" && viewModel.extendedInfo?.codec != "Unknown",
                            hasValidDuration: viewModel.durationSeconds > 0 && viewModel.durationSeconds.isFinite
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: handleDrop(providers:))
                        .transition(.opacity)
                    } else {
                        ScrollView(.vertical, showsIndicators: true) {
                            VStack(spacing: DesignSystem.Spacing.sm) {
                                // Bitrate chart
                                AnimatedContentWrapper(delay: 0.1) {
                                    BitrateChartView(viewModel: viewModel)
                                        .frame(maxWidth: .infinity)
                                        .layoutPriority(1)
                                        .contentShape(Rectangle())
                                }

                                // GOP Structure visualization
                                AnimatedContentWrapper(delay: 0.15) {
                                    GOPStructureView(viewModel: viewModel)
                                        .frame(maxWidth: .infinity)
                                        .layoutPriority(0)
                                }

                                // Waveform container (if audio tracks exist)
                                if let info = viewModel.extendedInfo, !info.audioTracks.isEmpty {
                                    AnimatedContentWrapper(delay: 0.2) {
                                        WaveformContainerView(viewModel: viewModel)
                                            .frame(maxWidth: .infinity)
                                            .layoutPriority(0)
                                    }

                                    // Loudness measurement (if audio tracks exist)
                                    AnimatedContentWrapper(delay: 0.25) {
                                        LoudnessCard(viewModel: viewModel)
                                            .frame(maxWidth: .infinity)
                                            .layoutPriority(0)
                                    }

                                    // Sync analysis (if audio tracks exist)
                                    AnimatedContentWrapper(delay: 0.3) {
                                        SyncAnalysisView(viewModel: viewModel)
                                            .frame(maxWidth: .infinity)
                                            .layoutPriority(0)
                                    }
                                }

                                // Color analysis (if file is loaded)
                                AnimatedContentWrapper(delay: viewModel.extendedInfo?.audioTracks.isEmpty ?? true ? 0.2 : 0.4) {
                                    ColorAnalysisView(viewModel: viewModel)
                                        .frame(maxWidth: .infinity)
                                        .layoutPriority(0)
                                }
                            }
                            .frame(minWidth: 0, maxWidth: .infinity)
                            .padding(.bottom, floatingHeight + DesignSystem.Padding.sm)
                        }
                        .modifier(ScrollEdgeEffectModifier())
                        .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: handleDrop(providers:))
                        .id(tabManager.selectedTabId) // Force view recreation on tab switch to isolate state
                        .transition(.opacity)
                        .overlay(alignment: .bottom) {
                            if let viewModel = currentViewModel {
                                VStack(spacing: 0) {
                                    if let problem = viewModel.videoProblem {
                                        IncompleteFileNotice(problem: problem, readableSeconds: viewModel.readableSeconds, durationSeconds: viewModel.durationSeconds)
                                            .shadow(color: .black.opacity(0.1), radius: 10, y: 2)
                                            .transition(.opacity)
                                    }
                                    if isTimelineVisible {
                                        // Floating timeline popup at bottom
                                        TimelineView(
                                            duration: viewModel.durationSeconds,
                                            visibleTimeRange: Binding(
                                                get: { viewModel.visibleTimeRange },
                                                set: { viewModel.visibleTimeRange = $0 }
                                            ),
                                            frameRate: viewModel.effectiveFPS,
                                            isVisible: $isTimelineVisible
                                        )
                                        .frame(maxWidth: .infinity)
                                        .padding(.horizontal, DesignSystem.Padding.xl)
                                        .padding(.bottom, DesignSystem.Padding.xl)
                                        .transition(.move(edge: .bottom).combined(with: .opacity))
                                    } else {
                                        // Show timeline button when hidden
                                        Button {
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                                isTimelineVisible = true
                                            }
                                        } label: {
                                            HStack(spacing: DesignSystem.Spacing.xs) {
                                                Image(systemName: "timeline.selection")
                                                    .font(.caption)
                                                Text("Show Timeline")
                                                    .font(.caption)
                                            }
                                            .foregroundStyle(DesignSystem.Colors.Semantic.secondary)
                                            .padding(.horizontal, DesignSystem.Padding.md)
                                            .padding(.vertical, DesignSystem.Padding.sm)
                                            .background(
                                                RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
                                                    .fill(DesignSystem.Materials.thin)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: DesignSystem.CornerRadius.medium, style: .continuous)
                                                            .strokeBorder(.separator.opacity(0.35), lineWidth: DesignSystem.Borders.thin)
                                                    )
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .padding(.horizontal, DesignSystem.Padding.xl)
                                        .padding(.bottom, DesignSystem.Padding.lg)
                                        .transition(.move(edge: .bottom).combined(with: .opacity))
                                    }
                                }
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { floatingHeight = $0 }
                            }
                        }
                    }
                } else if let viewModel = currentViewModel, viewModel.pendingURL != nil || viewModel.isAnalyzing || viewModel.isGeneratingThumbnails {
                    // Loading state - show loading view instead of empty state
                    LoadingView(message: String(localized: "Loading file…"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: handleDrop(providers:))
                } else {
                    // Empty state when no tabs or no file loaded
                    EmptyMainState(
                        onFileSelected: { url in
                            openFileInAppropriateTab(url: url)
                        },
                        onOpenFile: {
                            if let untitledTab = tabManager.findUntitledTab() {
                                tabManager.switchToTab(id: untitledTab.id)
                            }
                            currentViewModel?.pickFile()
                        },
                        isDropTargeted: isDropTargeted
                    )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted, perform: handleDrop(providers:))
                        .transition(.opacity)
                }
            }
            .animation(.spring(response: 0.6, dampingFraction: 0.85), value: currentViewModel?.extendedInfo != nil)
            .animation(.easeInOut(duration: 0.12), value: tabManager.selectedTabId)
            .inspector(isPresented: $isInspectorVisible) {
                inspectorColumn
            }
            } // End of else (not showServerTab)
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle("")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: columnVisibility) { _, visibility in
            ColumnLayout.sidebarVisibility = visibility
        }
    }

    @ViewBuilder
    private var inspectorContent: some View {
        if let viewModel = currentViewModel {
            InfoInspectorView(viewModel: viewModel)
                .id(tabManager.selectedTabId) // Force view recreation on tab switch to isolate state
        } else {
            EmptyInspectorState()
        }
    }

    private var inspectorColumn: some View {
        inspectorContent
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { ColumnLayout.inspectorWidth = $0 }
            .inspectorColumnWidth(
                min: ColumnLayout.inspectorWidths.lowerBound,
                ideal: inspectorIdealWidth,
                max: ColumnLayout.inspectorWidths.upperBound
            )
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {

        ToolbarItem(placement: .confirmationAction) {
            Button {
                appViewModel.showSettingsView = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: [.command])
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }

        ToolbarItem(placement: .confirmationAction) {
            Menu {
                Button {
                    if let untitledTab = tabManager.findUntitledTab() {
                        tabManager.switchToTab(id: untitledTab.id)
                    }
                    currentViewModel?.pickFile()
                } label: {
                    Label("Open…", systemImage: "folder")
                }

                if !fileHistory.validFiles.isEmpty {
                    Divider()

                    ForEach(fileHistory.validFiles, id: \.self) { url in
                        Button {
                            openFileFromHistory(url: url)
                        } label: {
                            Text(url.lastPathComponent)
                        }
                    }

                    Divider()

                    Button(role: .destructive) {
                        fileHistory.clearHistory()
                    } label: {
                        Label("Clear History", systemImage: "trash")
                    }
                }
            } label: {
                Label("Open…", systemImage: "folder")
            }
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }

        ToolbarItem(placement: .confirmationAction) {
            Spacer()
        }

        ToolbarItem(placement: .confirmationAction) {
            Button {
                withAnimation {
                    isInspectorVisible.toggle()
                }
            } label: {
                Label(isInspectorVisible ? "Hide Inspector" : "Show Inspector",
                      systemImage: "sidebar.right")
            }
            .keyboardShortcut("i", modifiers: [.command])
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    @ToolbarContentBuilder
    private var newTabToolbarContent: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button {
                tabManager.addTab()
            } label: {
                Label("New Tab", systemImage: "plus.square.on.square")
            }
            .keyboardShortcut("t", modifiers: [.command])
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var tabChoiceSheet: some View {
        let url = tabChoiceURL ?? currentViewModel?.pendingURLForTabChoice

        if let url = url {
            TabChoiceDialog(
                fileName: url.lastPathComponent,
                onChooseCurrentTab: {
                    handleChooseCurrentTab(url: url)
                },
                onChooseNewTab: {
                    handleChooseNewTab(url: url)
                },
                onCancel: {
                    handleCancelTabChoice()
                }
            )
        }
    }

    private func updateAllTabNames() {
        // Update display names for all tabs based on their viewModels
        for tab in tabManager.tabs {
            if let fileName = tab.viewModel.extendedInfo?.fileName {
                tabManager.updateTabDisplayName(id: tab.id, name: fileName)
            } else if let pendingURL = tab.viewModel.pendingURL {
                tabManager.updateTabDisplayName(id: tab.id, name: pendingURL.lastPathComponent)
            }
        }
    }

    private func handleExtendedInfoChange() {
        // Update tab display name when file loads (this ensures it's correct even if it changed)
        if let fileName = currentViewModel?.extendedInfo?.fileName,
           let currentTabId = tabManager.selectedTabId {
            tabManager.updateTabDisplayName(id: currentTabId, name: fileName)
        }
    }

    private func handlePendingURLChange() {
        // Update tab name immediately when a file URL is set (before it loads)
        if let url = currentViewModel?.pendingURL,
           let currentTabId = tabManager.selectedTabId {
            tabManager.updateTabDisplayName(id: currentTabId, name: url.lastPathComponent)
        }
    }

    private func handleTabChoiceDialogChange() {
        // Sync local state with viewModel state for immediate reactivity
        let shouldShow = currentViewModel?.showTabChoiceDialog ?? false
        showTabChoiceDialog = shouldShow

        // Always sync the URL when dialog state changes
        if shouldShow, let url = currentViewModel?.pendingURLForTabChoice {
            tabChoiceURL = url
        } else if !shouldShow {
            // Clear URL when dialog is dismissed
            tabChoiceURL = nil
        }
    }

    private func handlePendingURLForTabChoiceChange() {
        // Update URL when it changes (in case it's set before showTabChoiceDialog)
        if let url = currentViewModel?.pendingURLForTabChoice {
            tabChoiceURL = url
        }
    }

    private func handleShouldOpenInNewTabChange() {
        // Handle automatic new tab creation when setting is "newTab"
        guard let url = currentViewModel?.shouldOpenInNewTab else { return }

        // Clear the signal first to prevent re-triggering
        currentViewModel?.shouldOpenInNewTab = nil

        // First check if there's an untitled tab we can use
        if let untitledTab = tabManager.findUntitledTab() {
            // Switch to the untitled tab and load the file there
            tabManager.switchToTab(id: untitledTab.id)
            if let viewModel = tabManager.currentViewModel {
                tabManager.updateTabDisplayName(id: untitledTab.id, name: url.lastPathComponent)
                viewModel.pendingURL = url
                viewModel.confirmSamplingAndLoad()
            }
        } else {
            // No untitled tab, create new tab and load file there
            tabManager.addTab()
            if let newViewModel = tabManager.currentViewModel,
               let newTabId = tabManager.selectedTabId {
                // Update tab name immediately
                tabManager.updateTabDisplayName(id: newTabId, name: url.lastPathComponent)
                newViewModel.pendingURL = url
                newViewModel.confirmSamplingAndLoad()
            }
        }
    }

    private func handleChooseCurrentTab(url: URL) {
        // Update tab name immediately
        if let currentTabId = tabManager.selectedTabId {
            tabManager.updateTabDisplayName(id: currentTabId, name: url.lastPathComponent)
        }
        if let viewModel = currentViewModel {
            viewModel.handleTabChoice(action: .currentTab)
        }
        showTabChoiceDialog = false
        tabChoiceURL = nil
    }

    private func handleChooseNewTab(url: URL) {
        if let viewModel = currentViewModel {
            viewModel.cancelTabChoice()
        }

        // First check if there's an untitled tab we can use
        if let untitledTab = tabManager.findUntitledTab() {
            // Switch to the untitled tab and load the file there
            tabManager.switchToTab(id: untitledTab.id)
            if let viewModel = tabManager.currentViewModel {
                tabManager.updateTabDisplayName(id: untitledTab.id, name: url.lastPathComponent)
                viewModel.pendingURL = url
                viewModel.confirmSamplingAndLoad()
            }
        } else {
            // No untitled tab, create new tab and load file there
            tabManager.addTab()
            if let newViewModel = tabManager.currentViewModel,
               let newTabId = tabManager.selectedTabId {
                // Update tab name immediately
                tabManager.updateTabDisplayName(id: newTabId, name: url.lastPathComponent)
                newViewModel.pendingURL = url
                newViewModel.confirmSamplingAndLoad()
            }
        }
        showTabChoiceDialog = false
        tabChoiceURL = nil
    }

    private func handleCancelTabChoice() {
        if let viewModel = currentViewModel {
            viewModel.cancelTabChoice()
        }
        showTabChoiceDialog = false
        tabChoiceURL = nil
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        // Process immediately on main thread for responsiveness
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil)
            else { return }

            // All UI updates must happen on MainActor
            Task { @MainActor in
                openFileInAppropriateTab(url: url)
            }
        }
        return true
    }

    /// Opens a file from history
    private func openFileFromHistory(url: URL) {
        // Check for untitled tab first, then open file picker
        if let untitledTab = tabManager.findUntitledTab() {
            tabManager.switchToTab(id: untitledTab.id)
        }
        openFileInAppropriateTab(url: url)
    }

    /// Opens a file in the appropriate tab - checks for untitled tabs first
    private func openFileInAppropriateTab(url: URL) {
        // Add to file history
        fileHistory.addFile(url)

        // First, check if there's an untitled tab we can use
        if let untitledTab = tabManager.findUntitledTab() {
            // Switch to the untitled tab and load the file there
            tabManager.switchToTab(id: untitledTab.id)
            if let viewModel = tabManager.currentViewModel {
                tabManager.updateTabDisplayName(id: untitledTab.id, name: url.lastPathComponent)
                viewModel.handleIncomingFile(url: url)

                // Immediately sync the URL to local state if dialog is shown
                if viewModel.showTabChoiceDialog, let pendingURL = viewModel.pendingURLForTabChoice {
                    tabChoiceURL = pendingURL
                    showTabChoiceDialog = true
                }
            }
        } else if let viewModel = currentViewModel {
            // No untitled tab, use current tab
            // Update tab name immediately for feedback
            if let currentTabId = tabManager.selectedTabId {
                tabManager.updateTabDisplayName(id: currentTabId, name: url.lastPathComponent)
            }

            // Handle file - this will set showTabChoiceDialog if needed
            viewModel.handleIncomingFile(url: url)

            // Immediately sync the URL to local state if dialog is shown
            if viewModel.showTabChoiceDialog, let pendingURL = viewModel.pendingURLForTabChoice {
                tabChoiceURL = pendingURL
                showTabChoiceDialog = true
            }
        }
    }

    private func updateProcessingState() {
        guard let viewModel = currentViewModel else {
            isProcessing = false
            return
        }
        isProcessing = viewModel.isAnalyzing || viewModel.isGeneratingThumbnails
    }
}

// Helper view to observe extendedInfo changes for each tab
private struct TabNameObserver: View {
    let tab: TabItem
    var tabManager: TabManager
    var viewModel: FramePeekViewModel

    init(tab: TabItem, tabManager: TabManager) {
        self.tab = tab
        self.tabManager = tabManager
        self.viewModel = tab.viewModel
    }

    var body: some View {
        Color.clear
            .onChange(of: viewModel.extendedInfo?.fileName) {
                if let fileName = viewModel.extendedInfo?.fileName {
                    tabManager.updateTabDisplayName(id: tab.id, name: fileName)
                }
            }
            .onChange(of: viewModel.pendingURL) {
                if let url = viewModel.pendingURL {
                    tabManager.updateTabDisplayName(id: tab.id, name: url.lastPathComponent)
                }
            }
    }
}

// MARK: - Scroll Edge Effect Modifier

/// Applies native scroll edge effect on macOS 26+
private struct ScrollEdgeEffectModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

// MARK: - Column layout persistence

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

// Helper view to configure NSWindow for proper appearance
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
        .environment(FramePeekViewModel())
}
