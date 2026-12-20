import AppKit
import SwiftUI

@MainActor
final class CornertermWindowController {
    private let panel: CornertermPanel
    private let state: CornertermState
    private let terminalController: CornertermTerminalController
    private var hostingView: FirstMouseHostingView<CornertermRootView>!

    private var previousApp: NSRunningApplication?
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var collapseResizeTask: Task<Void, Never>?

    private var lastKnownContentSize = CGSize(width: 260, height: 80)

    init(state: CornertermState, terminalController: CornertermTerminalController) {
        self.state = state
        self.terminalController = terminalController

        let initialRect = NSRect(x: 0, y: 0, width: 260, height: 80)
        self.panel = CornertermPanel(contentRect: initialRect)

        let rootView = CornertermRootView(
            state: state,
            terminalView: terminalController.terminalView,
            onPreferredSizeChange: { [weak self] newSize in
                self?.handlePreferredContentSize(newSize)
            }
        )
        let hosting = FirstMouseHostingView(rootView: rootView)
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        self.hostingView = hosting

        panel.contentView = hosting

        bindStateCallbacks()
        installLocalKeyMonitor()
        observeScreenChanges()
    }

    func showInitialCollapsed() {
        let fitting = hostingView.fittingSize
        let size = CGSize(
            width: max(fitting.width, 160),
            height: max(fitting.height, 74)
        )
        lastKnownContentSize = size
        panel.allowsKeyFocus = false
        repositionPanel(to: size)
        // Non-activating orderFront: never steals focus from the active app at launch.
        panel.orderFront(nil)
    }

    func toggleExpanded() {
        if state.isExpanded {
            collapse()
        } else {
            expand()
        }
    }

    func expand() {
        guard !state.isExpanded else {
            focusExpandedPanel()
            return
        }

        collapseResizeTask?.cancel()
        collapseResizeTask = nil

        if let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = frontmost
        }

        // Pre-size panel to accommodate the expanded card so the upward spring is never clipped.
        let estimatedExpanded = CGSize(
            width: CornertermTheme.expandedWidth + CornertermTheme.shadowPadding * 2,
            height: max(360, lastKnownContentSize.height)
        )
        repositionPanel(to: estimatedExpanded)

        panel.allowsKeyFocus = true
        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            state.isExpanded = true
        }

        focusExpandedPanel()
    }

    func collapse() {
        guard state.isExpanded else { return }

        state.isSaveSheetPresented = false
        panel.allowsKeyFocus = false

        withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
            state.isExpanded = false
        }

        panel.resignKey()
        if let previousApp, !previousApp.isTerminated {
            previousApp.activate()
        }
        self.previousApp = nil

        collapseResizeTask?.cancel()
        collapseResizeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled, let self, !self.state.isExpanded else { return }
            let fitting = self.hostingView.fittingSize
            let collapsedSize = CGSize(
                width: max(fitting.width, 140),
                height: max(fitting.height, 70)
            )
            self.repositionPanel(to: collapsedSize)
        }
    }

    func shutdown() {
        collapseResizeTask?.cancel()
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        terminalController.terminateShell()
        panel.orderOut(nil)
    }

    // MARK: - Private Helpers

    private func bindStateCallbacks() {
        state.onRequestExpand = { [weak self] in
            self?.expand()
        }
        state.onRequestCollapse = { [weak self] in
            self?.collapse()
        }
        state.onRunCommand = { [weak self] command in
            self?.terminalController.runCommand(command)
        }
        state.onClearTerminal = { [weak self] in
            self?.terminalController.clearTerminal()
        }
        state.onCopyOutput = { [weak self] in
            self?.terminalController.copySelectionOrOutput()
        }
        state.onFocusTerminal = { [weak self] in
            self?.terminalController.focusTerminal()
        }
    }

    private func focusExpandedPanel() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard let self, self.state.isExpanded, !self.state.isSaveSheetPresented else { return }
            self.terminalController.focusTerminal()
        }
    }

    private func handlePreferredContentSize(_ newSize: CGSize) {
        guard newSize.width > 10, newSize.height > 10 else { return }
        lastKnownContentSize = newSize

        if state.isExpanded {
            let target = CGSize(
                width: max(newSize.width, CornertermTheme.expandedWidth + CornertermTheme.shadowPadding * 2),
                height: newSize.height
            )
            repositionPanel(to: target)
        } else if collapseResizeTask == nil {
            repositionPanel(to: newSize)
        }
    }

    private func targetScreen() -> NSScreen? {
        NSScreen.main ?? panel.screen ?? NSScreen.screens.first
    }

    private func repositionPanel(to size: CGSize) {
        guard let screen = targetScreen() else { return }
        let visible = screen.visibleFrame
        let margin = CornertermTheme.screenEdgeMargin
        let pad = CornertermTheme.shadowPadding

        // Keep the visible card/pill strictly 18 pt from the right and bottom edges.
        let originX = visible.maxX - margin - size.width + pad
        let originY = visible.minY + margin - pad

        let targetFrame = NSRect(x: originX, y: originY, width: size.width, height: size.height).integral
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }
    }

    private func observeScreenChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.repositionPanel(to: self.lastKnownContentSize)
            }
        }
    }

    private func installLocalKeyMonitor() {
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleLocalKeyDown(event)
        }
    }

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        guard state.isExpanded, panel.isKeyWindow else { return event }

        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // ⌘Q quits when expanded (works even if the save sheet is open)
        if modifiers == .command, chars == "q" {
            NSApp.terminate(nil)
            return nil
        }

        // Escape dismisses Save sheet first, or collapses the panel
        if event.keyCode == 53, modifiers.isEmpty {
            if state.isSaveSheetPresented {
                state.cancelSaveSheet()
            } else {
                collapse()
            }
            return nil
        }

        // Let normal editing shortcuts (⌘C/⌘V/⌘A/⌘X) pass through to text fields inside Save sheet
        if state.isSaveSheetPresented {
            return event
        }

        if modifiers == .command {
            if let digit = Int(chars), (1...9).contains(digit) {
                state.runSavedCommand(atOneBasedIndex: digit)
                return nil
            }

            switch chars {
            case "k":
                terminalController.clearTerminal()
                return nil
            case "c":
                terminalController.copySelectionOrOutput()
                return nil
            case "v":
                terminalController.pasteFromClipboard()
                return nil
            case "n":
                state.presentSaveSheet()
                return nil
            default:
                break
            }
        }

        return event
    }
}
