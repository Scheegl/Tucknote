import Carbon

enum CaptureShortcut: Int, CaseIterable, Identifiable {
    case controlOption = 1, controlShift, optionShift

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .controlOption: return "Control + Option + Space"
        case .controlShift: return "Control + Shift + Space"
        case .optionShift: return "Option + Shift + Space"
        }
    }

    var modifiers: UInt32 {
        switch self {
        case .controlOption: return UInt32(controlKey | optionKey)
        case .controlShift: return UInt32(controlKey | shiftKey)
        case .optionShift: return UInt32(optionKey | shiftKey)
        }
    }
}

final class Hotkey {
    private let shortcut: CaptureShortcut
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: @MainActor () -> Void

    init?(shortcut: CaptureShortcut, action: @escaping @MainActor () -> Void) {
        self.shortcut = shortcut
        self.action = action
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let identifier = EventHotKeyID(signature: 0x4C415446, id: UInt32(shortcut.rawValue))
        let result = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var received = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &received)
            guard status == noErr, received.signature == 0x4C415446 else {
                return OSStatus(eventNotHandledErr)
            }
            let hotkey = Unmanaged<Hotkey>.fromOpaque(context).takeUnretainedValue()
            guard received.id == UInt32(hotkey.shortcut.rawValue) else { return OSStatus(eventNotHandledErr) }
            if #available(macOS 14, *) {
                MainActor.assumeIsolated { hotkey.action() }
            } else {
                Task { @MainActor in hotkey.action() }
            }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { return nil }
        guard RegisterEventHotKey(UInt32(kVK_Space), shortcut.modifiers, identifier,
                                  target, UInt32(kEventHotKeyExclusive), &reference) == noErr else { return nil }
    }

    deinit {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}
