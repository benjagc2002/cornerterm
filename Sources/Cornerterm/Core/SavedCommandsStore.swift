import Foundation

struct SavedCommand: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var label: String
    var command: String

    init(id: UUID = UUID(), label: String, command: String) {
        self.id = id
        self.label = label
        self.command = command
    }
}

enum SavedCommandsStoreError: Error, Equatable, Sendable {
    case invalidLabel
    case invalidCommand
}

struct SavedCommandsStore: Sendable {
    let fileURL: URL

    init(fileURL: URL = SavedCommandsStore.defaultFileURL) {
        self.fileURL = fileURL
    }

    static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Cornerterm", isDirectory: true)
            .appendingPathComponent("commands.json", isDirectory: false)
    }

    func load() throws -> [SavedCommand] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        let data = try Data(contentsOf: fileURL)
        if data.isEmpty {
            return []
        }
        let decoder = JSONDecoder()
        return try decoder.decode([SavedCommand].self, from: data)
    }

    func save(_ commands: [SavedCommand]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(commands)
        try data.write(to: fileURL, options: [.atomic])
    }

    func append(label: String, command: String) throws -> [SavedCommand] {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCommand = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLabel.isEmpty else {
            throw SavedCommandsStoreError.invalidLabel
        }
        guard !trimmedCommand.isEmpty else {
            throw SavedCommandsStoreError.invalidCommand
        }
        var current = (try? load()) ?? []
        current.append(SavedCommand(label: trimmedLabel, command: trimmedCommand))
        try save(current)
        return current
    }

    func remove(id: UUID) throws -> [SavedCommand] {
        var current = try load()
        current.removeAll { $0.id == id }
        try save(current)
        return current
    }
}
