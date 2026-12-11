import Carbon
import Foundation
@testable import SpotLite
import Testing

@MainActor
struct ShortcutSettingsTests {
    private let existing = ActivationShortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey), keyName: "Space")
    private let alternative = ActivationShortcut(
        keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey), keyName: "Space"
    )

    @Test func newPreferencesDoNotRegisterUntilTheUserChoosesAShortcut() {
        withDefaults { defaults in
            var registrations: [ActivationShortcut] = []
            let settings = ShortcutSettings(defaults: defaults) { candidate in
                registrations.append(candidate)
                return noErr
            }
            #expect(settings.shortcut == nil)
            #expect(!settings.activateSavedShortcut())
            #expect(!settings.isActive)
            #expect(settings.error == nil)
            #expect(registrations.isEmpty)
            #expect(defaults.data(forKey: "activationShortcut") == nil)

            settings.apply(existing)
            #expect(settings.isActive)
            #expect(registrations == [existing])
            let reopened = ShortcutSettings(defaults: defaults) { candidate in
                #expect(candidate == existing)
                return noErr
            }
            #expect(reopened.activateSavedShortcut())
            #expect(reopened.shortcut == existing)
        }
    }

    @Test func unavailableReplacementKeepsTheActiveAndSavedShortcut() {
        withDefaults { defaults in
            let settings = ShortcutSettings(defaults: defaults) { shortcut in
                shortcut == existing ? noErr : OSStatus(eventHotKeyExistsErr)
            }
            settings.apply(existing)
            #expect(settings.isActive)
            settings.startRecording()
            settings.apply(alternative)

            #expect(settings.shortcut == existing)
            #expect(settings.isActive)
            #expect(!settings.isRecording)
            #expect(settings.error?.contains("still active") == true)
            let reopened = ShortcutSettings(defaults: defaults, register: { _ in noErr })
            #expect(reopened.shortcut == existing)
        }
    }

    @Test func blockedSavedShortcutCanBeRecoveredWithAReplacement() {
        withDefaults { defaults in
            let original = ShortcutSettings(defaults: defaults, register: { _ in noErr })
            original.apply(alternative)
            let reopened = ShortcutSettings(defaults: defaults) { shortcut in
                shortcut == alternative ? OSStatus(eventHotKeyExistsErr) : noErr
            }
            #expect(reopened.shortcut == alternative)
            #expect(!reopened.activateSavedShortcut())
            #expect(reopened.error?.contains(alternative.title) == true)
            #expect(reopened.shortcut == alternative)

            reopened.apply(existing)
            #expect(reopened.isActive)
            #expect(reopened.error == nil)
            let recovered = ShortcutSettings(defaults: defaults, register: { _ in noErr })
            #expect(recovered.shortcut == existing)
        }
    }

    @Test func blockedShortcutCanBeRetriedAfterItIsFreed() {
        withDefaults { defaults in
            ShortcutSettings(defaults: defaults, register: { _ in noErr }).apply(existing)
            var responses = [OSStatus(eventHotKeyExistsErr), noErr]
            let settings = ShortcutSettings(defaults: defaults) { _ in
                responses.removeFirst()
            }
            #expect(!settings.activateSavedShortcut())
            #expect(settings.activateSavedShortcut())
            #expect(settings.error == nil)
        }
    }

    @Test(arguments: [
        (kVK_ANSI_Comma, ","),
        (kVK_ANSI_Q, "Q"),
        (kVK_Return, "Return"),
        (kVK_ANSI_KeypadEnter, "Return"),
        (kVK_ANSI_1, "1"),
        (kVK_ANSI_Keypad5, "5")
    ])
    func reservedCommandsCannotReplaceTheLauncherShortcut(keyCode: Int, keyName: String) {
        withDefaults { defaults in
            let settings = ShortcutSettings(defaults: defaults) { _ in
                Issue.record("A reserved command should never be registered")
                return noErr
            }
            settings.startRecording()
            settings.apply(ActivationShortcut(keyCode: UInt32(keyCode), modifiers: UInt32(cmdKey), keyName: keyName))
            #expect(settings.isRecording)
            #expect(settings.shortcut == nil)
            #expect(settings.error?.contains("reserved") == true)
        }
    }

    @Test(arguments: [(kVK_Return, "Return"), (kVK_ANSI_1, "1")])
    func previouslySavedReservedCommandRequiresChoosingAnotherShortcut(keyCode: Int, keyName: String) {
        withDefaults { defaults in
            let shortcut = ActivationShortcut(keyCode: UInt32(keyCode), modifiers: UInt32(cmdKey), keyName: keyName)
            defaults.set(try? JSONEncoder().encode(shortcut), forKey: "activationShortcut")
            let settings = ShortcutSettings(defaults: defaults) { candidate in
                #expect(candidate == alternative)
                return noErr
            }

            #expect(settings.shortcut == shortcut)
            #expect(!settings.activateSavedShortcut())
            #expect(settings.error?.contains("reserved") == true)

            settings.apply(alternative)
            #expect(settings.isActive)
            #expect(settings.shortcut == alternative)
        }
    }

    private func withDefaults(_ test: (UserDefaults) -> Void) {
        let suite = "SpotLiteTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            Issue.record("Could not create isolated shortcut preferences")
            return
        }
        defer { defaults.removePersistentDomain(forName: suite) }
        test(defaults)
    }
}
