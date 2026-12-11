import AppKit
import SpotLiteCore
import SwiftUI

enum LauncherLayout {
    static let width: CGFloat = 560
    static let panelCornerRadius: CGFloat = 24
    static let searchHeight: CGFloat = 60
    static let searchResultsGap: CGFloat = 8
    static let rowHeight: CGFloat = 44
    static let copyableResultHeight: CGFloat = 58
    static let resultsInset: CGFloat = 8
    static let contentInset: CGFloat = 18
    static let selectionInset: CGFloat = 10
    static let gridCellHeight: CGFloat = 104
    static let gridSpacing: CGFloat = 6
    static let gridColumns = 5
    static let maxGridRows = 3
    static let dictionaryEntryHeight: CGFloat = 176
    static let dictionaryEntriesHeight: CGFloat = 300
    static let dictionaryFooterHeight: CGFloat = 36

    static func gridHeight(items: Int) -> CGFloat {
        let rows = min((items + gridColumns - 1) / gridColumns, maxGridRows)
        guard rows > 0 else { return 0 }
        return CGFloat(rows) * gridCellHeight + CGFloat(rows - 1) * gridSpacing
    }
}

enum LauncherDirection: Equatable {
    case left, right, up, down

    init?(_ key: NSEvent.SpecialKey?) {
        switch key {
        case .leftArrow: self = .left
        case .rightArrow: self = .right
        case .upArrow: self = .up
        case .downArrow: self = .down
        default: return nil
        }
    }
}

enum DictionaryResult: Equatable {
    case entries([DictionaryEntry])
    case noEntry
}

enum LauncherMode: Equatable {
    case apps
    case help
    case calculator(MathCalculation)
    case conversion(Conversion)
    case dictionary(String)

    var dictionaryTerm: String? {
        guard case let .dictionary(term) = self else { return nil }
        return term
    }

    var currencyRequest: CurrencyConversion? {
        guard case let .conversion(.currency(request)) = self else { return nil }
        return request
    }

    init(query: String) {
        if query.first(where: { !$0.isWhitespace }) == "?" {
            self = .help
        } else if let term = SystemDictionary.term(from: query) {
            self = .dictionary(term)
        } else if let calculation = MathCalculation.evaluate(query: query) {
            self = .calculator(calculation)
        } else if let conversion = Conversion.evaluate(query: query) {
            self = .conversion(conversion)
        } else {
            self = .apps
        }
    }
}

@MainActor
@Observable
final class LauncherSession {
    var query = "" {
        didSet {
            let nextMode = LauncherMode(query: query)
            if nextMode.dictionaryTerm != mode.dictionaryTerm {
                dictionaryResult = nil
                selectedDictionaryIndex = nil
            }
            if nextMode.currencyRequest?.pair != mode.currencyRequest?.pair {
                currencyRate = nil
            }
            mode = nextMode
            updateMatches()
        }
    }

    private(set) var matches: [LaunchableApp]
    private(set) var mode: LauncherMode = .apps
    private(set) var currencyRate: Result<CurrencyRate, CurrencyRateError>?
    private(set) var dictionaryResult: DictionaryResult?
    private(set) var selectedDictionaryIndex: Int?
    private var launchError: String?
    private let apps: [LaunchableApp]
    private let recentApps: [LaunchableApp]
    private(set) var showsAllApps = false
    private var isLaunching = false
    private var selectedIndex: Int?
    private let currencyRates: CurrencyRates

    init(apps: [LaunchableApp], recentAppPaths: [String] = [], currencyRates: CurrencyRates = CurrencyRates()) {
        let sortedApps = apps.sorted(by: LaunchableApp.displayOrder)
        var remainingApps = sortedApps
        let recent = recentAppPaths.prefix(LauncherLayout.gridColumns).compactMap { path -> LaunchableApp? in
            guard let index = remainingApps.firstIndex(where: { $0.url.path == path }) else { return nil }
            return remainingApps.remove(at: index)
        }
        self.apps = sortedApps
        recentApps = recent
        matches = recent
        self.currencyRates = currencyRates
    }

    var selectedApp: LaunchableApp? {
        selectedIndex.map { matches[$0] }
    }

