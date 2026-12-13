import AppKit

@main
enum SpotLite {
    @MainActor
    static func main() {
        if CommandLine.arguments.dropFirst().contains("--reset-settings") {
            // Reset from inside the app so UserDefaults uses the active sandbox container.
            if let domain = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: domain)
            }
            return
        }

        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let welcomeShownKey = "hasShownWelcome"
    private let shortcut = GlobalShortcut()
    private let recentApps = RecentApps()
    private lazy var settings = ShortcutSettings(register: shortcut.bind)
    private lazy var settingsWindow = ShortcutSettingsWindow(settings: settings, recentApps: recentApps)
    private lazy var launcher = LauncherController(recentApps: recentApps) { [weak self] in
        self?.showSettings()
    }
    private var welcomeWindow: WelcomeWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        shortcut.action = { [weak self] in
            guard let self else { return }
            if settings.isRecording {
                settings.cancelRecording()
            } else if let welcomeWindow {
                welcomeWindow.present()
            } else {
                launcher.toggle()
            }
        }
        settings.activateSavedShortcut()
        let event = NSAppleEventManager.shared().currentAppleEvent
        let launchedAtLogin = event?.eventID == kAEOpenApplication &&
            event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: Self.welcomeShownKey) {
            if !launchedAtLogin || !settings.isActive {
                presentStartupWindow()
            }
        } else {
            let welcome = WelcomeWindow(settings: settings) { [weak self] in
                guard let self else { return }
                welcomeWindow = nil
                launcher.show()
            }
            welcomeWindow = welcome
            welcome.present()
            defaults.set(true, forKey: Self.welcomeShownKey)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        presentStartupWindow()
        return false
    }

    private func presentStartupWindow() {
        if let welcomeWindow {
            welcomeWindow.present()
        } else if settings.isActive {
            launcher.show()
        } else {
            showSettings()
        }
    }

    private func showSettings() {
        launcher.dismiss()
        settingsWindow.present()
    }

    func applicationWillTerminate(_ notification: Notification) {
        shortcut.unregister()
    }
}
