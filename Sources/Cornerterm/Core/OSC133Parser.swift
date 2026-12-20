import Foundation

/// Events extracted from shell-integration OSC sequences (OSC 133 & OSC 7).
enum OSC133Event: Equatable, Sendable {
    /// OSC 133;A — Prompt started.
    case promptStart
    /// OSC 133;B — Prompt ended, command input started.
    case commandInputStart
    /// OSC 133;C or OSC 133;C;<command> — Command execution started.
    case commandExecuted(command: String?)
    /// OSC 133;D or OSC 133;D;<exitCode> — Command execution finished.
    case commandFinished(exitCode: Int?)
    /// OSC 7;file://<host><path> — Shell reported its current working directory.
    case currentDirectoryChanged(path: String)
}

/// Incremental, chunk-safe parser for OSC 133 (FinalTerm shell integration) and OSC 7 (CWD)
/// escape sequences embedded in raw PTY output.
struct OSC133Parser: Sendable {
    private enum State: Sendable {
        case ground
        case escape
        case oscPayload
        case oscEscape
    }

    private var state: State = .ground
    private var payload: [UInt8] = []
    private let maxPayloadBytes: Int

    init(maxPayloadBytes: Int = 16_384) {
        self.maxPayloadBytes = maxPayloadBytes
    }

    mutating func reset() {
        state = .ground
        payload.removeAll(keepingCapacity: true)
    }

    mutating func feed(_ string: String) -> [OSC133Event] {
        feed(string.utf8)
    }

    mutating func feed<S: Sequence>(_ bytes: S) -> [OSC133Event] where S.Element == UInt8 {
        var events: [OSC133Event] = []

        for byte in bytes {
            switch state {
            case .ground:
                if byte == 0x1B { // ESC
                    state = .escape
                }

            case .escape:
                if byte == 0x5D { // ']' -> OSC start (ESC ])
                    payload.removeAll(keepingCapacity: true)
                    state = .oscPayload
                } else if byte == 0x1B {
                    state = .escape
                } else {
                    state = .ground
                }

            case .oscPayload:
                if byte == 0x07 { // BEL terminates OSC
                    if let event = parsePayload(payload) {
                        events.append(event)
                    }
                    payload.removeAll(keepingCapacity: true)
                    state = .ground
                } else if byte == 0x1B { // Possible ST (ESC \)
                    state = .oscEscape
                } else if byte == 0x18 || byte == 0x1A { // CAN / SUB cancel sequence
                    payload.removeAll(keepingCapacity: true)
                    state = .ground
                } else {
                    if payload.count < maxPayloadBytes {
                        payload.append(byte)
                    } else {
                        payload.removeAll(keepingCapacity: true)
                        state = .ground
                    }
                }

            case .oscEscape:
                if byte == 0x5C { // '\' -> ST terminates OSC
                    if let event = parsePayload(payload) {
                        events.append(event)
                    }
                    payload.removeAll(keepingCapacity: true)
                    state = .ground
                } else if byte == 0x5D { // New OSC started abruptly
                    payload.removeAll(keepingCapacity: true)
                    state = .oscPayload
                } else if byte == 0x1B {
                    payload.removeAll(keepingCapacity: true)
                    state = .escape
                } else {
                    payload.removeAll(keepingCapacity: true)
                    state = .ground
                }
            }
        }

        return events
    }

    /// Parses an already-framed OSC sequence by numeric code and payload bytes
    /// (the bytes following `<code>;`), such as events delivered by SwiftTerm's
    /// `observeOscEvents`.
    static func parse(code: Int, payload: [UInt8]) -> OSC133Event? {
        guard let text = String(bytes: payload, encoding: .utf8), !text.isEmpty else {
            return nil
        }
        switch code {
        case 133:
            return parseOSC133(Substring(text))
        case 7:
            return parseOSC7(Substring(text))
        default:
            return nil
        }
    }

    private func parsePayload(_ bytes: [UInt8]) -> OSC133Event? {
        guard let text = String(bytes: bytes, encoding: .utf8), !text.isEmpty else {
            return nil
        }

        guard let firstSemicolon = text.firstIndex(of: ";") else {
            return nil
        }

        let code = text[..<firstSemicolon]
        let rest = text[text.index(after: firstSemicolon)...]

        switch code {
        case "133":
            return Self.parseOSC133(rest)
        case "7":
            return Self.parseOSC7(rest)
        default:
            return nil
        }
    }

    private static func parseOSC133(_ body: Substring) -> OSC133Event? {
        guard !body.isEmpty else { return nil }

        let marker: Substring
        let remainder: Substring?
        if let semi = body.firstIndex(of: ";") {
            marker = body[..<semi]
            remainder = body[body.index(after: semi)...]
        } else {
            marker = body
            remainder = nil
        }

        switch marker {
        case "A":
            return .promptStart
        case "B":
            return .commandInputStart
        case "C":
            let command = remainder.flatMap { raw -> String? in
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            return .commandExecuted(command: command)
        case "D":
            guard let remainder, !remainder.isEmpty else {
                return .commandFinished(exitCode: nil)
            }
            // Per FinalTerm spec, extra params may follow exit code: 133;D;0;aid=123
            let exitField: Substring
            if let nextSemi = remainder.firstIndex(of: ";") {
                exitField = remainder[..<nextSemi]
            } else {
                exitField = remainder
            }
            let exitCode = Int(exitField.trimmingCharacters(in: .whitespaces))
            return .commandFinished(exitCode: exitCode)
        default:
            return nil
        }
    }

    private static func parseOSC7(_ body: Substring) -> OSC133Event? {
        let raw = String(body)
        if let url = URL(string: raw), url.isFileURL {
            let path = url.path(percentEncoded: false)
            return path.isEmpty ? nil : .currentDirectoryChanged(path: path)
        }
        // Fallback for unencoded spaces in file://host/path
        if raw.hasPrefix("file://") {
            let withoutScheme = raw.dropFirst("file://".count)
            if let slashIdx = withoutScheme.firstIndex(of: "/") {
                let rawPath = String(withoutScheme[slashIdx...])
                let decoded = rawPath.removingPercentEncoding ?? rawPath
                return decoded.isEmpty ? nil : .currentDirectoryChanged(path: decoded)
            }
        }
        return nil
    }
}