    var copyableText: String? {
        switch mode {
        case let .calculator(.result(value)), let .conversion(.result(value)): value
        case let .conversion(.currency(request)):
            (try? currencyRate?.get()).flatMap { request.formatted(using: $0) }
        case .dictionary: selectedDictionaryEntry?.text
        default: nil
        }
    }

    var selectedDictionaryEntry: DictionaryEntry? {
        guard case let .entries(entries) = dictionaryResult,
              let index = selectedDictionaryIndex, entries.indices.contains(index) else { return nil }
        return entries[index]
    }

    var allDictionaryText: String? {
        guard case let .entries(entries) = dictionaryResult, !entries.isEmpty else { return nil }
        if entries.count == 1 { return entries.first?.text }
        return entries.map { "\($0.source)\n\($0.text)" }.joined(separator: "\n\n")
    }

    var browseReturnLabel: String? {
        guard isBrowsingApps else { return nil }
        if selectedIndex != nil { return "Open App" }
        return showsAllApps ? "Show Recent Apps" : "Show All Apps"
    }

    var statusMessage: String? {
        guard mode == .apps else { return nil }
        if matches.isEmpty {
            if hasQuery { return "No matching app" }
            return showsAllApps ? "No applications found" : "No recent apps"
        }
        return launchError
    }

    private var hasQuery: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isBrowsingApps: Bool {
        mode == .apps && !hasQuery
    }

    private var isShowingRecents: Bool {
        isBrowsingApps && !showsAllApps
    }

    func toggleAppList() -> Bool {
        guard isBrowsingApps, selectedIndex == nil else { return false }
        showsAllApps.toggle()
        updateMatches()
        return true
    }

    func lookUp(
        _ term: String, using lookup: @Sendable (String) async -> [DictionaryEntry] = SystemDictionary.lookup
    ) async {
        guard !term.isEmpty, mode == .dictionary(term), !Task.isCancelled else { return }
        let entries = await lookup(term)
        guard !Task.isCancelled, mode == .dictionary(term) else { return }
        dictionaryResult = entries.isEmpty ? .noEntry : .entries(entries)
        selectedDictionaryIndex = entries.indices.first
    }

    func lookUpCurrency(_ request: CurrencyConversion) async {
        guard mode.currencyRequest == request, !Task.isCancelled else { return }
        if case .success = currencyRate { return }

        currencyRate = nil
        let result: Result<CurrencyRate, CurrencyRateError>
        do {
            try await Task.sleep(for: .milliseconds(300))
            result = .success(try await currencyRates.rate(for: request.pair))
        } catch {
            result = .failure(error as? CurrencyRateError ?? .unavailable)
        }
        guard mode.currencyRequest == request, !Task.isCancelled else { return }
        currencyRate = result
    }

    func moveSelection(_ direction: LauncherDirection) -> Bool {
        if case let .entries(entries) = dictionaryResult, let index = selectedDictionaryIndex {
            switch direction {
            case .up: selectedDictionaryIndex = max(index - 1, entries.startIndex)
            case .down: selectedDictionaryIndex = min(index + 1, entries.endIndex - 1)
            case .left, .right: return false
            }
            return true
        }

        guard !matches.isEmpty else { return false }
        let first = matches.startIndex
        let last = matches.endIndex - 1
        let columns = LauncherLayout.gridColumns

        guard let index = selectedIndex else {
            let startsAtEnd = direction == .up || direction == .left
            select(index: startsAtEnd ? last : first)
            return true
        }

        let column = (index - first) % columns

        switch direction {
        case .left:
            if column > 0 { select(index: index - 1) }
        case .right:
            if column < columns - 1, index < last { select(index: index + 1) }
        case .up:
            if index - columns >= first { select(index: index - columns) }
        case .down:
            if index - column + columns <= last {
                select(index: min(index + columns, last))
            }
        }
        return true
    }

    func select(_ app: LaunchableApp) {
        guard let index = matches.firstIndex(where: { $0.url == app.url }) else { return }
        select(index: index)
    }

