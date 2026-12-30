import SwiftUI
import AppKit
import FramePeekCore

struct OpenRecentCommands: Commands {
    private var fileHistory: FileHistoryManager { FileHistoryManager.shared }

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Menu("Open Recent") {
                if fileHistory.validFiles.isEmpty {
                    Text("No Recent Files")
                        .disabled(true)
                } else {
                    ForEach(fileHistory.validFiles, id: \.self) { url in
                        Button(url.lastPathComponent) {
                            TabManager.active?.open(url)
                        }
                    }
                }
            }
        }
    }
}

/// When several files are opened at once, SwiftUI gives the first to the window's `onOpenURL` and the rest to this
private final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let tabManager = TabManager.active else { return Log.ui.error("No window to open \(urls.count) files in") }
        urls.forEach(tabManager.openInNewTab)
    }
}

@main
struct FramePeekApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    @AppStorage("appearanceMode") private var appearanceMode: AppearanceMode = .system

    init() {
        // Disable native macOS window tabbing application-wide
        NSWindow.allowsAutomaticWindowTabbing = false

        #if SPARKLE_UPDATES
        // Start the updater at launch so scheduled background checks run
        _ = SparkleUpdater.shared
        #endif
    }

    var body: some Scene {
        WindowGroup {
            FramePeek()
                .preferredColorScheme(appearanceMode.colorScheme)
                .animation(.easeInOut(duration: 0.3), value: appearanceMode)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1100, height: 750)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About FramePeek") {
                    TabManager.active?.sheet = .about
                }
            }

            CommandGroup(after: .appInfo) {
                Divider()
                Button("Settings...") {
                    openWindow(id: "settings")
                }
                .keyboardShortcut(",", modifiers: [.command])
            }

            CheckForUpdatesCommands()

            CommandGroup(after: .newItem) {
                Button("Open…") {
                    TabManager.active?.pickFile()
                }
                .keyboardShortcut("o", modifiers: [.command])
            }

            OpenRecentCommands()

            InspectorCommands()
            SidebarCommands()
            
            CommandGroup(replacing: .help) {
                Button("Welcome to FramePeek") {
                    TabManager.active?.sheet = .welcome
                }
            }
        }

        Window("Settings", id: "settings") {
            SettingsView()
                .preferredColorScheme(appearanceMode.colorScheme)
                .animation(.easeInOut(duration: 0.3), value: appearanceMode)
        }
        .windowStyle(.automatic)
        .defaultSize(width: 700, height: 600)

        Window("Video Player", id: "videoPlayer") {
            VideoPlayerView()
                .preferredColorScheme(.dark)
                .animation(.easeInOut(duration: 0.3), value: appearanceMode)
        }
        .windowStyle(.automatic)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .defaultSize(width: 800, height: 600)
    }
}
