import Darwin
import Foundation

public enum AppCatalog {
    // Foundation resolves the current user's home to the container when sandboxed.
    private static let userApplicationsDirectory: URL? = {
        guard let account = getpwuid(getuid()), let home = account.pointee.pw_dir else { return nil }
        return URL(filePath: String(cString: home), directoryHint: .isDirectory)
            .appending(path: "Applications", directoryHint: .isDirectory)
    }()

    @concurrent
    public static func installedApplications(excluding bundleID: String?) async -> [LaunchableApp] {
        let manager = FileManager.default
        let userDirectories = userApplicationsDirectory.map { [$0] }
            ?? manager.urls(for: .applicationDirectory, in: .userDomainMask)
        let directories = userDirectories + manager.urls(for: .applicationDirectory, in: [.localDomainMask, .systemDomainMask])
            + [URL(filePath: "/System/Library/CoreServices/Applications", directoryHint: .isDirectory)]
        let finder = URL(filePath: "/System/Library/CoreServices/Finder.app", directoryHint: .isDirectory)
        return applications(in: directories + [finder], excluding: bundleID)
    }

    static func applications(in locations: [URL], excluding bundleID: String? = nil) -> [LaunchableApp] {
        let manager = FileManager.default
        var seen = Set<URL>()
        var apps: [LaunchableApp] = []

        func addApplication(at url: URL) {
            let canonicalURL = url.resolvingSymlinksInPath().standardizedFileURL
            guard !seen.contains(canonicalURL),
                  let bundle = Bundle(url: canonicalURL),
                  bundle.executableURL != nil else { return }
            if let bundleID, bundle.bundleIdentifier == bundleID { return }

            seen.insert(canonicalURL)
            let fileName = canonicalURL.deletingPathExtension().lastPathComponent
            let displayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            let localizedName = try? canonicalURL.resourceValues(forKeys: [.localizedNameKey]).localizedName
            let name = [displayName, localizedName, fileName].compactMap { $0 }.first { !$0.isEmpty } ?? fileName
            let label = name.lowercased().hasSuffix(".app") ? String(name.dropLast(4)) : name
            let backgroundOnly = bundle.object(forInfoDictionaryKey: "LSBackgroundOnly") as? Bool == true
            apps.append(LaunchableApp(name: label, url: canonicalURL, alternateName: fileName, backgroundOnly: backgroundOnly))
        }

        for location in locations {
            if Task.isCancelled { break }
            if location.pathExtension.lowercased() == "app" {
                addApplication(at: location)
                continue
            }

            guard let entries = manager.enumerator(
                at: location,
                includingPropertiesForKeys: [.isPackageKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in entries where url.pathExtension.lowercased() == "app" {
                if Task.isCancelled { break }
                entries.skipDescendants()
                addApplication(at: url)
            }
        }

        return apps
    }
}