    func recentShortcutNumber(for app: LaunchableApp) -> Int? {
        guard isShowingRecents else { return nil }
        return matches.firstIndex(where: { $0.url == app.url }).map { $0 + 1 }
    }

    func selectRecentApp(number: Int) -> Bool {
        guard isShowingRecents, number > 0, matches.indices.contains(number - 1) else { return false }
        select(index: number - 1)
        return true
    }

    func beginLaunch() -> LaunchableApp? {
        guard !isLaunching, let app = selectedApp else { return nil }
        isLaunching = true
        launchError = nil
        return app
    }

    func failLaunch(_ app: LaunchableApp) {
        isLaunching = false
        if selectedApp?.url == app.url {
            launchError = "Couldn’t open this app"
        }
    }

    private func select(index: Int) {
        guard selectedIndex != index else { return }
        selectedIndex = index
        launchError = nil
    }

    private func updateMatches() {
        selectedIndex = nil
        launchError = nil
        guard mode == .apps else {
            matches = []
            return
        }
        if hasQuery {
            matches = FuzzySearch.matches(for: query, among: apps)
            selectedIndex = matches.indices.first
        } else {
            matches = showsAllApps ? apps : recentApps
        }
    }
}

struct LauncherView: View {
    @Bindable var session: LauncherSession
    let submit: () -> Void
    let launchSelectedApp: () -> Void
    let dismiss: () -> Void
    let resize: (CGFloat) -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        let appearance = searchAppearance
        let glassShape = RoundedRectangle(cornerRadius: LauncherLayout.panelCornerRadius, style: .circular)

        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: appearance.icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32)
                    .accessibilityHidden(true)

                TextField(appearance.prompt, text: $session.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 25))
                    .focused($searchFocused)
                    .onSubmit(submit)
            }
            .padding(.horizontal, LauncherLayout.contentInset)
            .frame(height: LauncherLayout.searchHeight)

            Divider()
                .padding(.horizontal, LauncherLayout.contentInset)
                .frame(height: LauncherLayout.searchResultsGap)

            resultContent
                .padding(.vertical, LauncherLayout.resultsInset)
                .frame(maxWidth: .infinity)
        }
        .frame(width: LauncherLayout.width)
        .fixedSize(horizontal: false, vertical: true)
        .glassEffect(.regular, in: glassShape)
        .clipShape(glassShape)
        .defaultFocus($searchFocused, true)
        .onAppear { searchFocused = true }
        .onExitCommand(perform: dismiss)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            resize(height)
        }
        .task(id: session.mode.dictionaryTerm) { [term = session.mode.dictionaryTerm] in
            guard let term, !term.isEmpty else { return }
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                return
            }
            await session.lookUp(term)
        }
        .task(id: session.mode.currencyRequest) { [request = session.mode.currencyRequest] in
            guard let request else { return }
            await session.lookUpCurrency(request)
        }
    }

    private var searchAppearance: (icon: String, prompt: String) {
        switch session.mode {
        case .apps: ("magnifyingglass", "Launch an app")
        case .help: ("questionmark.circle", "SpotLite Help")
        case .calculator: ("function", "Calculate")
        case .conversion: ("arrow.left.arrow.right", "Convert units and currencies")
        case .dictionary: ("book", "Look up a word or phrase")
        }
    }

    @ViewBuilder
    private var resultContent: some View {
        switch session.mode {
        case let .dictionary(term):
            dictionaryContent(term: term)
        case let .calculator(calculation):
            calculationResult(calculation)
        case let .conversion(conversion):
            conversionResult(conversion)
        case .help:
            VStack(alignment: .leading, spacing: 12) {
                LauncherHelp()
                Link("github.com/emtxt/SpotLite", destination: URL(string: "https://github.com/emtxt/SpotLite")!)
                    .font(.callout)
            }
            .padding(.horizontal, LauncherLayout.contentInset)
            .padding(.vertical, 4)
        case .apps:
            results
        }
    }

    @ViewBuilder
    private func dictionaryContent(term: String) -> some View {
        switch session.dictionaryResult {
        case let .entries(entries):
            VStack(spacing: 0) {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(entries.indices, id: \.self) { index in
                                let entry = entries[index]
                                let isSelected = index == session.selectedDictionaryIndex
                                VStack(alignment: .leading, spacing: 4) {
                                    dictionaryText(entry)
                                        .textSelection(.enabled)
                                        .font(.system(size: 15))
                                        .lineSpacing(3)
                                    Text(entry.source)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(LauncherLayout.contentInset - LauncherLayout.selectionInset)
                                .background { selectionBackground(isSelected) }
                                .accessibilityElement(children: .contain)
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            }
                        }
                        .padding(.horizontal, LauncherLayout.selectionInset)
                        .padding(.vertical, 4)
                    }
                    .onChange(of: session.selectedDictionaryIndex) { _, index in
                        if let index { reader.scrollTo(index, anchor: .top) }
                    }
                }
                .id(term)
                Divider()
                    .padding(.horizontal, LauncherLayout.contentInset)
                HStack(spacing: 16) {
                    keyboardHint("Copy", keys: "↩", spokenKeys: "Return")
                    keyboardHint("Copy All", keys: "⇧↩", spokenKeys: "Shift-Return")
                    keyboardHint("Open in Dictionary", keys: "⌘↩", spokenKeys: "Command-Return")
                }
                .padding(.horizontal, LauncherLayout.contentInset)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .frame(height: LauncherLayout.dictionaryFooterHeight)
            }
            .frame(height: entries.count == 1 ? LauncherLayout.dictionaryEntryHeight : LauncherLayout.dictionaryEntriesHeight)
        case .noEntry:
            status("No entry in your active dictionaries")
        case nil:
            status(term.isEmpty ? "Enter a word or phrase" : "Looking up…")
        }
    }

    private func dictionaryText(_ entry: DictionaryEntry) -> Text {
        guard let runs = entry.styledText else { return Text(entry.text) }

        let text = runs.reduce(into: AttributedString()) { text, run in
            let style = run.style
            var span = AttributedString(run.text)
            let weight: Font.Weight = style.contains(.headword) || style.contains(.bold) ? .semibold : .medium
            var font: Font
            if style.contains(.headword) {
                font = .system(size: 21, weight: weight)
            } else if style.contains(.pronunciation) || style.contains(.partOfSpeech) || style.contains(.example) {
                font = .system(size: 14)
                span.swiftUI.foregroundColor = .secondary
            } else if style.contains(.senseNumber) {
                font = .system(size: 14, weight: .semibold)
            } else {
                font = .system(size: 15, weight: style.isDisjoint(with: [.bold, .translation]) ? .regular : weight)
            }
            if !style.isDisjoint(with: [.italic, .partOfSpeech, .example]) { font = font.italic() }
            span.swiftUI.font = font
            text += span
        }
        return Text(text)
    }

    @ViewBuilder
    private func calculationResult(_ calculation: MathCalculation) -> some View {
        switch calculation {
        case .awaitingExpression:
            calculatorFunctions
        case let .result(value):
            copyableResult(value)
        case .invalidExpression:
            status("Invalid or incomplete expression")
        case .nonFiniteResult:
            status("The expression has no finite result")
        case .expressionTooLong:
            status("Expression is too long")
        }
    }

    private var calculatorFunctions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Functions")
                .font(.callout.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: 6) {
                ForEach(MathCalculation.functionSignatures, id: \.self) { signature in
                    Text(signature)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, LauncherLayout.contentInset)
    }

    @ViewBuilder
    private func conversionResult(_ conversion: Conversion) -> some View {
        switch conversion {
        case .awaitingConversion, .invalidConversion:
            status("Try ~451 f to c or ~100 usd to eur")
        case let .result(value):
            copyableResult(value)
        case .incompatibleUnits:
            status("Choose two units of the same kind")
        case .nonFiniteResult:
            status("The conversion has no finite result")
        case .currency:
            currencyResult
        }
    }

    @ViewBuilder
    private var currencyResult: some View {
        switch session.currencyRate {
        case let .success(rate):
            if let value = session.copyableText {
                VStack(alignment: .leading, spacing: 0) {
                    copyableResult(value)
                    Text("Rate as of \(rate.date) by frankfurter.dev")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, LauncherLayout.contentInset)
                        .padding(.bottom, LauncherLayout.resultsInset)
                }
            } else {
                status("The conversion has no finite result")
            }
        case .failure(.unsupportedPair):
            status("Frankfurter has no rate for this currency pair")
        case .failure(.unavailable):
            status("Exchange rates unavailable")
        case nil:
            status("Looking up exchange rate…")
        }
    }

    private func copyableResult(_ value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "equal")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(value)
                .font(.system(size: 28, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .textSelection(.enabled)
                .accessibilityLabel("Result, \(value)")
            Spacer()
            keyboardHint("Copy", keys: "↩", spokenKeys: "Return")
                .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: LauncherLayout.copyableResultHeight)
        .padding(.horizontal, LauncherLayout.contentInset)
    }

    private func keyboardHint(_ action: String, keys: String, spokenKeys: String) -> some View {
        HStack(spacing: 5) {
            Text(keys)
                .font(.system(.caption, design: .monospaced, weight: .medium))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            Text(action)
                .font(.caption)
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(action)
        .accessibilityHint("Press \(spokenKeys)")
    }

    private var results: some View {
        VStack(spacing: 0) {
            if !session.matches.isEmpty {
                appGrid
            }
            if let message = session.statusMessage {
                status(message)
            }
            if let action = session.browseReturnLabel {
                keyboardHint(action, keys: "↩", spokenKeys: "Return")
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, LauncherLayout.contentInset)
                    .padding(.top, LauncherLayout.gridSpacing)
            }
        }
    }

    private func status(_ message: String) -> some View {
        Text(message)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: LauncherLayout.rowHeight)
            .padding(.horizontal, LauncherLayout.contentInset)
    }

    private var appGrid: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: LauncherLayout.gridSpacing),
            count: LauncherLayout.gridColumns
        )
        let top = "app-grid-top"

        return ScrollViewReader { reader in
            ScrollView {
                LazyVGrid(columns: columns, spacing: LauncherLayout.gridSpacing) {
                    ForEach(session.matches, id: \.url) { app in
                        gridCell(app)
                    }
                }
                .padding(.horizontal, LauncherLayout.selectionInset)
                .id(top)
            }
            .frame(height: LauncherLayout.gridHeight(items: session.matches.count))
            .onChange(of: session.selectedApp?.url) { _, url in
                if let url {
                    reader.scrollTo(url)
                } else {
                    reader.scrollTo(top, anchor: .top)
                }
            }
            .onChange(of: session.query) {
                reader.scrollTo(top, anchor: .top)
            }
            .onChange(of: session.showsAllApps) {
                reader.scrollTo(top, anchor: .top)
            }
        }
    }

    private func gridCell(_ app: LaunchableApp) -> some View {
        let isSelected = session.selectedApp?.url == app.url
        let shortcut = session.recentShortcutNumber(for: app)

        return Button {
            session.select(app)
            launchSelectedApp()
        } label: {
            VStack(spacing: 4) {
                appIcon(app, size: 64)
                Text(app.name)
                    .font(.system(size: 12, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity)
            .frame(height: LauncherLayout.gridCellHeight)
            .overlay(alignment: .topTrailing) {
                if let shortcut {
                    Text("⌘\(shortcut)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(5)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            .background {
                if isSelected {
                    let shape = RoundedRectangle(cornerRadius: 12)
                    shape.fill(Color.accentColor.opacity(0.14))
                        .overlay { shape.strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1) }
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(shortcut.map { "Press Command-\($0) to open" } ?? "")
        .help("\(app.name) (\(appLocation(app)))")
    }

    @ViewBuilder
    private func selectionBackground(_ isSelected: Bool) -> some View {
        if isSelected {
            let shape = RoundedRectangle(cornerRadius: 12)
            shape.fill(Color.accentColor.opacity(0.14))
                .overlay { shape.strokeBorder(Color.accentColor, lineWidth: 2) }
                .allowsHitTesting(false)
        }
    }

    private func appIcon(_ app: LaunchableApp, size: CGFloat) -> some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private func appLocation(_ app: LaunchableApp) -> String {
        (app.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }
}
