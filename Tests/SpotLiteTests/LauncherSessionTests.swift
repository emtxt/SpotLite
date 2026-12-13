import Foundation
@testable import SpotLite
@testable import SpotLiteCore
import SwiftUI
import Testing

@MainActor
struct LauncherSessionTests {
    @Test func emptyHistoryShowsAllAppsAlphabeticallyAfterToggling() {
        let notes = app("Notes")
        let calculator = app("Calculator")
        let maps = app("Maps")
        let session = LauncherSession(apps: [notes, calculator, maps])

        #expect(session.matches.isEmpty)
        #expect(session.statusMessage == "No recent apps")
        #expect(session.browseReturnLabel == "Show All Apps")
        #expect(session.toggleAppList())
        #expect(session.matches == [calculator, maps, notes])
        #expect(session.browseReturnLabel == "Show Recent Apps")
        #expect(session.beginLaunch() == nil)
        #expect(session.moveSelection(.down))
        #expect(session.browseReturnLabel == "Open App")
        #expect(!session.toggleAppList())
        #expect(session.beginLaunch() == calculator)
    }

    @Test func appListToggleRestoresTheCurrentListAfterSearch() {
        let apps = (1...7).map { app("App \($0)") }
        let session = LauncherSession(
            apps: apps,
            recentAppPaths: [apps[6].url.path, app("Missing").url.path, apps[5].url.path, apps[6].url.path]
        )

        #expect(session.matches == [apps[6], apps[5]])
        #expect(session.selectedApp == nil)
        #expect(session.moveSelection(.down))
        #expect(session.selectedApp == apps[6])
        #expect(session.moveSelection(.right))
        #expect(session.moveSelection(.right))
        #expect(session.selectedApp == apps[5])
        #expect(session.browseReturnLabel == "Open App")
        #expect(!session.toggleAppList())
        #expect(session.beginLaunch() == apps[5])
        session.failLaunch(apps[5])
        session.query = "App"
        #expect(session.browseReturnLabel == nil)
        #expect(!session.toggleAppList())
        #expect(session.matches == apps)
        session.query = ""
        #expect(session.matches == [apps[6], apps[5]])
        #expect(session.selectedApp == nil)

        #expect(session.toggleAppList())
        #expect(session.matches == apps)
        session.query = "App 3"
        #expect(session.selectedApp == apps[2])
        session.query = ""
        #expect(session.matches == apps)
        #expect(session.moveSelection(.down))
        #expect(session.selectedApp == apps[0])
        #expect(!session.toggleAppList())

        session.query = "App"
        session.query = ""
        #expect(session.toggleAppList())
        #expect(session.matches == [apps[6], apps[5]])
        #expect(session.selectedApp == nil)
    }

    @Test func recentHistoryPersistsWithoutDuplicatesAndCanBeCleared() throws {
        let suite = "SpotLiteRecentAppsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = RecentApps(defaults: defaults)
        let apps = (1...(LauncherLayout.gridColumns + 2)).map { app("App \($0)") }
        for app in apps { history.record(app) }
        history.record(apps[apps.count - 2])
        history.record(LaunchableApp(name: "Helper", url: URL(filePath: "/Applications/Helper.app"), backgroundOnly: true))

        let expected = [apps[apps.count - 2], apps[apps.count - 1]]
            + Array(apps.dropLast(2).reversed().prefix(LauncherLayout.gridColumns - 2))
        #expect(RecentApps(defaults: defaults).paths == expected.map(\.url.path))

        history.clear()
        #expect(history.paths.isEmpty)
        #expect(RecentApps(defaults: defaults).paths.isEmpty)

        let next = try #require(apps.first)
        history.record(next)
        #expect(RecentApps(defaults: defaults).paths == [next.url.path])
    }

    @Test func numberedShortcutsSelectOnlyVisibleRecents() {
        let notes = app("Notes")
        let safari = app("Safari")
        let session = LauncherSession(apps: [notes, safari], recentAppPaths: [safari.url.path, notes.url.path])

        #expect(session.recentShortcutNumber(for: safari) == 1)
        #expect(session.recentShortcutNumber(for: notes) == 2)
        #expect(!session.selectRecentApp(number: 0))
        #expect(!session.selectRecentApp(number: 3))
        #expect(session.selectRecentApp(number: 2))
        #expect(session.selectedApp == notes)
        #expect(session.selectRecentApp(number: 1))
        #expect(session.beginLaunch() == safari)

        session.query = "notes"
        #expect(session.recentShortcutNumber(for: notes) == nil)
        #expect(!session.selectRecentApp(number: 1))
        #expect(session.selectedApp == notes)

        session.query = ""
        #expect(session.toggleAppList())
        #expect(session.recentShortcutNumber(for: notes) == nil)
        #expect(!session.selectRecentApp(number: 1))
        #expect(session.selectedApp == nil)
    }

