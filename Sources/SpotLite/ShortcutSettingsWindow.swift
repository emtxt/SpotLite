import AppKit
import ServiceManagement
import SwiftUI

class ShortcutRecordingPanel: NSPanel {
    private let contentWidth: CGFloat
    private let settings: ShortcutSettings

    init(title: String, contentWidth: CGFloat, settings: ShortcutSettings) {
        self.contentWidth = contentWidth
        self.settings = settings
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: contentWidth, height: 120),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        self.title = title
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    }

    func host<Content: View>(_ content: Content) {
        contentView = NSHostingView(rootView: content
            .frame(width: contentWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [weak self] height in
                self?.fitContent(height: height)
            })
    }

    func present() {
        if let contentView {
            fitContent(height: contentView.fittingSize.height)
        }

        let pointer = NSEvent.mouseLocation
        if let display = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main,
           !isVisible || screen != display {
            let visible = display.visibleFrame
            setFrameOrigin(NSPoint(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2))
        }

        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }

    private func fitContent(height: CGFloat) {
        guard height > 0 else { return }
        let contentRect = NSRect(x: 0, y: 0, width: contentWidth, height: ceil(height))
        let fittedHeight = frameRect(forContentRect: contentRect).height
        var newFrame = frame
        guard newFrame.height != fittedHeight else { return }
        newFrame.origin.y = newFrame.maxY - fittedHeight
        newFrame.size.height = fittedHeight
        setFrame(newFrame, display: isVisible)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if capture(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if !capture(event) { super.sendEvent(event) }
    }

    override func resignKey() {
        settings.cancelRecording()
        super.resignKey()
    }

    private func capture(_ event: NSEvent) -> Bool {
        guard settings.isRecording, event.type == .keyDown else { return false }
        if !event.isARepeat { settings.record(event) }
        return true
    }
}

final class ShortcutSettingsWindow: ShortcutRecordingPanel {
    init(settings: ShortcutSettings, recentApps: RecentApps) {
        super.init(title: "SpotLite Settings", contentWidth: 430, settings: settings)
        host(ShortcutSettingsView(settings: settings, recentApps: recentApps)
            .padding(.horizontal, 18)
            .padding(.vertical, 14))
    }
}

private struct ShortcutSettingsView: View {
    let settings: ShortcutSettings
    let recentApps: RecentApps

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ActivationShortcutView(settings: settings)
            LoginItemView()

            Button("Clear Recent Apps", action: recentApps.clear)
                .buttonStyle(.glass)
                .disabled(recentApps.paths.isEmpty)

            Divider()
            SpotlightShortcutNote()
        }
    }
}

struct LoginItemView: View {
    @State private var status = SMAppService.mainApp.status
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if status == .requiresApproval {
                Button("Allow Open at Login in System Settings…") {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else {
                Toggle("Open at Login", isOn: Binding(
                    get: { status == .enabled },
                    set: setEnabled
                ))
            }
            if let errorMessage {
                Text(errorMessage).font(.callout).foregroundStyle(.red)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }

    private func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }
}

struct ActivationShortcutView: View {
    let settings: ShortcutSettings

    var body: some View {
        let canRetryShortcut = settings.shortcut != nil && !settings.isActive && !settings.isRecording
        let changeLabel = settings.shortcut == nil ? "Set Shortcut…" : "Change…"

        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Activation shortcut") {
                HStack(spacing: 10) {
                    Text(settings.shortcut?.title ?? "Not set")
                        .font(.system(.callout, design: .monospaced, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    Button(settings.isRecording ? "Cancel" : changeLabel) {
                        if settings.isRecording {
                            settings.cancelRecording()
                        } else {
                            settings.startRecording()
                        }
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel(settings.isRecording ? "Cancel recording" :
                        (settings.shortcut == nil ? "Set activation shortcut" : "Change activation shortcut"))
                }
            }

            if settings.error != nil || settings.isRecording || canRetryShortcut {
                VStack(alignment: .leading, spacing: 5) {
                    if let error = settings.error {
                        Text(error).foregroundStyle(.red)
                    } else if settings.isRecording {
                        Text("Press your shortcut. Press Escape to cancel.")
                            .foregroundStyle(.secondary)
                    }
                    if canRetryShortcut {
                        Button("Retry Saved Shortcut") { settings.activateSavedShortcut() }
                    }
                }
                .font(.callout)
            }
        }
    }
}

struct SpotlightShortcutNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Using ⌘Space")
                .font(.callout.weight(.semibold))
            Text("If Spotlight uses ⌘Space, go to System Settings → Keyboard → Keyboard Shortcuts → Spotlight and turn off Show Spotlight search.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
