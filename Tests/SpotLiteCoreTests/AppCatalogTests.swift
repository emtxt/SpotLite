import Foundation
@testable import SpotLiteCore
import Testing

struct AppCatalogTests {
    @Test func discoversNestedAppsWithoutIndexingTheirHelpersOrTheLauncher() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appending(path: UUID().uuidString)
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: root) }

        let utilities = root.appending(path: "Utilities")
        let editor = utilities.appending(path: "Editor.app")
        try createApp(at: editor, bundleID: "test.editor", displayName: "Text Editor")
        try createApp(at: editor.appending(path: "Contents/Helpers/Updater.app"), bundleID: "test.updater")
        try createApp(at: root.appending(path: "SpotLite.app"), bundleID: "test.launcher")
        try manager.createDirectory(at: root.appending(path: "Empty.app"), withIntermediateDirectories: false)

        let apps = AppCatalog.applications(in: [root, utilities, editor], excluding: "test.launcher")
        let app = try #require(apps.first)
        #expect(apps.count == 1)
        #expect(app.category == .applications)
        #expect(app.name == "Text Editor")
        #expect(app.url.path == editor.resolvingSymlinksInPath().path)
        #expect(FuzzySearch.matches(for: "editor", among: apps) == [app])
    }

    @Test func backgroundOnlyAppsRemainSearchable() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try createApp(at: root.appending(path: "Helper.app"), bundleID: "test.helper", backgroundOnly: true)
        let apps = AppCatalog.applications(in: [root])
        let helper = try #require(apps.first)
        #expect(helper.category == nil)
        #expect(FuzzySearch.matches(for: "helper", among: apps) == [helper])
    }

    private func createApp(at url: URL, bundleID: String, displayName: String? = nil, backgroundOnly: Bool = false) throws {
        let contents = url.appending(path: "Contents")
        let executables = contents.appending(path: "MacOS")
        try FileManager.default.createDirectory(at: executables, withIntermediateDirectories: true)
        var metadata: [String: Any] = [
            "LSBackgroundOnly": backgroundOnly,
            "CFBundleIdentifier": bundleID,
            "CFBundleExecutable": "Fixture",
            "CFBundlePackageType": "APPL"
        ]
        metadata["CFBundleDisplayName"] = displayName
        let plist = try PropertyListSerialization.data(fromPropertyList: metadata, format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))
        let executable = executables.appending(path: "Fixture")
        try Data().write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    }
}
