import Foundation
import Testing
@testable import Cornerterm

@Suite("SavedCommandsStore")
struct SavedCommandsStoreTests {
    private func makeTempStoreURL() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CornertermTests-\(UUID().uuidString)", isDirectory: true)
        return dir.appendingPathComponent("commands.json", isDirectory: false)
    }

    @Test func `returns empty list when file does not exist`() throws {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = SavedCommandsStore(fileURL: url)
        let loaded = try store.load()
        #expect(loaded.isEmpty)
    }

    @Test func `saves and reloads commands preserving order and ids`() throws {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = SavedCommandsStore(fileURL: url)
        let commands = [
            SavedCommand(label: "test", command: "make test"),
            SavedCommand(label: "deploy landing", command: "npm run deploy")
        ]

        try store.save(commands)
        #expect(FileManager.default.fileExists(atPath: url.path))

        let reloaded = try store.load()
        #expect(reloaded == commands)
    }

    @Test func `append trims whitespace and persists`() throws {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = SavedCommandsStore(fileURL: url)
        let afterFirst = try store.append(label: "  disco  ", command: "  df -h /  ")
        #expect(afterFirst.count == 1)
        #expect(afterFirst[0].label == "disco")
        #expect(afterFirst[0].command == "df -h /")

        let afterSecond = try store.append(label: "verde", command: "git status -sb")
        #expect(afterSecond.count == 2)
        #expect(try store.load() == afterSecond)
    }

    @Test func `append rejects empty label or command`() throws {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = SavedCommandsStore(fileURL: url)
        #expect(throws: SavedCommandsStoreError.invalidLabel) {
            try store.append(label: "   ", command: "ls")
        }
        #expect(throws: SavedCommandsStoreError.invalidCommand) {
            try store.append(label: "list", command: "\n  ")
        }
    }

    @Test func `remove deletes matching id and persists remaining`() throws {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = SavedCommandsStore(fileURL: url)
        let first = SavedCommand(label: "uno", command: "echo 1")
        let second = SavedCommand(label: "dos", command: "echo 2")
        try store.save([first, second])

        let remaining = try store.remove(id: first.id)
        #expect(remaining == [second])
        #expect(try store.load() == [second])
    }

    @Test func `throws on invalid json payload`() throws {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{not valid json".utf8).write(to: url)

        let store = SavedCommandsStore(fileURL: url)
        #expect(throws: (any Error).self) {
            try store.load()
        }
    }
}
