import AppKit
import Carbon.HIToolbox

/// Control-Option-Command-P makes her go away at once, from any app. Needs no permission.
@MainActor enum KillSwitch {
    static let keys = "⌃⌥⌘P"

    private(set) static var status: OSStatus = noErr

    static func start() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { NSApp.terminate(nil) }
            return noErr
        }, 1, &pressed, nil, nil)
        var key: EventHotKeyRef?
        status = RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x50455243, id: 1), GetApplicationEventTarget(), 0, &key)
    }
}
