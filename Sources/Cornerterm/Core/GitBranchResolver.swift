import Foundation

/// Lightweight, subprocess-free git branch resolver that reads `.git/HEAD`
/// while walking up parent directories (supporting worktrees and submodules).
enum GitBranchResolver {
    static func branch(forDirectory path: String) -> String? {
        guard !path.isEmpty else { return nil }
        var current = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        let fm = FileManager.default

        while true {
            let dotGit = current.appendingPathComponent(".git", isDirectory: false)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dotGit.path, isDirectory: &isDir) {
                let gitDirURL: URL?
                if isDir.boolValue {
                    gitDirURL = dotGit
                } else {
                    gitDirURL = resolveGitDirFile(dotGit, relativeTo: current)
                }

                if let gitDirURL {
                    return readHeadBranch(in: gitDirURL)
                }
            }

            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }

        return nil
    }

    private static func resolveGitDirFile(_ fileURL: URL, relativeTo repoRoot: URL) -> URL? {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }
        let firstLine = content.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let prefix = "gitdir:"
        guard firstLine.lowercased().hasPrefix(prefix) else { return nil }
        let target = firstLine.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty else { return nil }
        if target.hasPrefix("/") {
            return URL(fileURLWithPath: target, isDirectory: true)
        }
        return repoRoot.appendingPathComponent(target, isDirectory: true).standardizedFileURL
    }

    private static func readHeadBranch(in gitDir: URL) -> String? {
        let headURL = gitDir.appendingPathComponent("HEAD", isDirectory: false)
        guard let raw = try? String(contentsOf: headURL, encoding: .utf8) else {
            return nil
        }
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }

        let refPrefix = "ref: refs/heads/"
        if line.hasPrefix(refPrefix) {
            return String(line.dropFirst(refPrefix.count))
        }
        if line.hasPrefix("ref: ") {
            return String(line.dropFirst("ref: ".count))
        }
        // Detached HEAD commit hash
        return String(line.prefix(7))
    }
}
