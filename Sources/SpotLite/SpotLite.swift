import AppKit

@main
enum SpotLite {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let shortcut = GlobalShortcut()
    private let recentApps = RecentApps()
    private lazy var settings = ShortcutSettings(register: shortcut.bind)
    private lazy var settingsWindow = ShortcutSettingsWindow(settings: settings, recentApps: recentApps)
    private lazy var launcher = LauncherController(recentApps: recentApps) { [weak self] in self?.showSettings() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        shortcut.action = { [weak self] in
            guard let self else { return }
            if settings.isRecording {
                settings.cancelRecording()
            } else {
                launcher.toggle()
            }
        }
        if settings.activateSavedShortcut() {
            launcher.show()
        } else {
            showSettings()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if settings.isActive {
            launcher.show()
        } else {
            showSettings()
        }
        return false
    }

    private func showSettings() {
        launcher.dismiss()
        settingsWindow.present()
    }

    func applicationWillTerminate(_ notification: Notification) {
        shortcut.unregister()
    }
}
