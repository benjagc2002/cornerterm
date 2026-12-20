import Foundation

enum CommandRunState: Equatable, Sendable {
    case idle
    case running(command: String, startedAt: Date)
    case succeeded(command: String, finishedAt: Date, exitCode: Int)
    case failed(command: String, finishedAt: Date, exitCode: Int)

    enum Tone: Equatable, Sendable {
        case green
        case blue
        case red
    }

    var tone: Tone {
        switch self {
        case .idle, .succeeded:
            .green
        case .running:
            .blue
        case .failed:
            .red
        }
    }

    var commandName: String? {
        switch self {
        case .idle:
            nil
        case .running(let command, _),
             .succeeded(let command, _, _),
             .failed(let command, _, _):
            command
        }
    }

    var lastExitCode: Int? {
        switch self {
        case .idle, .running:
            nil
        case .succeeded(_, _, let code),
             .failed(_, _, let code):
            code
        }
    }

    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }
}

enum StatusFormatting {
    /// Formats elapsed seconds as `m:ss` (e.g. `1:42`) or `h:mm:ss` when >= 1 hour.
    static func elapsed(from start: Date, to now: Date) -> String {
        let totalSeconds = max(0, Int(now.timeIntervalSince(start)))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    /// Formats a localized relative time string (e.g. "just now", "2m ago").
    static func relative(from date: Date, to now: Date, bundle: Bundle = .main) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 10 {
            return bundle.localizedString(forKey: "time.just_now", value: nil, table: nil)
        } else if seconds < 60 {
            let format = bundle.localizedString(forKey: "time.seconds_ago", value: nil, table: nil)
            return String(format: format, seconds)
        } else if seconds < 3600 {
            let format = bundle.localizedString(forKey: "time.minutes_ago", value: nil, table: nil)
            return String(format: format, seconds / 60)
        } else if seconds < 86_400 {
            let format = bundle.localizedString(forKey: "time.hours_ago", value: nil, table: nil)
            return String(format: format, seconds / 3600)
        } else {
            let format = bundle.localizedString(forKey: "time.days_ago", value: nil, table: nil)
            return String(format: format, seconds / 86_400)
        }
    }

    /// Abbreviates the user's home directory prefix as `~`.
    static func abbreviatePath(_ path: String, homeDirectory: String = NSHomeDirectory()) -> String {
        guard !path.isEmpty else { return "~" }
        let normalizedHome = homeDirectory.hasSuffix("/") ? String(homeDirectory.dropLast()) : homeDirectory
        if path == normalizedHome {
            return "~"
        }
        if path.hasPrefix(normalizedHome + "/") {
            return "~" + path.dropFirst(normalizedHome.count)
        }
        return path
    }

    /// Produces a compact display label for a shell command line.
    static func displayCommand(_ raw: String, maxLength: Int = 32) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard collapsed.count > maxLength else { return collapsed }
        return String(collapsed.prefix(maxLength - 1)) + "…"
    }
}