    @Test func searchSelectsTheFirstMatchInTheRankedGrid() {
        let studio = app("Studio")
        let studioTools = app("Studio Tools")
        let visualStudio = app("Visual Studio")
        let session = LauncherSession(apps: [visualStudio, app("Safari"), studioTools, studio])
        session.query = "stud"

        #expect(session.matches == [studio, studioTools, visualStudio])
        #expect(session.selectedApp == studio)
        #expect(session.moveSelection(.down))
        #expect(session.selectedApp == studio)
        #expect(session.moveSelection(.right))
        #expect(session.selectedApp == studioTools)
        #expect(session.moveSelection(.right))
        #expect(session.selectedApp == visualStudio)
        #expect(session.moveSelection(.up))
        #expect(session.selectedApp == visualStudio)
        #expect(session.moveSelection(.left))
        #expect(session.beginLaunch() == studioTools)
    }

    @Test func firstMatchLaunchFailureAppearsBelowTheGrid() {
        let notes = app("Notes")
        let session = LauncherSession(apps: [notes])
        session.query = "notes"
        #expect(session.beginLaunch() == notes)
        session.failLaunch(notes)
        #expect(session.statusMessage == "Couldn’t open this app")
    }

    @Test func finderAndRegularAppsShareASectionWhileAuxiliaryAppsRequireSearch() {
        let finder = LaunchableApp(name: "Finder", url: URL(filePath: "/System/Library/CoreServices/Finder.app"))
        let clock = LaunchableApp(name: "Clock", url: URL(filePath: "/System/Applications/Clock.app"))
        let archive = LaunchableApp(name: "Archive Utility", url: URL(filePath: "/System/Library/CoreServices/Applications/Archive Utility.app"))
        let safari = app("Safari")
        let session = LauncherSession(apps: [archive, safari, finder, clock], recentAppPaths: [archive.url.path])
        #expect(session.matches.isEmpty)
        #expect(session.toggleAppList())
        #expect(session.gridSections.map(\.heading) == [nil])
        #expect(session.matches == [clock, finder, safari])
        session.query = "archive"
        #expect(session.beginLaunch() == archive)
    }

    @Test func allAppsGroupsByCategoryAndNavigatesPartialRows() {
        let editor = app("Editor")
        let writer = app("Writer")
        let terminal = LaunchableApp(name: "Terminal", url: URL(filePath: "/System/Applications/Utilities/Terminal.app"))
        let session = LauncherSession(apps: [writer, terminal, editor], recentAppPaths: [terminal.url.path])
        #expect(session.gridSections.first?.heading == nil)
        #expect(session.toggleAppList())
        #expect(session.gridSections.map(\.heading) == [nil, "Other"])
        #expect(session.matches == [editor, writer, terminal])
        session.select(writer)
        #expect(session.moveSelection(.right))
        #expect(session.selectedApp == writer)
        #expect(session.moveSelection(.down))
        #expect(session.selectedApp == terminal)
        #expect(session.moveSelection(.up))
        #expect(session.selectedApp == editor)
        session.query = "Terminal"
        #expect(session.gridSections.first?.heading == nil)
        #expect(session.matches == [terminal])
        session.query = ""
        #expect(session.gridSections.count == 2)
    }

    @Test func allAppsHeightCountsPartialRowsAndCapsTheViewportAtThreeRows() {
        let terminal = LaunchableApp(name: "Terminal", url: URL(filePath: "/System/Applications/Utilities/Terminal.app"))
        let small = LauncherSession(apps: [app("Notes"), terminal])
        #expect(small.toggleAppList())
        let row = LauncherLayout.gridCellHeight
        let gap = LauncherLayout.gridSpacing
        #expect(small.gridHeight == 2 * row + LauncherLayout.gridHeadingHeight + 2 * gap)

        let apps = (1...11).map { app("App \($0)") }
        let large = LauncherSession(apps: apps + [terminal])
        #expect(large.toggleAppList())
        #expect(large.gridSections.map(\.height) == [3 * row + 2 * gap, row])
        #expect(large.gridHeight == 3 * row + 2 * gap)
    }

    @Test func gridArrowsFollowRowsAndColumns() {
        let columns = LauncherLayout.gridColumns
        let apps = (1...(columns + 2)).map { app("App \($0)") }
        let session = LauncherSession(apps: apps)
        #expect(session.toggleAppList())

        #expect(session.moveSelection(.right))
        #expect(session.selectedApp == apps[0])
        #expect(session.moveSelection(.left))
        #expect(session.selectedApp == apps[0])

        session.select(apps[columns - 1])
        #expect(session.moveSelection(.right))
        #expect(session.selectedApp == apps[columns - 1])
        #expect(session.moveSelection(.down))
        #expect(session.selectedApp == apps.last)
        #expect(session.moveSelection(.up))
        #expect(session.selectedApp == apps[1])
        #expect(session.moveSelection(.left))
        #expect(session.selectedApp == apps[0])
    }

