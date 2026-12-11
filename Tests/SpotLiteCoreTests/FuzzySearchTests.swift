import Foundation
import SpotLiteCore
import Testing

struct FuzzySearchTests {
    @Test(arguments: [
        ("saf", "Safari"),
        ("Term", "Terminal"),
        ("vsc", "Visual Studio Code"),
        ("vstudio", "Visual Studio Code"),
        ("studio code", "Visual Studio Code"),
        ("SＡＦÁＲＩ", "Safari"),
        ("  system-settings  ", "System Settings"),
        ("safrai", "Safari"),
        ("saffari", "Safari"),
        ("safri", "Safari"),
        ("safaru", "Safari"),
        ("termnial", "Terminal")
    ])
    func matchesPartialNamesAbbreviationsAndTypos(query: String, expected: String) {
        let apps = ["Safari", "Terminal", "Visual Studio Code", "System Settings"].map { app($0) }
        #expect(FuzzySearch.matches(for: query, among: apps).first?.name == expected)
    }

    @Test(arguments: ["", "  ", "---", "zzzzzz", "xar", "safxxxxxxxx"])
    func rejectsEmptyOrUnrelatedQueries(query: String) {
        #expect(FuzzySearch.matches(for: query, among: [app("Safari")]).isEmpty)
    }

    @Test func prefersExactMatchesThenPrefixesThenInteriorMatches() {
        let exact = app("Notes")
        let prefix = app("Notes Plus")
        let substring = app("Quick Notes")
        let subsequence = app("Nostalgic Editors")

        #expect(FuzzySearch.matches(for: "notes", among: [subsequence, substring, prefix, exact])
                == [exact, prefix, substring, subsequence])
    }

    @Test func returnsAllRankedPartialMatches() {
        let terminal = app("Terminal")
        let toolbox = app("Terminal Toolbox", alternateName: "Terminal Tools")
        let remote = app("Remote Terminal")
        let apps = [remote, app("Safari"), toolbox, terminal]
        #expect(FuzzySearch.matches(for: "term", among: apps) == [terminal, toolbox, remote])
    }

    @Test func prefersInitialsToScatteredLetters() {
        let initials = app("Visual Studio Code")
        let scattered = app("Visuals Cache")
        #expect(FuzzySearch.matches(for: "vsc", among: [scattered, initials]) == [initials, scattered])
    }

    @Test func matchesAnAlternateBundleName() {
        let calculator = app("Calculatrice", alternateName: "Calculator")
        #expect(FuzzySearch.matches(for: "calculator", among: [calculator]) == [calculator])
    }

    @Test func breaksTiesByNameAndThenPath() {
        let first = app("Photo A", directory: "/Applications")
        let duplicate = app("Photo A", directory: "/Users/example/Applications")
        let last = app("Photo Z")
        #expect(FuzzySearch.matches(for: "photo", among: [last, duplicate, first]) == [first, duplicate, last])
        #expect(FuzzySearch.matches(for: "photo", among: [first, duplicate, last]) == [first, duplicate, last])
    }

    private func app(
        _ name: String, directory: String = "/Applications", alternateName: String? = nil
    ) -> LaunchableApp {
        let url = URL(filePath: directory, directoryHint: .isDirectory).appending(path: "\(name).app")
        return LaunchableApp(name: name, url: url, alternateName: alternateName)
    }
}
