import Foundation
import Carbon

/// Registers a global macOS hotkey (Control + Option + Command + R) using Carbon
/// so users can toggle Dashu on/off anywhere without requiring Accessibility permission.
@MainActor
public final class GlobalHotkeyManager {
    nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    nonisolated(unsafe) private var handlerRef: EventHandlerRef?
    private let onTrigger: () -> Void

    public init(onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
    }

    public func registerDefaultHotkey() {
        unregister()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    manager.onTrigger()
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &handlerRef
        )
        guard status == noErr else { return }

        // Keycode 15 = 'R', Modifiers = Control + Option + Command
        let hotKeyID = EventHotKeyID(signature: OSType(0x44534855), id: 1) // "DSHU"
        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_R),
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    public func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = handlerRef {
            RemoveEventHandler(handler)
            handlerRef = nil
        }
    }

    deinit {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
        }
        if let handler = handlerRef {
            RemoveEventHandler(handler)
        }
    }
}
