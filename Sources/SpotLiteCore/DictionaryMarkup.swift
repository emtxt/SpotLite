import Foundation

package struct DictionaryRun: Equatable, Sendable {
    package struct Style: OptionSet, Sendable {
        package let rawValue: UInt8
        package init(rawValue: UInt8) { self.rawValue = rawValue }

        package static let headword = Self(rawValue: 1 << 0)
        package static let bold = Self(rawValue: 1 << 1)
        package static let italic = Self(rawValue: 1 << 2)
        package static let pronunciation = Self(rawValue: 1 << 3)
        package static let partOfSpeech = Self(rawValue: 1 << 4)
        package static let senseNumber = Self(rawValue: 1 << 5)
        package static let example = Self(rawValue: 1 << 6)
        package static let translation = Self(rawValue: 1 << 7)
    }

    package fileprivate(set) var text: String
    package let style: Style
}

struct DictionaryMarkup {
    let referenceID: String?
    let styledText: [DictionaryRun]?

    static func parse(_ markup: String) -> Self? {
        // A record may be wrapped in an HTML page. Only the dictionary entry supplies text.
        guard let start = markup.range(of: "<d:entry"),
              let end = markup.range(of: "</d:entry>", range: start.upperBound..<markup.endIndex) else {
            return nil
        }
        let entry = markup[start.lowerBound..<end.upperBound]
            .replacingOccurrences(of: "&nbsp;", with: "&#160;")
        let parser = XMLParser(data: Data(entry.utf8))
        let listener = EntryParser()
        parser.delegate = listener
        parser.externalEntityResolvingPolicy = .never

        guard parser.parse() else { return nil }
        let isStyled = listener.runs.contains { !$0.style.isEmpty || $0.text.contains("\n") }
        return Self(referenceID: listener.referenceID, styledText: isStyled ? listener.runs : nil)
    }
}

private final class EntryParser: NSObject, XMLParserDelegate {
    private struct Element {
        let style: DictionaryRun.Style
        let block: Bool
        let hidden: Bool
    }

    private static let blockTags: Set<String> = ["br", "div", "p", "li", "h1", "h2", "h3", "h4"]
    private static let blockClasses: Set<String> = ["hg", "hwg", "se1", "se2", "semb", "exg", "t_subsense"]
    private static let hiddenTags: Set<String> = ["script", "style", "d:index"]

    private var elements: [Element] = []
    private var pendingSpace = false
    private var pendingBreak = false
    private var pendingIndent = false
    private(set) var runs: [DictionaryRun] = []
    private(set) var referenceID: String?

    func parser(
        _ parser: XMLParser, didStartElement tag: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        if elements.isEmpty, tag == "d:entry" { referenceID = attributes["id"] }
        let classes = Set((attributes["class"] ?? "").split(whereSeparator: \.isWhitespace).map(String.init))
        var style = elements.last?.style ?? []
        if ["h1", "h2", "h3", "h4"].contains(tag) || classes.contains("hw") { style.insert(.headword) }
        if tag == "b" || tag == "strong" { style.insert(.bold) }
        if tag == "i" || tag == "em" { style.insert(.italic) }
        if tag == "d:prn" || !classes.isDisjoint(with: ["prx", "ph"]) { style.insert(.pronunciation) }
        if tag == "d:pos" || !classes.isDisjoint(with: ["pos", "ps"]) { style.insert(.partOfSpeech) }
        if classes.contains("sn") { style.insert(.senseNumber) }
        if classes.contains("ex") { style.insert(.example) }
        if classes.contains("trans") { style.insert(.translation) }

        let hidden = elements.last?.hidden == true || Self.hiddenTags.contains(tag)
            || attributes["hidden"] != nil || attributes["aria-hidden"] == "true"
        let block = Self.blockTags.contains(tag) || !classes.isDisjoint(with: Self.blockClasses)
        elements.append(Element(style: style, block: block, hidden: hidden))
        if !hidden, block { startLine(indented: classes.contains("exg")) }
    }

    func parser(_ parser: XMLParser, didEndElement tag: String, namespaceURI: String?, qualifiedName: String?) {
        if let element = elements.popLast(), !element.hidden, element.block {
            startLine()
        }
    }

    func parser(_ parser: XMLParser, foundCharacters text: String) {
        appendText(text)
    }

    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        if let text = String(data: data, encoding: .utf8) { appendText(text) }
    }

    private func startLine(indented: Bool = false) {
        pendingSpace = false
        pendingBreak = true
        pendingIndent = indented
    }

    private func appendText(_ text: String) {
        guard let element = elements.last, !element.hidden else { return }
        if text.first?.isWhitespace == true { pendingSpace = true }
        let words = text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return }

        if pendingBreak {
            if !runs.isEmpty { append("\n", style: []) }
            if pendingIndent { append("  ", style: []) }
        } else if pendingSpace, !runs.isEmpty {
            append(" ", style: element.style)
        }
        append(words.joined(separator: " "), style: element.style)
        pendingSpace = text.last?.isWhitespace == true
        pendingBreak = false
        pendingIndent = false
    }

    private func append(_ text: String, style: DictionaryRun.Style) {
        if let last = runs.indices.last, runs[last].style == style {
            runs[last].text += text
        } else {
            runs.append(DictionaryRun(text: text, style: style))
        }
    }
}
