import AppKit

@main
@MainActor
final class CornertermAppDelegate: NSObject, NSApplicationDelegate {
    private var state: CornertermState?
    private var terminalController: CornertermTerminalController?
    private var windowController: CornertermWindowController?
    private var hotkeyManager: GlobalHotkeyManager?

    static func main() {
        if let snapshotPath = SnapshotCLI.parseOutputDirectory(from: CommandLine.arguments) {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            do {
                let outputURL = URL(fileURLWithPath: snapshotPath, isDirectory: true)
                try SnapshotRenderer.renderAll(to: outputURL)
                exit(EXIT_SUCCESS)
            } catch {
                fputs("Cornerterm snapshot error: \(error.localizedDescription)\n", stderr)
                exit(EXIT_FAILURE)
            }
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = CornertermAppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Avoid opening windows, hotkeys, or a live shell when launched as a unit-test host.
        let env = ProcessInfo.processInfo.environment
        if env["XCTestConfigurationFilePath"] != nil || env["XCTestBundlePath"] != nil {
            return
        }

        let state = CornertermState()
        let terminalController = CornertermTerminalController(state: state)
        let windowController = CornertermWindowController(
            state: state,
            terminalController: terminalController
        )

        self.state = state
        self.terminalController = terminalController
        self.windowController = windowController

        terminalController.startShellIfNeeded()
        windowController.showInitialCollapsed()

        let hotkeyManager = GlobalHotkeyManager(configuration: .togglePanel) { [weak windowController] in
            windowController?.toggleExpanded()
        }
        hotkeyManager.register()
        self.hotkeyManager = hotkeyManager
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeyManager?.unregister()
        windowController?.shutdown()
    }
}
