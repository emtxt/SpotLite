import AppKit
import Carbon

enum RecentAppShortcut {
    static func number(for keyCode: Int) -> Int? {
        switch keyCode {
        case kVK_ANSI_1, kVK_ANSI_Keypad1: 1
        case kVK_ANSI_2, kVK_ANSI_Keypad2: 2
        case kVK_ANSI_3, kVK_ANSI_Keypad3: 3
        case kVK_ANSI_4, kVK_ANSI_Keypad4: 4
        case kVK_ANSI_5, kVK_ANSI_Keypad5: 5
        default: nil
        }
    }
}

struct ActivationShortcut: Codable, Equatable {
    static let modifierMask = UInt32(controlKey | optionKey | shiftKey | cmdKey)
    static let initial = Self(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey), keyName: "Space")

    let keyCode: UInt32
    let modifiers: UInt32
    let keyName: String

    var title: String {
        var symbols = ""
        if modifiers & UInt32(controlKey) != 0 { symbols += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { symbols += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { symbols += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { symbols += "⌘" }
        return symbols + keyName
    }

    func hasSameKeys(as other: Self) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    var isReserved: Bool {
        guard modifiers == UInt32(cmdKey) else { return false }
        switch Int(keyCode) {
        case kVK_Return, kVK_ANSI_KeypadEnter: return true
        default: return keyName == "," || keyName == "Q" || RecentAppShortcut.number(for: Int(keyCode)) != nil
        }
    }

    static func record(_ event: NSEvent) -> Self? {
        let flags = event.modifierFlags
        let key = UInt32(event.keyCode)
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        guard let name = keyName(for: event), !name.isEmpty else { return nil }
        return Self(keyCode: key, modifiers: modifiers, keyName: name)
    }

    private static func keyName(for event: NSEvent) -> String? {
        switch Int(event.keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return, kVK_ANSI_KeypadEnter: return "Return"
        case kVK_Tab: return "Tab"
        case kVK_Delete: return "Delete"
        case kVK_ForwardDelete: return "Forward Delete"
        case kVK_Escape: return "Escape"
        case kVK_LeftArrow: return "Left Arrow"
        case kVK_RightArrow: return "Right Arrow"
        case kVK_UpArrow: return "Up Arrow"
        case kVK_DownArrow: return "Down Arrow"
        default: break
        }

        if let key = event.specialKey {
            let number = Int(key.rawValue) - Int(NSEvent.SpecialKey.f1.rawValue) + 1
            if (1...35).contains(number) { return "F\(number)" }
            switch key {
            case .home: return "Home"
            case .end: return "End"
            case .pageUp: return "Page Up"
            case .pageDown: return "Page Down"
            default: return nil
            }
        }

        return event.characters(byApplyingModifiers: [])?.uppercased()
    }
}

@MainActor
@Observable
final class ShortcutSettings {
    private static let preferenceKey = "activationShortcut"

    private let defaults: UserDefaults
    private let register: @MainActor (ActivationShortcut) -> OSStatus

    private(set) var shortcut: ActivationShortcut
    private(set) var isActive = false
    private(set) var isRecording = false
    private(set) var error: String?

    init(defaults: UserDefaults = .standard, register: @escaping @MainActor (ActivationShortcut) -> OSStatus) {
        self.defaults = defaults
        self.register = register
        shortcut = defaults.data(forKey: Self.preferenceKey)
            .flatMap { try? JSONDecoder().decode(ActivationShortcut.self, from: $0) } ?? .initial
    }

    @discardableResult
    func activateSavedShortcut() -> Bool {
        apply(shortcut)
        return isActive
    }

    func startRecording() {
        isRecording = true
        error = nil
    }

    func cancelRecording() {
        isRecording = false
    }

    func record(_ event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape, event.modifierFlags.isDisjoint(with: [.control, .option, .shift, .command]) {
            cancelRecording()
            return
        }
        guard let candidate = ActivationShortcut.record(event) else {
            error = "Choose a different key."
            return
        }
        apply(candidate)
    }

    func apply(_ candidate: ActivationShortcut) {
        guard candidate.modifiers & UInt32(controlKey | optionKey | cmdKey) != 0 else {
            error = "Include Command, Option, or Control."
            return
        }
        guard !candidate.isReserved else {
            error = "\(candidate.title) is reserved for a SpotLite command."
            return
        }
        cancelRecording()
        guard register(candidate) == noErr else {
            let guidance = isActive ? "Your current shortcut is still active." : "Choose another shortcut or free this one up."
            error = "\(candidate.title) is unavailable. \(guidance)"
            return
        }
        shortcut = candidate
        isActive = true
        error = nil
        if let encoded = try? JSONEncoder().encode(candidate) {
            defaults.set(encoded, forKey: Self.preferenceKey)
        }
    }
}
