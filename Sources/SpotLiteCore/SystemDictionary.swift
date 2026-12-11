import CoreServices
import Darwin
import Foundation

package struct DictionaryEntry: Equatable, Sendable {
    package let source: String
    package let text: String
    package let styledText: [DictionaryRun]?
    package let openURL: URL?

    package init(source: String, text: String, styledText: [DictionaryRun]? = nil, openURL: URL? = nil) {
        self.source = source
        self.text = text
        self.styledText = styledText
        self.openURL = openURL
    }
}

package enum SystemDictionary {
    package static func term(from query: String) -> String? {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.first == ">" else { return nil }
        return query.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @concurrent
    package static func lookup(_ term: String) async -> [DictionaryEntry] {
        guard !term.isEmpty, !Task.isCancelled else { return [] }
        let text = term as CFString
        let range = CFRange(location: 0, length: CFStringGetLength(text))

        if let sources = DictionarySources.shared,
           let dictionaries = sources.copyActive(nil)?.takeRetainedValue() {
            var entries: [DictionaryEntry] = []
            for index in 0..<CFArrayGetCount(dictionaries) {
                guard !Task.isCancelled else { return [] }
                guard let pointer = CFArrayGetValueAtIndex(dictionaries, index) else { continue }
                let dictionary = Unmanaged<DCSDictionary>.fromOpaque(pointer).takeUnretainedValue()
                guard let entry = definition(in: dictionary, text: text, range: range) else { continue }
                let name = sources.name(dictionary)?.takeUnretainedValue() as String? ?? "Dictionary"
                let sourceID = sources.identifier?(dictionary)?.takeUnretainedValue() as String?
                let record = sources.markup?.entry(in: dictionary, for: text)
                let url = entryURL(term: term, sourceID: sourceID, referenceID: record?.referenceID)
                entries.append(DictionaryEntry(source: name, text: entry, styledText: record?.styledText, openURL: url))
            }
            return withExtendedLifetime(dictionaries) { entries }
        }

        // The documented API can still return a single entry if source enumeration is unavailable.
        guard let entry = definition(in: nil, text: text, range: range) else { return [] }
        return [DictionaryEntry(source: "Dictionary", text: entry, openURL: entryURL(term: term))]
    }

    static func entryURL(term: String, sourceID: String? = nil, referenceID: String? = nil) -> URL? {
        func encode(_ component: String?) -> String? {
            guard let component, !component.isEmpty else { return nil }
            let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
            return component.addingPercentEncoding(withAllowedCharacters: allowed)
        }

        let sourceID = encode(sourceID)
        if let sourceID, let referenceID = encode(referenceID) {
            return URL(string: "x-dictionary:r:\(referenceID):\(sourceID)")
        }
        guard let term = encode(term) else { return nil }
        let sourceSuffix = sourceID.map { ":\($0)" } ?? ""
        return URL(string: "x-dictionary:d:\(term)\(sourceSuffix)")
    }

    private static func definition(in dictionary: DCSDictionary?, text: CFString, range: CFRange) -> String? {
        guard let definition = DCSCopyTextDefinition(dictionary, text, range)?.takeRetainedValue() else { return nil }
        let entry = (definition as String).trimmingCharacters(in: .whitespacesAndNewlines)
        return entry.isEmpty ? nil : entry
    }
}

private struct DictionarySources: Sendable {
    typealias CopyActive = @convention(c) (CFDictionary?) -> Unmanaged<CFArray>?
    typealias SourceString = @convention(c) (DCSDictionary) -> Unmanaged<CFString>?

    let copyActive: CopyActive
    let name: SourceString
    let identifier: SourceString?
    let markup: DictionaryMarkupSource?

    // The per-source entry points are undocumented. Keep them optional and the loaded framework alive.
    static let shared: Self? = {
        let path = "/System/Library/Frameworks/CoreServices.framework/Frameworks/DictionaryServices.framework/DictionaryServices"
        guard let framework = dlopen(path, RTLD_LAZY | RTLD_LOCAL) else { return nil }
        guard let copyActive = dlsym(framework, "DCSCopyActiveDictionaries"),
              let name = dlsym(framework, "DCSDictionaryGetName") else {
            dlclose(framework)
            return nil
        }
        return Self(
            copyActive: unsafeBitCast(copyActive, to: CopyActive.self),
            name: unsafeBitCast(name, to: SourceString.self),
            identifier: dlsym(framework, "DCSDictionaryGetIdentifier").map { unsafeBitCast($0, to: SourceString.self) },
            markup: DictionaryMarkupSource(framework: framework)
        )
    }()
}

private struct DictionaryMarkupSource: Sendable {
    typealias CopyRecords = @convention(c) (DCSDictionary, CFString, UnsafeRawPointer?, UnsafeRawPointer?) -> Unmanaged<CFArray>?
    typealias CopyData = @convention(c) (UnsafeRawPointer) -> Unmanaged<CFTypeRef>?

    let copyRecords: CopyRecords
    let copyData: CopyData

    init?(framework: UnsafeMutableRawPointer) {
        guard let records = dlsym(framework, "DCSCopyRecordsForSearchString"),
              let data = dlsym(framework, "DCSRecordCopyData") else { return nil }
        copyRecords = unsafeBitCast(records, to: CopyRecords.self)
        copyData = unsafeBitCast(data, to: CopyData.self)
    }

    func entry(in dictionary: DCSDictionary, for term: CFString) -> DictionaryMarkup? {
        // The text lookup and the record search both use the first matching entry in this source.
        guard let records = copyRecords(dictionary, term, nil, nil)?.takeRetainedValue(),
              CFArrayGetCount(records) > 0 else { return nil }

        return withExtendedLifetime(records) {
            guard let record = CFArrayGetValueAtIndex(records, 0),
                  let data = copyData(record)?.takeRetainedValue() else { return nil }
            let markup = (data as? String) ?? (data as? Data).flatMap { String(data: $0, encoding: .utf8) }
            return markup.flatMap(DictionaryMarkup.parse)
        }
    }
}
