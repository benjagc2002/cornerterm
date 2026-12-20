import Foundation
import Testing
@testable import Cornerterm

@Suite("OSC 133 & OSC 7 Parser")
struct OSC133ParserTests {
    @Test func `parses basic command start and finish with BEL terminator`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]133;C;flutter build ipa\u{07}building...\r\n\u{1B}]133;D;0\u{07}"
        let events = parser.feed(input)

        #expect(events == [
            .commandExecuted(command: "flutter build ipa"),
            .commandFinished(exitCode: 0)
        ])
    }

    @Test func `parses command start without payload and failed exit code with ST terminator`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]133;C\u{1B}\\output\u{1B}]133;D;1\u{1B}\\"
        let events = parser.feed(input)

        #expect(events == [
            .commandExecuted(command: nil),
            .commandFinished(exitCode: 1)
        ])
    }

    @Test func `handles command strings containing semicolons`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]133;C;echo hello; ls -la\u{07}\u{1B}]133;D;0\u{07}"
        let events = parser.feed(input)

        #expect(events == [
            .commandExecuted(command: "echo hello; ls -la"),
            .commandFinished(exitCode: 0)
        ])
    }

    @Test func `parses FinalTerm extra metadata parameters after exit code`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]133;D;127;aid=42\u{07}"
        let events = parser.feed(input)

        #expect(events == [.commandFinished(exitCode: 127)])
    }

    @Test func `parses prompt markers A and B`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]133;A\u{07}❯ \u{1B}]133;B\u{07}"
        let events = parser.feed(input)

        #expect(events == [.promptStart, .commandInputStart])
    }

    @Test func `parses sequences split across arbitrary byte chunks`() {
        var parser = OSC133Parser()
        let full = Array("hello \u{1B}]133;C;pod install\u{07}err\u{1B}]133;D;1\u{1B}\\done".utf8)
        var collected: [OSC133Event] = []

        // Feed one byte at a time to stress chunk boundaries
        for byte in full {
            collected.append(contentsOf: parser.feed([byte]))
        }

        #expect(collected == [
            .commandExecuted(command: "pod install"),
            .commandFinished(exitCode: 1)
        ])
    }

    @Test func `parses OSC 7 working directory with percent-encoded spaces`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]7;file://MacBook.local/Users/alice/My%20Projects/cornerterm\u{07}"
        let events = parser.feed(input)

        #expect(events == [.currentDirectoryChanged(path: "/Users/alice/My Projects/cornerterm")])
    }

    @Test func `parses OSC 7 working directory with unencoded spaces`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]7;file://localhost/Users/alice/My Projects/cornerterm\u{07}"
        let events = parser.feed(input)

        #expect(events == [.currentDirectoryChanged(path: "/Users/alice/My Projects/cornerterm")])
    }

    @Test func `ignores unrelated OSC codes and malformed sequences`() {
        var parser = OSC133Parser()
        let input = "\u{1B}]0;Window Title\u{07}\u{1B}]133;Z\u{07}\u{1B}]999;foo\u{07}\u{1B}]133;D;0\u{07}"
        let events = parser.feed(input)

        #expect(events == [.commandFinished(exitCode: 0)])
    }

    @Test func `recovers cleanly after aborted OSC sequence or oversized payload`() {
        var parser = OSC133Parser(maxPayloadBytes: 16)
        let oversized = "\u{1B}]133;C;" + String(repeating: "a", count: 40) + "\u{07}"
        let valid = "\u{1B}]133;D;2\u{07}"
        let events = parser.feed(oversized + valid)

        #expect(events == [.commandFinished(exitCode: 2)])
    }

    @Test func `parses framed OSC payloads from SwiftTerm observer`() {
        let start = OSC133Parser.parse(code: 133, payload: Array("C;swift test".utf8))
        let end = OSC133Parser.parse(code: 133, payload: Array("D;0".utf8))
        let fail = OSC133Parser.parse(code: 133, payload: Array("D;1".utf8))
        let cwd = OSC133Parser.parse(code: 7, payload: Array("file://mac/Users/dev/cornerterm".utf8))
        let ignored = OSC133Parser.parse(code: 2, payload: Array("Title".utf8))

        #expect(start == .commandExecuted(command: "swift test"))
        #expect(end == .commandFinished(exitCode: 0))
        #expect(fail == .commandFinished(exitCode: 1))
        #expect(cwd == .currentDirectoryChanged(path: "/Users/dev/cornerterm"))
        #expect(ignored == nil)
    }
}
