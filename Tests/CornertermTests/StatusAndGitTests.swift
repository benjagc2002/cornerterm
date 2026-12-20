import Foundation
import Testing
@testable import Cornerterm

@Suite("Status Formatting & Git Resolver")
struct StatusAndGitTests {
    @Test func `formats elapsed duration cleanly`() {
        let start = Date(timeIntervalSince1970: 1_000)
        #expect(StatusFormatting.elapsed(from: start, to: start.addingTimeInterval(0)) == "0:00")
        #expect(StatusFormatting.elapsed(from: start, to: start.addingTimeInterval(8)) == "0:08")
        #expect(StatusFormatting.elapsed(from: start, to: start.addingTimeInterval(102)) == "1:42")
        #expect(StatusFormatting.elapsed(from: start, to: start.addingTimeInterval(3665)) == "1:01:05")
    }

    @Test func `abbreviates home directory path`() {
        #expect(StatusFormatting.abbreviatePath("/Users/alice", homeDirectory: "/Users/alice") == "~")
        #expect(StatusFormatting.abbreviatePath("/Users/alice/projects", homeDirectory: "/Users/alice") == "~/projects")
        #expect(StatusFormatting.abbreviatePath("/tmp/work", homeDirectory: "/Users/alice") == "/tmp/work")
    }

    @Test func `resolves git branch from directory and subdirectories`() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CornertermGitTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dotGit = root.appendingPathComponent(".git", isDirectory: true)
        let nested = root.appendingPathComponent("Sources/Sub", isDirectory: true)
        try FileManager.default.createDirectory(at: dotGit, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try "ref: refs/heads/feature/demo\n".write(
            to: dotGit.appendingPathComponent("HEAD"),
            atomically: true,
            encoding: .utf8
        )

        #expect(GitBranchResolver.branch(forDirectory: root.path) == "feature/demo")
        #expect(GitBranchResolver.branch(forDirectory: nested.path) == "feature/demo")
    }

    @Test func `shell integration prepares ZDOTDIR wrapper files`() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CornertermShellTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let integration = ShellIntegration(integrationDirectory: dir)
        let config = integration.makeLaunchConfiguration(baseEnvironment: [
            "SHELL": "/bin/zsh",
            "HOME": "/Users/test"
        ])

        #expect(config.executable == "/bin/zsh")
        #expect(config.args == ["-l"])
        #expect(config.environment.contains("ZDOTDIR=\(dir.path)"))
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent(".zshrc").path))
        let zshrc = try String(contentsOf: dir.appendingPathComponent(".zshrc"), encoding: .utf8)
        #expect(zshrc.contains("133;C"))
        #expect(zshrc.contains("133;D"))

        // Verify generated zsh files pass zsh -n syntax check and emit parseable OSC 133 hooks
        for file in [".zshenv", ".zprofile", ".zshrc"] {
            let check = Process()
            check.executableURL = URL(fileURLWithPath: "/bin/zsh")
            check.arguments = ["-n", dir.appendingPathComponent(file).path]
            try check.run()
            check.waitUntilExit()
            #expect(check.terminationStatus == 0)
        }

        let fakeHome = dir.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeHome, withIntermediateDirectories: true)
        try "export CORNERTERM_USER_ZSHRC_LOADED=yes\n".write(
            to: fakeHome.appendingPathComponent(".zshrc"),
            atomically: true,
            encoding: .utf8
        )

        let probe = Process()
        probe.executableURL = URL(fileURLWithPath: "/bin/zsh")
        probe.arguments = [
            "-c",
            """
            source "$ZDOTDIR/.zshrc"
            print -rn -- "LOADED=$CORNERTERM_USER_ZSHRC_LOADED|"
            __cornerterm_preexec "pod install"
            (exit 42); __cornerterm_precmd
            """
        ]
        probe.environment = [
            "HOME": fakeHome.path,
            "ZDOTDIR": dir.path,
            "PATH": "/usr/bin:/bin"
        ]
        let pipe = Pipe()
        probe.standardOutput = pipe
        try probe.run()
        probe.waitUntilExit()
        #expect(probe.terminationStatus == 0)

        let rawOutput = pipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(decoding: rawOutput, as: UTF8.self)
        #expect(text.contains("LOADED=yes|"))

        var parser = OSC133Parser()
        let events = parser.feed(rawOutput)
        #expect(events.contains(.commandExecuted(command: "pod install")))
        #expect(events.contains(.commandFinished(exitCode: 42)))
        #expect(events.contains(.promptStart))
    }

    @Test @MainActor func `state transitions across OSC 133 lifecycle`() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CornertermStateTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = SavedCommandsStore(fileURL: dir.appendingPathComponent("commands.json"))
        let state = CornertermState(store: store)

        #expect(state.runState == .idle)
        #expect(state.runState.tone == .green)

        state.handleOSC133Event(.commandExecuted(command: "flutter build ipa"))
        #expect(state.runState.tone == .blue)
        #expect(state.runState.isRunning)
        #expect(state.lastTypedCommand == "flutter build ipa")

        state.handleOSC133Event(.commandFinished(exitCode: 0))
        #expect(state.runState.tone == .green)
        #expect(state.runState.lastExitCode == 0)

        state.handleOSC133Event(.commandExecuted(command: "pod install"))
        state.handleOSC133Event(.commandFinished(exitCode: 1))
        #expect(state.runState.tone == .red)
        #expect(state.runState.lastExitCode == 1)

        state.presentSaveSheet()
        #expect(state.draftCommand == "pod install")
        state.draftLabel = "pods"
        state.commitSaveSheet()
        #expect(state.savedCommands.count == 1)
        #expect(state.savedCommands[0].label == "pods")
        #expect(try store.load().count == 1)
    }

    @Test func `parses snapshot CLI argument`() {
        #expect(SnapshotCLI.parseOutputDirectory(from: ["Cornerterm"]) == nil)
        #expect(SnapshotCLI.parseOutputDirectory(from: ["Cornerterm", "-snapshot"]) == nil)
        #expect(SnapshotCLI.parseOutputDirectory(from: ["Cornerterm", "-snapshot", "  "]) == nil)
        #expect(SnapshotCLI.parseOutputDirectory(from: ["Cornerterm", "-snapshot", "./docs"]) == "./docs")
    }

    @Test @MainActor func `renders all documentation snapshots offscreen`() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CornertermSnapshotTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        try SnapshotRenderer.renderAll(to: dir)

        let pngHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47]
        for fileName in SnapshotRenderer.outputFileNames {
            let fileURL = dir.appendingPathComponent(fileName)
            #expect(FileManager.default.fileExists(atPath: fileURL.path))
            let data = try Data(contentsOf: fileURL)
            #expect(data.count > 100)
            #expect(Array(data.prefix(4)) == pngHeader)
        }
    }
}