    @Test func clearingTheQueryRestoresTheGridAndClearsSelection() {
        let safari = app("Safari")
        let appleMusic = app("Apple Music")
        let session = LauncherSession(apps: [safari, appleMusic], recentAppPaths: [appleMusic.url.path])
        session.query = "safari"

        #expect(session.matches == [safari])
        #expect(session.moveSelection(.left))
        #expect(session.selectedApp == safari)
        session.query = "  "
        #expect(session.matches == [appleMusic])
        #expect(session.selectedApp == nil)
    }

    @Test func calculationTakesOverTheResultsAndCanReturnToAppSearch() {
        let calculator = app("Calculator")
        let session = LauncherSession(apps: [calculator])
        session.query = "calc"
        #expect(session.selectedApp == calculator)

        session.query = "=sqrt(81)"
        #expect(session.mode == .calculator(.result("9")))
        #expect(session.copyableText == "9")
        #expect(session.selectedApp == nil)
        #expect(session.matches.isEmpty)
        #expect(session.statusMessage == nil)
        #expect(session.beginLaunch() == nil)

        session.query = "calc"
        #expect(session.mode == .apps)
        #expect(session.copyableText == nil)
        #expect(session.beginLaunch() == calculator)
    }

    @Test func helpPrefixShowsTheGuideAndRestoresBrowsingWhenCleared() {
        let notes = app("Notes")
        let session = LauncherSession(apps: [notes])
        #expect(session.toggleAppList())
        session.query = "notes"
        #expect(session.selectedApp == notes)

        session.query = "?"
        #expect(session.mode == .help)
        #expect(session.matches.isEmpty)
        #expect(session.selectedApp == nil)
        #expect(session.copyableText == nil)
        #expect(!session.toggleAppList())

        session.query = "  ?guide"
        #expect(session.mode == .help)
        session.query = ""
        #expect(session.mode == .apps)
        #expect(session.matches == [notes])
        #expect(session.selectedApp == nil)
    }

    @Test func launcherFittingHeightFollowsResultsInsteadOfHostFrame() {
        let notes = app("Notes")
        let session = LauncherSession(apps: [notes], recentAppPaths: [notes.url.path])
        func fittingHeight(for session: LauncherSession, hostHeight: CGFloat) -> CGFloat {
            let host = NSHostingView(rootView: LauncherView(
                session: session, submit: {}, launchSelectedApp: {}, dismiss: {}, resize: { _ in }
            ))
            host.frame = CGRect(x: 0, y: 0, width: LauncherLayout.width, height: hostHeight)
            return host.fittingSize.height
        }

        let emptySession = LauncherSession(apps: [])
        let statusHeight = fittingHeight(for: emptySession, hostHeight: 100)
        #expect(emptySession.statusMessage == "No recent apps")
        #expect(statusHeight > 0)

        let gridHeight = fittingHeight(for: session, hostHeight: LauncherLayout.searchHeight)
        #expect(gridHeight == statusHeight - LauncherLayout.rowHeight + LauncherLayout.gridCellHeight)
        #expect(gridHeight == fittingHeight(for: session, hostHeight: 500))

        session.query = "notes"
        let searchHeight = fittingHeight(for: session, hostHeight: gridHeight)
        #expect(searchHeight < gridHeight)

        session.query = "=1+2"
        let calculatorHeight = fittingHeight(for: session, hostHeight: gridHeight)
        #expect(calculatorHeight < searchHeight)

        session.query = "="
        #expect(session.mode == .calculator(.awaitingExpression))
        #expect(session.copyableText == nil)
        #expect(fittingHeight(for: session, hostHeight: calculatorHeight) > calculatorHeight)

        session.query = "?"
        #expect(fittingHeight(for: session, hostHeight: gridHeight) > gridHeight)
    }

    @Test func conversionMakesTheNumberAndUnitCopyable() {
        let session = LauncherSession(apps: [app("Calculator")])
        session.query = "~2 kg to g"

        #expect(session.mode == .conversion(.result("2000 g")))
        #expect(session.copyableText == "2000 g")
        #expect(session.beginLaunch() == nil)

        session.query = "~2 kg to km"
        #expect(session.copyableText == nil)
        #expect(session.beginLaunch() == nil)

        session.query = "=1+2"
        #expect(session.mode == .calculator(.result("3")))
        #expect(session.copyableText == "3")
    }

