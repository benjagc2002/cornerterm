import Carbon
import Foundation
import os

struct HotkeyConfiguration: Sendable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32

    /// Single constant defining the global expand/collapse shortcut: Control + ` (backtick).
    static let togglePanel = HotkeyConfiguration(
        keyCode: UInt32(kVK_ANSI_Grave),
        modifiers: UInt32(controlKey)
    )
}

@MainActor
final class GlobalHotkeyManager {
    private static let logger = Logger(subsystem: "io.github.benjagc2002.cornerterm", category: "Hotkey")
    private static let signature: OSType = 0x4354524D // 'CTRM'

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private let configuration: HotkeyConfiguration
    private let onTrigger: @MainActor () -> Void

    init(
        configuration: HotkeyConfiguration = .togglePanel,
        onTrigger: @escaping @MainActor () -> Void
    ) {
        self.configuration = configuration
        self.onTrigger = onTrigger
    }

    func register() {
        unregister()

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonHotKeyHandler,
            1,
            &eventSpec,
            userData,
            &eventHandlerRef
        )

        guard installStatus == noErr else {
            Self.logger.error("InstallEventHandler failed with OSStatus \(installStatus)")
            return
        }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: 1)
        let registerStatus = RegisterEventHotKey(
            configuration.keyCode,
            configuration.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if registerStatus != noErr {
            Self.logger.error("RegisterEventHotKey failed with OSStatus \(registerStatus)")
            unregister()
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    private func handleHotKeyMatch(signature: OSType, id: UInt32) -> OSStatus {
        guard signature == Self.signature, id == 1 else {
            return OSStatus(eventNotHandledErr)
        }
        onTrigger()
        return noErr
    }

    private static let carbonHotKeyHandler: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else { return OSStatus(eventNotHandledErr) }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr else { return OSStatus(eventNotHandledErr) }
        let signature = hotKeyID.signature
        let id = hotKeyID.id
        let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
        return MainActor.assumeIsolated {
            manager.handleHotKeyMatch(signature: signature, id: id)
        }
    }
}
