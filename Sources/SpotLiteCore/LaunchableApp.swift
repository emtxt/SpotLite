import Foundation

public struct LaunchableApp: Equatable, Sendable {
    public let name: String
    public let url: URL
    package enum Category: CaseIterable, Sendable {
        case applications
        case utilities
    }

    package let category: Category?
    let searchNames: [SearchName]

    public init(name: String, url: URL, alternateName: String? = nil, backgroundOnly: Bool = false) {
        self.name = name
        self.url = url
        // Finder sits directly in CoreServices, outside its auxiliary Applications folder.
        if backgroundOnly || url.path.hasPrefix("/System/Library/CoreServices/Applications/") {
            category = nil
        } else if url.path.hasPrefix("/System/Applications/Utilities/") {
            category = .utilities
        } else {
            category = .applications
        }

        let displayName = SearchName(name)
        if let alternateName {
            let alternate = SearchName(alternateName)
            searchNames = alternate == displayName ? [displayName] : [displayName, alternate]
        } else {
            searchNames = [displayName]
        }
    }

    package static func displayOrder(_ lhs: Self, _ rhs: Self) -> Bool {
        let nameOrder = lhs.name.localizedStandardCompare(rhs.name)
        if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
        return lhs.url.path < rhs.url.path
    }
}

struct SearchName: Equatable, Sendable {
    let words: [Substring]

    init(_ name: String) {
        words = name
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .split { !$0.isLetter && !$0.isNumber }
    }

    var compact: String { words.joined() }
    var initials: String { String(words.compactMap(\.first)) }
}
