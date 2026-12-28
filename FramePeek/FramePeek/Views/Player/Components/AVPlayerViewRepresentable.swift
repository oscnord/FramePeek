import SwiftUI
import AVKit

struct AVPlayerViewRepresentable: NSViewRepresentable {
    let player: AVPlayer?
    let showsControls: Bool

    func makeNSView(context: Context) -> AVPlayerView {
        let playerView = AVPlayerView()
        playerView.controlsStyle = showsControls ? .inline : .none
        playerView.videoGravity = .resizeAspect

        // Set player after view is laid out to avoid constraint warnings
        // AVPlayerView has internal constraints that need the view to have bounds first
        Task { @MainActor in
            playerView.player = player
        }

        return playerView
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        // Update controls style synchronously (safe, doesn't trigger layout)
        let newControlsStyle: AVPlayerViewControlsStyle = showsControls ? .inline : .none
        if nsView.controlsStyle != newControlsStyle {
            nsView.controlsStyle = newControlsStyle
        }

        // Update player asynchronously to avoid constraint conflicts during layout
        // Only update if player actually changed
        if nsView.player !== player {
            Task { @MainActor in
                nsView.player = player
            }
        }
    }

    static func dismantleNSView(_ nsView: AVPlayerView, coordinator: ()) {
        // Clean up player when view is removed
        nsView.player = nil
    }
}
