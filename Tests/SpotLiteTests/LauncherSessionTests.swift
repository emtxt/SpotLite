import Foundation
@testable import SpotLite
@testable import SpotLiteCore
import SwiftUI
import Testing

@MainActor
struct LauncherSessionTests {
    @Test func emptySearchShowsAllAppsAlphabeticallyWithoutSelectingOne() {
        let notes = app("Notes")
        let calculator = app("Calculator")
        let maps = app("Maps")
        let session = LauncherSession(apps: [notes, calculator, maps])

        #expect(session.topMatch == nil)
        #expect(Array(session.gridApps) == [calculator, maps, notes])
        #expect(session.beginLaunch() == nil)
        #expect(session.moveSelection(.down))
        #expect(session.beginLaunch() == calculator)
    }

    @Test func searchSeparatesTheTopMatchFromAllOtherRankedMatches() {
        let studio = app("Studio")
        let studioTools = app("Studio Tools")
        let visualStudio = app("Visual Studio")
        let session = LauncherSession(apps: [visualStudio, app("Safari"), studioTools, studio])
        session.query = "stud"

        #expect(session.topMatch == studio)
        #expect(Array(session.gridApps) == [studioTools, visualStudio])
        #expect(session.selectedApp == studio)
        #expect(session.moveSelection(.down))
        #expect(session.selectedApp == studioTools)
        #expect(session.moveSelection(.right))
        #expect(session.selectedApp == visualStudio)
        #expect(session.moveSelection(.up))
        #expect(session.selectedApp == studio)
        #expect(session.moveSelection(.down))
        #expect(session.beginLaunch() == studioTools)
    }

    @Test func gridArrowsFollowRowsAndColumns() {
        let columns = LauncherLayout.gridColumns
        let apps = (1...(columns + 2)).map { app("App \($0)") }
        let session = LauncherSession(apps: apps)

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
        let session = LauncherSession(apps: [safari, appleMusic])
        session.query = "safari"

        #expect(session.topMatch == safari)
        #expect(session.gridApps.isEmpty)
        #expect(!session.moveSelection(.left))
        #expect(session.selectedApp == safari)
        session.query = "  "
        #expect(session.topMatch == nil)
        #expect(Array(session.gridApps) == [appleMusic, safari])
        #expect(session.selectedApp == nil)
    }

    @Test func calculationTakesOverTheResultsAndCanReturnToAppSearch() {
        let calculator = app("Calculator")
        let session = LauncherSession(apps: [calculator])
        session.query = "calc"
        #expect(session.topMatch == calculator)

        session.query = "=sqrt(81)"
        #expect(session.mode == .calculator(.result("9")))
        #expect(session.copyableText == "9")
        #expect(session.topMatch == nil)
        #expect(session.gridApps.isEmpty)
        #expect(session.statusMessage == nil)
        #expect(session.beginLaunch() == nil)

        session.query = "calc"
        #expect(session.mode == .apps)
        #expect(session.copyableText == nil)
        #expect(session.beginLaunch() == calculator)
    }

    @Test func launcherFittingHeightFollowsResultsInsteadOfHostFrame() {
        let session = LauncherSession(apps: [app("Notes")])
        func fittingHeight(for session: LauncherSession, hostHeight: CGFloat) -> CGFloat {
            let host = NSHostingView(rootView: LauncherView(session: session, submit: {}, dismiss: {}, resize: { _ in }))
            host.frame = CGRect(x: 0, y: 0, width: LauncherLayout.width, height: hostHeight)
            return host.fittingSize.height
        }

        let emptySession = LauncherSession(apps: [])
        let statusHeight = fittingHeight(for: emptySession, hostHeight: 100)
        #expect(emptySession.statusMessage == "No applications found")
        #expect(statusHeight > 0)

        let gridHeight = fittingHeight(for: session, hostHeight: LauncherLayout.searchHeight)
        #expect(gridHeight == statusHeight - LauncherLayout.rowHeight + LauncherLayout.gridHeight(items: 1))
        #expect(gridHeight == fittingHeight(for: session, hostHeight: 500))

        session.query = "=1+2"
        let calculatorHeight = fittingHeight(for: session, hostHeight: gridHeight)
        #expect(calculatorHeight > statusHeight)
        #expect(calculatorHeight < gridHeight)

        session.query = "="
        #expect(session.mode == .calculator(.awaitingExpression))
        #expect(session.copyableText == nil)
        #expect(fittingHeight(for: session, hostHeight: calculatorHeight) > calculatorHeight)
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
        let session = LauncherSession(apps: [safari])
        session.query = "  > déjà vu  "

        #expect(session.mode == .dictionary("déjà vu"))
        #expect(session.gridApps.isEmpty)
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
        #expect(Array(session.gridApps) == [safari])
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
