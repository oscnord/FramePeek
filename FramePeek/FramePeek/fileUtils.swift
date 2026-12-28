import AppKit
import UniformTypeIdentifiers

@MainActor
func chooseMediaFile() -> URL? {
    let dialog = NSOpenPanel()
    dialog.title = "Choose a media file"
    dialog.allowedContentTypes = [.mpeg4Movie, .quickTimeMovie, .avi, .mpeg, .movie]
    dialog.contentMinSize = NSSize(width: 800, height: 600)
    return dialog.runModal() == .OK ? dialog.url : nil
}
