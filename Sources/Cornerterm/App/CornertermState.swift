import Foundation
import Observation
import os

@MainActor
@Observable
final class CornertermState {
    private static let logger = Logger(subsystem: "io.github.benjagc2002.cornerterm", category: "State")

    var isExpanded: Bool = false
    var runState: CommandRunState = .idle
    var currentDirectory: String = NSHomeDirectory()
    var gitBranch: String? = nil
    var savedCommands: [SavedCommand] = []
    var activeSavedCommandID: UUID? = nil

    var lastTypedCommand: String = ""
    var currentInputLine: String = ""

    var isSaveSheetPresented: Bool = false
    var draftLabel: String = ""
    var draftCommand: String = ""
    var showCopiedFeedback: Bool = false

    var now: Date = Date()

    @ObservationIgnored let store: SavedCommandsStore
    @ObservationIgnored let localizationBundle: Bundle
    @ObservationIgnored var onRequestExpand: (() -> Void)?
    @ObservationIgnored var onRequestCollapse: (() -> Void)?
    @ObservationIgnored var onRunCommand: ((String) -> Void)?
    @ObservationIgnored var onClearTerminal: (() -> Void)?
    @ObservationIgnored var onCopyOutput: (() -> Void)?
    @ObservationIgnored var onFocusTerminal: (() -> Void)?

    @ObservationIgnored private var tickerTask: Task<Void, Never>?
    @ObservationIgnored private var copiedFeedbackTask: Task<Void, Never>?

    init(
        store: SavedCommandsStore = SavedCommandsStore(),
        currentDirectory: String = NSHomeDirectory(),
        gitBranch: String? = nil,
        resolveGitBranch: Bool = true,
        loadSavedCommands: Bool = true,
        localizationBundle: Bundle = .main
    ) {
        self.store = store
        self.currentDirectory = currentDirectory
        self.localizationBundle = localizationBundle
        self.gitBranch = resolveGitBranch ? GitBranchResolver.branch(forDirectory: currentDirectory) : gitBranch
        if loadSavedCommands {
            reloadSavedCommands()
        }
    }

    func localized(_ key: String) -> String {
        localizationBundle.localizedString(forKey: key, value: nil, table: nil)
    }

    func localizedFormat(_ key: String, _ value: Int) -> String {
        String(format: localized(key), value)
    }

    func reloadSavedCommands() {
        do {
            savedCommands = try store.load()
        } catch {
            Self.logger.error("Failed to load commands.json: \(error.localizedDescription, privacy: .public)")
            savedCommands = []
        }
    }

    // MARK: - OSC 133 & Shell Input Tracking

    func handleOSC133Event(_ event: OSC133Event) {
        switch event {
        case .commandExecuted(let command):
            let resolved = resolveExecutedCommand(command)
            if !resolved.isEmpty {
                lastTypedCommand = resolved
            }
            currentInputLine = ""
            let displayName = resolved.isEmpty ? "shell" : resolved
            now = Date()
            runState = .running(command: displayName, startedAt: now)
            syncActiveChip(for: resolved)
            restartTicker()

        case .commandFinished(let exitCode):
            let code = exitCode ?? 0
            let displayName = runState.commandName
                ?? (lastTypedCommand.isEmpty ? "shell" : lastTypedCommand)
            now = Date()
            if code == 0 {
                runState = .succeeded(command: displayName, finishedAt: now, exitCode: 0)
            } else {
                runState = .failed(command: displayName, finishedAt: now, exitCode: code)
            }
            restartTicker()

        case .currentDirectoryChanged(let path):
            currentDirectory = path
            gitBranch = GitBranchResolver.branch(forDirectory: path)

        case .promptStart:
            gitBranch = GitBranchResolver.branch(forDirectory: currentDirectory)

        case .commandInputStart:
            break
        }
    }

