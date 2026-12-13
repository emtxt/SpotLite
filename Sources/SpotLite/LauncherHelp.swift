import AppKit
import SwiftUI

struct LauncherHelp: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                command("Name", title: "Open apps", detail: "Type an app name, then press Return. With nothing entered or selected, Return switches between Recents and All Apps.")
                command("=", title: "Calculate", detail: "Try =2^8 or =sqrt(81).")
                command("~", title: "Convert units and currencies", detail: "Try ~5 km to mi or ~100 usd to eur.")
                command(">", title: "Look up words", detail: "Try >serendipity for definitions and translations.")
            }

            Divider()

            Text("Use Return to copy a calculation, conversion, or Dictionary result. Press ⌘, for Settings or Escape to dismiss the launcher.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func command(_ prefix: String, title: String, detail: String) -> some View {
        GridRow(alignment: .top) {
            Text(prefix)
                .font(.system(.callout, design: .monospaced, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

final class WelcomeWindow: ShortcutRecordingPanel, NSWindowDelegate {
    private let finish: () -> Void

    init(settings: ShortcutSettings, finish: @escaping () -> Void) {
        self.finish = finish
        super.init(title: "Welcome to SpotLite", contentWidth: 490, settings: settings)
        delegate = self

        host(
            VStack(alignment: .leading, spacing: 16) {
                ActivationShortcutView(settings: settings)
                LoginItemView()
                SpotlightShortcutNote()

                Divider()
                LauncherHelp()

                HStack {
                    Text("Type ? in SpotLite to see this guide again.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Open Launcher") { [weak self] in
                        self?.close()
                    }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .onExitCommand { [weak self] in self?.close() }
        )
    }

    func windowWillClose(_ notification: Notification) {
        let finish = finish
        // Let this panel close before handing focus to the next window.
        Task { finish() }
    }
}
