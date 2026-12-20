import AppKit
@preconcurrency import SwiftTerm
import SwiftUI
import os

@MainActor
final class CornertermTerminalView: LocalProcessTerminalView {
    var onUserInput: ((ArraySlice<UInt8>) -> Void)?
    var onProcessOutput: ((ArraySlice<UInt8>) -> Void)?

    override func send(source: TerminalView, data: ArraySlice<UInt8>) {
        onUserInput?(data)
        super.send(source: source, data: data)
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        onProcessOutput?(slice)
        super.dataReceived(slice: slice)
    }

    func bell(source: TerminalView) {
        // Cornerterm emits no notifications or alert sounds of any kind.
    }
}

@MainActor
final class CornertermTerminalController: NSObject, LocalProcessTerminalViewDelegate {
    nonisolated private static let logger = Logger(subsystem: "io.github.benjagc2002.cornerterm", category: "Terminal")

    let terminalView: CornertermTerminalView
    private let shellIntegration: ShellIntegration
    private var oscParser = OSC133Parser()
    private weak var state: CornertermState?
    private var hasStartedShell = false

    init(state: CornertermState, shellIntegration: ShellIntegration = ShellIntegration()) {
        self.state = state
        self.shellIntegration = shellIntegration

        // Non-zero initial frame ensures sensible PTY dimensions even before first expand.
        let initialFrame = NSRect(
            x: 0,
            y: 0,
            width: CornertermTheme.expandedWidth - 44,
            height: CornertermTheme.terminalHeight - 20
        )
        self.terminalView = CornertermTerminalView(frame: initialFrame)
        super.init()

        configureTerminalAppearance()
        configureObservers()
    }

    private func configureTerminalAppearance() {
        terminalView.processDelegate = self
        terminalView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        terminalView.nativeBackgroundColor = CornertermTheme.terminalBackgroundNS
        terminalView.nativeForegroundColor = CornertermTheme.terminalForegroundNS
        terminalView.caretColor = CornertermTheme.terminalCursorNS
        terminalView.selectedTextBackgroundColor = CornertermTheme.terminalSelectionNS
        terminalView.optionAsMetaKey = true
        terminalView.wantsLayer = true
        terminalView.layer?.backgroundColor = CornertermTheme.terminalBackgroundNS.cgColor

        let palette: [SwiftTerm.Color] = [
            // Normal ANSI 0-7
            Self.ansiColor(0x15, 0x17, 0x1E), // black
            Self.ansiColor(0xFF, 0x7B, 0x72), // red
            Self.ansiColor(0x7E, 0xE2, 0xA0), // green
            Self.ansiColor(0xF5, 0xC2, 0x6B), // yellow
            Self.ansiColor(0x8F, 0xB4, 0xFF), // blue
            Self.ansiColor(0xD2, 0xA8, 0xFF), // magenta
            Self.ansiColor(0x79, 0xC0, 0xFF), // cyan
            Self.ansiColor(0xCF, 0xD6, 0xE4), // white
            // Bright ANSI 8-15
            Self.ansiColor(0x6B, 0x74, 0x87), // bright black (dim)
            Self.ansiColor(0xFF, 0x93, 0x8A), // bright red
            Self.ansiColor(0x9B, 0xEC, 0xB6), // bright green
            Self.ansiColor(0xF8, 0xD2, 0x8A), // bright yellow
            Self.ansiColor(0xAD, 0xCA, 0xFF), // bright blue
            Self.ansiColor(0xE2, 0xC5, 0xFF), // bright magenta
            Self.ansiColor(0xA5, 0xD6, 0xFF), // bright cyan
            Self.ansiColor(0xFF, 0xFF, 0xFF), // bright white
        ]
        terminalView.installColors(palette)
    }

    private static func ansiColor(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> SwiftTerm.Color {
        SwiftTerm.Color(red: UInt16(r) * 257, green: UInt16(g) * 257, blue: UInt16(b) * 257)
    }

    private func configureObservers() {
        terminalView.onUserInput = { [weak self] bytes in
            self?.state?.recordUserInputBytes(bytes)
        }

        terminalView.onProcessOutput = { [weak self] slice in
            guard let self else { return }
            let events = self.oscParser.feed(slice)
            for event in events {
                self.state?.handleOSC133Event(event)
            }
        }
    }

    func startShellIfNeeded() {
        guard !hasStartedShell else { return }
        hasStartedShell = true
        oscParser.reset()
        launchShell()
    }

    private func launchShell() {
        let config = shellIntegration.makeLaunchConfiguration()
        terminalView.startProcess(
            executable: config.executable,
            args: config.args,
            environment: config.environment,
            execName: config.execName,
            currentDirectory: NSHomeDirectory()
        )
    }

    func runCommand(_ command: String) {
        startShellIfNeeded()
        terminalView.send(txt: command + "\r")
    }

    func clearTerminal() {
        // Erase scrollback (CSI 3 J), erase display (CSI 2 J), move cursor home (CSI H), then Ctrl+L.
        terminalView.feed(text: "\u{1B}[3J\u{1B}[2J\u{1B}[H")
        terminalView.send(data: [0x0C][...])
    }

    func copySelectionOrOutput() {
        let textToCopy: String?
        if let selection = terminalView.getSelection(), !selection.isEmpty {
            textToCopy = selection
        } else {
            let data = terminalView.getTerminal().getBufferAsData(kind: .active, encoding: .utf8)
            if let raw = String(data: data, encoding: .utf8) {
                let cleaned = raw
                    .split(separator: "\n", omittingEmptySubsequences: false)
                    .map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
                    .joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                textToCopy = cleaned.isEmpty ? nil : cleaned
            } else {
                textToCopy = nil
            }
        }

        guard let textToCopy else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(textToCopy, forType: .string)
        state?.triggerCopiedFeedback()
    }

    func pasteFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            return
        }
        terminalView.send(txt: text)
    }

    func focusTerminal() {
        terminalView.window?.makeFirstResponder(terminalView)
    }

    func terminateShell() {
        terminalView.terminate()
    }

    // MARK: - LocalProcessTerminalViewDelegate

    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let directory, !directory.isEmpty else { return }
        let path: String
        if let url = URL(string: directory), url.isFileURL {
            path = url.path(percentEncoded: false)
        } else {
            path = directory
        }
        Task { @MainActor [weak self] in
            self?.state?.handleOSC133Event(.currentDirectoryChanged(path: path))
        }
    }

    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) {
        Self.logger.info("Shell exited with code \(exitCode ?? -1); restarting login shell")
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.hasStartedShell = false
            try? await Task.sleep(for: .milliseconds(250))
            self.startShellIfNeeded()
        }
    }
}

/// Hosts the retained `CornertermTerminalView` inside SwiftUI without ever recreating
/// or tearing down the underlying PTY when Cornerterm collapses and expands.
struct TerminalContainerView: NSViewRepresentable {
    let terminalView: CornertermTerminalView

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: .zero)
        container.wantsLayer = true
        container.layer?.backgroundColor = CornertermTheme.terminalBackgroundNS.cgColor
        attachTerminal(to: container)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if terminalView.superview !== nsView {
            attachTerminal(to: nsView)
        }
    }

    private func attachTerminal(to container: NSView) {
        terminalView.removeFromSuperview()
        terminalView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(terminalView)
        NSLayoutConstraint.activate([
            terminalView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            terminalView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            terminalView.topAnchor.constraint(equalTo: container.topAnchor),
            terminalView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }
}