    /// Tracks raw keystroke bytes sent to the PTY while idle so ⌘N can pre-fill
    /// a command typed at the prompt even before pressing Return.
    func recordUserInputBytes(_ bytes: ArraySlice<UInt8>) {
        guard !runState.isRunning else { return }
        for byte in bytes {
            switch byte {
            case 0x0D, 0x0A: // CR / LF
                let trimmed = currentInputLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    lastTypedCommand = trimmed
                }
                currentInputLine = ""
            case 0x7F, 0x08: // Backspace / DEL
                if !currentInputLine.isEmpty {
                    currentInputLine.removeLast()
                }
            case 0x03, 0x15: // Ctrl+C / Ctrl+U
                currentInputLine = ""
            case 0x20...0x7E:
                currentInputLine.append(Character(UnicodeScalar(byte)))
            default:
                break
            }
        }
    }

    private func resolveExecutedCommand(_ oscCommand: String?) -> String {
        if let oscCommand, !oscCommand.isEmpty {
            return oscCommand
        }
        let pending = currentInputLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pending.isEmpty {
            return pending
        }
        return lastTypedCommand
    }

    private func syncActiveChip(for command: String) {
        if let match = savedCommands.first(where: { $0.command == command }) {
            activeSavedCommandID = match.id
        } else if let activeID = activeSavedCommandID,
                  let active = savedCommands.first(where: { $0.id == activeID }),
                  active.command != command {
            activeSavedCommandID = nil
        }
    }

    // MARK: - Saved Commands Actions

    func runSavedCommand(_ saved: SavedCommand) {
        activeSavedCommandID = saved.id
        lastTypedCommand = saved.command
        currentInputLine = ""
        onRunCommand?(saved.command)
        onFocusTerminal?()
    }

    func runSavedCommand(atOneBasedIndex index: Int) {
        let zeroBased = index - 1
        guard zeroBased >= 0, zeroBased < savedCommands.count else { return }
        runSavedCommand(savedCommands[zeroBased])
    }

    func presentSaveSheet() {
        let candidate = currentInputLine.trimmingCharacters(in: .whitespacesAndNewlines)
        draftCommand = candidate.isEmpty ? lastTypedCommand : candidate
        draftLabel = ""
        isSaveSheetPresented = true
    }

    func cancelSaveSheet() {
        isSaveSheetPresented = false
        onFocusTerminal?()
    }

    func commitSaveSheet() {
        let label = draftLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let command = draftCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, !command.isEmpty else { return }

        do {
            savedCommands = try store.append(label: label, command: command)
            isSaveSheetPresented = false
            onFocusTerminal?()
        } catch {
            Self.logger.error("Failed to save command: \(error.localizedDescription, privacy: .public)")
        }
    }

    func deleteSavedCommand(id: UUID) {
        do {
            savedCommands = try store.remove(id: id)
            if activeSavedCommandID == id {
                activeSavedCommandID = nil
            }
        } catch {
            Self.logger.error("Failed to delete command: \(error.localizedDescription, privacy: .public)")
        }
    }

    func triggerCopiedFeedback() {
        showCopiedFeedback = true
        copiedFeedbackTask?.cancel()
        copiedFeedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.showCopiedFeedback = false
        }
    }

    // MARK: - Display Strings

    var abbreviatedDirectory: String {
        StatusFormatting.abbreviatePath(currentDirectory)
    }

    var pillStatusText: String {
        switch runState {
        case .idle:
            return localized("status.ready")
        case .running(let command, let startedAt):
            let label = displayLabelForCommand(command)
            let elapsed = StatusFormatting.elapsed(from: startedAt, to: now)
            return "\(label) · \(elapsed)"
        case .succeeded(let command, let finishedAt, _):
            let label = displayLabelForCommand(command)
            let rel = StatusFormatting.relative(from: finishedAt, to: now, bundle: localizationBundle)
            return "\(label) · \(rel)"
        case .failed(let command, _, let exitCode):
            let label = displayLabelForCommand(command)
            let failedText = localizedFormat("status.failed_exit", exitCode)
            return "\(label) · \(failedText)"
        }
    }

    var footerStatusText: String {
        switch runState {
        case .idle:
            return localizedFormat("status.ready_exit", 0)
        case .running(_, let startedAt):
            let elapsed = StatusFormatting.elapsed(from: startedAt, to: now)
            return "\(localized("status.running")) · \(elapsed)"
        case .succeeded(_, _, let exitCode):
            return localizedFormat("status.ready_exit", exitCode)
        case .failed(_, _, let exitCode):
            let failed = localized("status.failed")
            let exit = localizedFormat("status.exit", exitCode)
            return "\(failed) · \(exit)"
        }
    }

    private func displayLabelForCommand(_ command: String) -> String {
        if let saved = savedCommands.first(where: { $0.command == command }) {
            return saved.label
        }
        return StatusFormatting.displayCommand(command)
    }

    // MARK: - Timer

    private func restartTicker() {
        tickerTask?.cancel()
        tickerTask = nil

        let interval: Duration
        switch runState {
        case .running:
            interval = .seconds(1)
        case .succeeded:
            interval = .seconds(15)
        case .idle, .failed:
            return
        }

        tickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { break }
                self.now = Date()
            }
        }
    }
}
