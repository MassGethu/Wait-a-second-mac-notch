import Carbon.HIToolbox

/// Registers only the chosen hotkey. No global keystroke monitor or Accessibility access is needed.
@MainActor
final class ClipboardShortcut {
    enum Choice: String, CaseIterable, Identifiable {
        case off, controlShiftV, controlOptionV

        var id: Self { self }

        var title: String {
            switch self {
            case .off: "Off"
            case .controlShiftV: "Control–Shift–V"
            case .controlOptionV: "Control–Option–V"
            }
        }

        fileprivate var modifiers: UInt32? {
            switch self {
            case .off: nil
            case .controlShiftV: UInt32(controlKey | shiftKey)
            case .controlOptionV: UInt32(controlKey | optionKey)
            }
        }
    }

    private static let signature: OSType = 0x5741434C  // "WACL"
    private var handler: EventHandlerRef?
    private var key: EventHotKeyRef?
    private var invoke: () -> Void = {}

    func install(_ choice: Choice, invoke: @escaping () -> Void) -> Bool {
        remove()
        guard let modifiers = choice.modifiers else { return true }
        let target = GetApplicationEventTarget()
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var hotkey = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotkey)
            guard status == noErr else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                guard hotkey.signature == ClipboardShortcut.signature, hotkey.id == 1 else { return OSStatus(eventNotHandledErr) }
                Unmanaged<ClipboardShortcut>.fromOpaque(context).takeUnretainedValue().invoke()
                return noErr
            }
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { return false }
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        guard RegisterEventHotKey(UInt32(kVK_ANSI_V), modifiers, id, target, UInt32(kEventHotKeyExclusive), &key) == noErr else {
            remove()
            return false
        }
        self.invoke = invoke
        return true
    }

    func remove() {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
        key = nil
        handler = nil
        invoke = {}
    }
}
