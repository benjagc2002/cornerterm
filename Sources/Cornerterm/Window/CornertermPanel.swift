import AppKit
import SwiftUI

/// Borderless floating panel anchored to the bottom-right corner of the screen.
/// Stays non-activating (cannot become key) while collapsed so it never steals focus
/// from other apps at launch or while collapsed; becomes key only when expanded.
@MainActor
final class CornertermPanel: NSPanel {
    var allowsKeyFocus: Bool = false

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .floating
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        acceptsMouseMovedEvents = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool {
        allowsKeyFocus
    }

    override var canBecomeMain: Bool {
        false
    }
}

/// NSHostingView subclass that allows clicking the collapsed pill on the very first click
/// even when Cornerterm is not the active application.
@MainActor
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
