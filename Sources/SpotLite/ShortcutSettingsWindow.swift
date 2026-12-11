import AppKit
import SwiftUI

final class ShortcutSettingsWindow: NSPanel {
    fileprivate static let contentWidth: CGFloat = 430
    private let settings: ShortcutSettings

    init(settings: ShortcutSettings, recentApps: RecentApps) {
        self.settings = settings
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 120),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "SpotLite Settings"
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        contentView = NSHostingView(rootView: ShortcutSettingsView(
            settings: settings,
            recentApps: recentApps,
            resize: { [weak self] height in self?.fitContent(height: height) }
        ))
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
        let contentRect = NSRect(x: 0, y: 0, width: Self.contentWidth, height: ceil(height))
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

private struct ShortcutSettingsView: View {
    let settings: ShortcutSettings
    let recentApps: RecentApps
    let resize: (CGFloat) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Activation shortcut") {
                HStack(spacing: 10) {
                    Text(settings.shortcut.title)
                        .font(.system(.callout, design: .monospaced, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    Button(settings.isRecording ? "Cancel" : "Change…") {
                        if settings.isRecording {
                            settings.cancelRecording()
                        } else {
                            settings.startRecording()
                        }
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel(settings.isRecording ? "Cancel recording" : "Change activation shortcut")
                }
            }

            if settings.error != nil || settings.isRecording || !settings.isActive {
                VStack(alignment: .leading, spacing: 5) {
                    if let error = settings.error {
                        Text(error).foregroundStyle(.red)
                    } else if settings.isRecording {
                        Text("Press your shortcut. Press Escape to cancel.")
                            .foregroundStyle(.secondary)
                    }
                    if !settings.isActive, !settings.isRecording {
                        Button("Retry Saved Shortcut") { settings.activateSavedShortcut() }
                    }
                }
                .font(.callout)
            }

            Button("Clear Recent Apps", action: recentApps.clear)
                .buttonStyle(.glass)
                .disabled(recentApps.paths.isEmpty)

            Divider()
            VStack(alignment: .leading, spacing: 3) {
                Text("Using ⌘Space")
                    .font(.callout.weight(.semibold))
                Text("If Spotlight uses ⌘Space, go to System Settings → Keyboard → Keyboard Shortcuts → Spotlight and turn off Show Spotlight search.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: ShortcutSettingsWindow.contentWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            resize(height)
        }
    }
}
