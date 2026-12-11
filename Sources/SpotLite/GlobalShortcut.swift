import Carbon

@MainActor
final class GlobalShortcut {
    private static let signature: OSType = 0x53504C54 // SPLT

    private var handler: EventHandlerRef?
    private var active: (shortcut: ActivationShortcut, reference: EventHotKeyRef, id: UInt32)?
    private var nextID: UInt32 = 0
    var action: (() -> Void)?

    func bind(_ shortcut: ActivationShortcut) -> OSStatus {
        if active?.shortcut.hasSameKeys(as: shortcut) == true { return noErr }
        guard !isSystemShortcut(shortcut) else { return OSStatus(eventHotKeyExistsErr) }

        let status = installHandler()
        guard status == noErr else { return status }

        nextID &+= 1
        let identifier = EventHotKeyID(signature: Self.signature, id: nextID)
        var reference: EventHotKeyRef?
        let result = RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers, identifier, GetApplicationEventTarget(),
            UInt32(kEventHotKeyExclusive), &reference
        )
        guard result == noErr else { return result }
        guard let reference else { return OSStatus(eventHotKeyInvalidErr) }

        // Keep the old registration until the replacement has been accepted.
        if let active {
            let removal = UnregisterEventHotKey(active.reference)
            if removal != noErr {
                UnregisterEventHotKey(reference)
                return removal
            }
        }
        active = (shortcut, reference, identifier.id)
        return noErr
    }

    private func installHandler() -> OSStatus {
        guard handler == nil else { return noErr }
        let target = GetApplicationEventTarget()
        // A release toggles the panel once even if the user holds the shortcut.
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyReleased)
        )
        return InstallEventHandler(
            target, { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var identifier = EventHotKeyID()
                let result = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier
                )
                guard result == noErr else { return result }

                // The application event target delivers hotkey callbacks on the main event loop.
                return MainActor.assumeIsolated {
                    let shortcut = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
                    guard identifier.signature == GlobalShortcut.signature,
                          identifier.id == shortcut.active?.id else {
                        return OSStatus(eventNotHandledErr)
                    }
                    shortcut.action?()
                    return noErr
                }
            },
            1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
    }

    private func isSystemShortcut(_ shortcut: ActivationShortcut) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
              let shortcuts = list?.takeRetainedValue() as? [[String: NSNumber]] else { return false }
        return shortcuts.contains { entry in
            entry["kHISymbolicHotKeyEnabled"]?.boolValue == true
                && entry["kHISymbolicHotKeyCode"]?.uint32Value == shortcut.keyCode
                && entry["kHISymbolicHotKeyModifiers"].map { $0.uint32Value & ActivationShortcut.modifierMask }
                    == shortcut.modifiers
        }
    }

    func unregister() {
        if let active { UnregisterEventHotKey(active.reference) }
        if let handler { RemoveEventHandler(handler) }
        active = nil
        handler = nil
        action = nil
    }
}
