import AppKit
import SwiftUI

enum SnapshotCLI {
    /// Parses `-snapshot <dir>` from CLI arguments.
    static func parseOutputDirectory(from arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "-snapshot") else {
            return nil
        }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else {
            return nil
        }
        let path = arguments[valueIndex].trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }
}

enum SnapshotError: Error, LocalizedError {
    case renderFailed(String)
    case encodeFailed(String)

    var errorDescription: String? {
        switch self {
        case .renderFailed(let name):
            "Failed to render snapshot image for \(name)"
        case .encodeFailed(let name):
            "Failed to encode PNG data for \(name)"
        }
    }
}

@MainActor
enum SnapshotRenderer {
    static let outputFileNames: [String] = [
        "pill-ready.png",
        "pill-running.png",
        "pill-failed.png",
        "expanded.png"
    ]

    private static var englishBundle: Bundle {
        if let path = Bundle.main.path(forResource: "en", ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    static func renderAll(to directoryURL: URL) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let fixedNow = Date(timeIntervalSince1970: 1_760_000_000)
        let bundle = englishBundle

        // 1. pill-ready.png
        let readyState = makeDemoState(
            runState: .idle,
            savedCommands: [],
            now: fixedNow,
            bundle: bundle
        )
        try renderPNG(
            CollapsedPillView(state: readyState)
                .padding(.top, 20)
                .padding(.horizontal, 28)
                .padding(.bottom, 32),
            to: directoryURL.appendingPathComponent("pill-ready.png")
        )

        // 2. pill-running.png ("npm run build · 1:42", blue)
        let runningState = makeDemoState(
            runState: .running(command: "npm run build", startedAt: fixedNow.addingTimeInterval(-102)),
            savedCommands: [],
            now: fixedNow,
            bundle: bundle
        )
        try renderPNG(
            CollapsedPillView(state: runningState)
                .padding(.top, 20)
                .padding(.horizontal, 28)
                .padding(.bottom, 32),
            to: directoryURL.appendingPathComponent("pill-running.png")
        )

        // 3. pill-failed.png ("pod install · failed (exit 1)", red)
        let failedState = makeDemoState(
            runState: .failed(command: "pod install", finishedAt: fixedNow, exitCode: 1),
            savedCommands: [],
            now: fixedNow,
            bundle: bundle
        )
        try renderPNG(
            CollapsedPillView(state: failedState)
                .padding(.top, 20)
                .padding(.horizontal, 28)
                .padding(.bottom, 32),
            to: directoryURL.appendingPathComponent("pill-failed.png")
        )

        // 4. expanded.png
        let testCommand = SavedCommand(label: "test", command: "npm test")
        let buildCommand = SavedCommand(label: "build", command: "npm run build")
        let deployCommand = SavedCommand(label: "deploy", command: "npm run deploy")

        let expandedState = makeDemoState(
            runState: .succeeded(command: "npm test", finishedAt: fixedNow, exitCode: 0),
            savedCommands: [testCommand, buildCommand, deployCommand],
            activeSavedCommandID: testCommand.id,
            now: fixedNow,
            bundle: bundle
        )
        expandedState.isExpanded = true

        let expandedCard = ExpandedCardView(state: expandedState) {
            DemoTerminalTranscriptView()
        }
        .padding(.top, 24)
        .padding(.horizontal, 38)
        .padding(.bottom, 50)

        try renderPNG(
            expandedCard,
            to: directoryURL.appendingPathComponent("expanded.png")
        )
    }

    private static func makeDemoState(
        runState: CommandRunState,
        savedCommands: [SavedCommand],
        activeSavedCommandID: UUID? = nil,
        now: Date,
        bundle: Bundle
    ) -> CornertermState {
        let state = CornertermState(
            currentDirectory: "~/projects/demo",
            gitBranch: "main",
            resolveGitBranch: false,
            loadSavedCommands: false,
            localizationBundle: bundle
        )
        state.runState = runState
        state.savedCommands = savedCommands
        state.activeSavedCommandID = activeSavedCommandID
        state.now = now
        return state
    }

    private static func renderPNG<V: View>(_ view: V, to url: URL) throws {
        let content = view
            .environment(\.locale, Locale(identifier: "en"))
            .preferredColorScheme(.dark)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 2.0
        renderer.isOpaque = false

        guard let cgImage = renderer.cgImage else {
            throw SnapshotError.renderFailed(url.lastPathComponent)
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        bitmap.size = NSSize(
            width: CGFloat(cgImage.width) / renderer.scale,
            height: CGFloat(cgImage.height) / renderer.scale
        )

        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw SnapshotError.encodeFailed(url.lastPathComponent)
        }

        try pngData.write(to: url, options: .atomic)
    }
}

/// Static styled terminal transcript used exclusively by `-snapshot` mode so documentation
/// screenshots never spawn a live shell or expose real environment details.
private struct DemoTerminalTranscriptView: View {
    private let font = Font.system(size: 12, weight: .regular, design: .monospaced)

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            promptLine("npm test")
            testPassLine("parser handles OSC 133 and OSC 7", timing: "4ms")
            testPassLine("store persists saved commands", timing: "2ms")
            testPassLine("status formats elapsed duration", timing: "1ms")
            HStack(spacing: 0) {
                Text("Test Suites: ")
                    .foregroundStyle(CornertermTheme.textDim)
                Text("3 passed")
                    .foregroundStyle(CornertermTheme.statusGreen)
                Text(", 3 total  ")
                    .foregroundStyle(CornertermTheme.textTerminal)
                Text("(0.42s)")
                    .foregroundStyle(CornertermTheme.textDim)
            }

            Spacer().frame(height: 5)

            promptLine("git status -sb")
            HStack(spacing: 0) {
                Text("## ")
                    .foregroundStyle(CornertermTheme.textDim)
                Text("main")
                    .foregroundStyle(CornertermTheme.statusGreen)
                Text("...")
                    .foregroundStyle(CornertermTheme.textDim)
                Text("origin/main")
                    .foregroundStyle(CornertermTheme.statusBlue)
            }
            HStack(spacing: 0) {
                Text(" M ")
                    .foregroundStyle(CornertermTheme.accentYellow)
                Text("README.md")
                    .foregroundStyle(CornertermTheme.textTerminal)
            }

            Spacer().frame(height: 5)

            HStack(spacing: 0) {
                Text("❯ ")
                    .foregroundStyle(CornertermTheme.statusGreen)
                Rectangle()
                    .fill(CornertermTheme.textTerminal)
                    .frame(width: 7, height: 13)
            }
        }
        .font(font)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func promptLine(_ command: String) -> some View {
        HStack(spacing: 0) {
            Text("❯ ")
                .foregroundStyle(CornertermTheme.statusGreen)
            Text(command)
                .foregroundStyle(CornertermTheme.textPrimary)
        }
    }

    private func testPassLine(_ title: String, timing: String) -> some View {
        HStack(spacing: 0) {
            Text("  ✓ ")
                .foregroundStyle(CornertermTheme.statusGreen)
            Text(title)
                .foregroundStyle(CornertermTheme.textTerminal)
            Text(" (\(timing))")
                .foregroundStyle(CornertermTheme.textDim)
        }
    }
}
