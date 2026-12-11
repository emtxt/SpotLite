import AppKit
import Carbon
import SpotLiteCore
import SwiftUI

@MainActor
final class LauncherController: NSObject, NSWindowDelegate {
    private let panel = LauncherPanel()
    private let currencyRates = CurrencyRates()
    private var session: LauncherSession?
    private var catalogTask: Task<Void, Never>?

    init(openSettings: @escaping () -> Void) {
        super.init()
        panel.delegate = self
        panel.moveSelection = { [weak self] direction in self?.session?.moveSelection(direction) ?? false }
        panel.submit = { [weak self] in self?.submit() }
        panel.copyAllDictionaryEntries = { [weak self] in self?.copyAllDictionaryEntries() ?? false }
        panel.openDictionaryEntry = { [weak self] in self?.openDictionaryEntry() ?? false }
        panel.openSettings = openSettings
    }

    func toggle() {
        if panel.isVisible || catalogTask != nil {
            dismiss()
        } else {
            show()
        }
    }

    func show() {
        guard !panel.isVisible, catalogTask == nil else { return }
        let ownBundleID = Bundle.main.bundleIdentifier
        catalogTask = Task { [weak self] in
            let apps = await AppCatalog.installedApplications(excluding: ownBundleID)
            guard !Task.isCancelled, let self else { return }
            catalogTask = nil
            present(apps: apps)
        }
    }

    private func present(apps: [LaunchableApp]) {
        // Give SwiftUI the catalog before measuring or showing the panel's first frame.
        let session = LauncherSession(apps: apps, currencyRates: currencyRates)
        self.session = session
        let host = NSHostingView(rootView: LauncherView(
            session: session,
            submit: { [weak self] in self?.submit() },
            dismiss: { [weak self] in self?.dismiss() },
            resize: { [weak self, weak session] height in
                guard let self, let session, self.session === session else { return }
                resize(to: height)
            }
        ))
        panel.contentView = host

        let pointer = NSEvent.mouseLocation
        let size = NSSize(width: LauncherLayout.width, height: ceil(host.fittingSize.height))
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
            let visible = screen.visibleFrame
            panel.setFrame(NSRect(
                x: visible.midX - size.width / 2,
                y: visible.maxY - visible.height * 0.26 - size.height,
                width: size.width,
                height: size.height
            ), display: false)
        } else {
            panel.setContentSize(size)
        }
        host.layoutSubtreeIfNeeded()
        panel.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        if panel.isVisible { dismiss() }
    }

    func dismiss() {
        guard session != nil || catalogTask != nil else { return }
        catalogTask?.cancel()
        catalogTask = nil
        session = nil
        panel.orderOut(nil)
        panel.contentView = nil
    }

    private func resize(to contentHeight: CGFloat) {
        let height = ceil(contentHeight)
        var frame = panel.frame
        guard panel.isVisible, height > 0, frame.height != height else { return }
        let originY = frame.maxY - height
        frame.origin.y = max(originY, panel.screen?.visibleFrame.minY ?? originY)
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    private func submit() {
        guard let session else { return }
        if let text = session.copyableText {
            copyAndDismiss(text)
            return
        }

        guard let app = session.beginLaunch() else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false

        Task { [weak self] in
            do {
                _ = try await NSWorkspace.shared.openApplication(at: app.url, configuration: configuration)
                if self?.session === session { self?.dismiss() }
            } catch {
                session.failLaunch(app)
            }
        }
    }

    private func copyAllDictionaryEntries() -> Bool {
        guard let session, case .dictionary = session.mode else { return false }
        if let text = session.allDictionaryText { copyAndDismiss(text) }
        return true
    }

    private func openDictionaryEntry() -> Bool {
        guard let session, case .dictionary = session.mode else { return false }
        let workspace = NSWorkspace.shared
        guard let entryURL = session.selectedDictionaryEntry?.openURL,
              let applicationURL = workspace.urlForApplication(withBundleIdentifier: "com.apple.Dictionary") else {
            return true
        }

        Task { [weak self] in
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            if (try? await workspace.open([entryURL], withApplicationAt: applicationURL, configuration: configuration)) != nil,
               self?.session === session {
                self?.dismiss()
            }
        }
        return true
    }

    private func copyAndDismiss(_ text: String) {
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        if clipboard.setString(text, forType: .string) { dismiss() }
    }
}

private final class LauncherPanel: NSPanel {
    var moveSelection: ((LauncherDirection) -> Bool)?
    var submit: (() -> Void)?
    var copyAllDictionaryEntries: (() -> Bool)?
    var openDictionaryEntry: (() -> Bool)?
    var openSettings: (() -> Void)?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: LauncherLayout.width, height: LauncherLayout.searchHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isOpaque = false
        backgroundColor = .clear
        // Keep the window shadow from adding a second outline around the glass.
        hasShadow = false
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .none
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isExcludedFromWindowsMenu = true
        title = "SpotLite"
    }

    override var canBecomeKey: Bool { true }

    private var isComposingText: Bool {
        (firstResponder as? NSTextInputClient)?.hasMarkedText() == true
    }

    private func isReturn(_ event: NSEvent) -> Bool {
        Int(event.keyCode) == kVK_Return || Int(event.keyCode) == kVK_ANSI_KeypadEnter
    }

    override func sendEvent(_ event: NSEvent) {
        // Let the input method finish composing text before handling result shortcuts.
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        if event.type == .keyDown, !isComposingText {
            if isReturn(event) {
                if modifiers == .shift, copyAllDictionaryEntries?() == true { return }
                if modifiers.isEmpty {
                    submit?()
                    return
                }
            }
            if modifiers.isEmpty, let direction = LauncherDirection(event.specialKey),
               moveSelection?(direction) == true { return }
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        if modifiers == .command, isReturn(event), !isComposingText, openDictionaryEntry?() == true {
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers == "," {
            openSettings?()
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers == "q" {
            NSApp.terminate(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