    @Test func currencyResultCopiesOnlyTheConvertedAmount() async throws {
        let rates = CurrencyRates { request in
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            let data = Data("""
                {"date":"2026-07-17","base":"USD","quote":"EUR","rate":0.8739}
                """.utf8)
            return (data, response)
        }
        let session = LauncherSession(apps: [], currencyRates: rates)
        session.query = "~100 usd to eur"
        let request = try #require(session.mode.currencyRequest)
        #expect(session.copyableText == nil)

        await session.lookUpCurrency(request)
        #expect(session.copyableText == "EUR\u{00a0}87.39")
        #expect(try session.currencyRate?.get().date == "2026-07-17")

        session.query = "~200 usd to eur"
        #expect(session.copyableText == "EUR\u{00a0}174.78")
        session.query = "~200 eur to usd"
        #expect(session.copyableText == nil)
    }

    @Test func dictionaryModeShowsAnEntryAndRestoresAppSearchWhenCleared() async {
        let safari = app("Safari")
        let entry = DictionaryEntry(source: "English", text: "A feeling of having experienced something before.")
        let session = LauncherSession(apps: [safari], recentAppPaths: [safari.url.path])
        session.query = "  > déjà vu  "

        #expect(session.mode == .dictionary("déjà vu"))
        #expect(session.matches.isEmpty)
        #expect(session.beginLaunch() == nil)
        #expect(session.copyableText == nil)
        await session.lookUp("déjà vu") { term in
            #expect(term == "déjà vu")
            return [entry]
        }
        #expect(session.dictionaryResult == .entries([entry]))
        #expect(session.copyableText == entry.text)
        #expect(session.allDictionaryText == entry.text)

        session.query = ""
        #expect(session.mode == .apps)
        #expect(session.dictionaryResult == nil)
        #expect(session.selectedDictionaryIndex == nil)
        #expect(session.copyableText == nil)
        #expect(session.matches == [safari])
    }

    @Test func dictionaryArrowsSelectOneEntryToCopy() async {
        let session = LauncherSession(apps: [])
        let entries = [
            DictionaryEntry(
                source: "English", text: "A fruit.",
                styledText: DictionaryMarkup.parse("<d:entry><h1>Apple</h1><p>A fruit.</p></d:entry>")?.styledText,
                openURL: URL(string: "x-dictionary:r:apple:com.example.english")
            ),
            DictionaryEntry(
                source: "English–German", text: "Apfel",
                openURL: URL(string: "x-dictionary:r:apple:com.example.german")
            ),
            DictionaryEntry(source: "English–French", text: "Pomme")
        ]
        session.query = ">apple"
        await session.lookUp("apple") { _ in entries }

        #expect(session.dictionaryResult == .entries(entries))
        #expect(session.selectedDictionaryIndex == 0)
        #expect(session.moveSelection(.up))
        #expect(session.copyableText == "A fruit.")
        #expect(session.selectedDictionaryEntry?.openURL?.absoluteString == "x-dictionary:r:apple:com.example.english")
        #expect(session.moveSelection(.down))
        #expect(session.selectedDictionaryIndex == 1)
        #expect(session.copyableText == "Apfel")
        #expect(session.selectedDictionaryEntry?.openURL?.absoluteString == "x-dictionary:r:apple:com.example.german")
        #expect(session.allDictionaryText == "English\nA fruit.\n\nEnglish–German\nApfel\n\nEnglish–French\nPomme")
        #expect(session.moveSelection(.down))
        #expect(session.moveSelection(.down))
        #expect(session.copyableText == "Pomme")
        #expect(session.moveSelection(.up))
        #expect(session.copyableText == "Apfel")
        session.query = ">pear"
        #expect(session.selectedDictionaryIndex == nil)
        #expect(session.selectedDictionaryEntry == nil)
        #expect(session.copyableText == nil)
        #expect(session.allDictionaryText == nil)
    }

    @Test func lateDictionaryResultCannotReplaceANewerQuery() async {
        let session = LauncherSession(apps: [])
        session.query = ">cat"
        await session.lookUp("cat") { _ in
            await MainActor.run { session.query = "=1+2" }
            return [DictionaryEntry(source: "English", text: "An animal.")]
        }

        #expect(session.dictionaryResult == nil)
        #expect(session.mode == .calculator(.result("3")))
    }

    @Test func unsuccessfulDictionaryLookupKeepsDictionaryModeActive() async {
        let session = LauncherSession(apps: [])
        session.query = ">"
        #expect(session.mode == .dictionary(""))
        #expect(session.dictionaryResult == nil)

        session.query = ">unknown headword"
        await session.lookUp("unknown headword") { _ in [] }
        #expect(session.dictionaryResult == .noEntry)
        #expect(!session.moveSelection(.down))
        #expect(session.copyableText == nil)
        #expect(session.allDictionaryText == nil)
        #expect(session.statusMessage == nil)
    }

    private func app(_ name: String) -> LaunchableApp {
        LaunchableApp(name: name, url: URL(filePath: "/Applications/\(name).app"))
    }
}
