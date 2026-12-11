import Foundation

public enum FuzzySearch {
    public static func matches(for query: String, among apps: [LaunchableApp]) -> [LaunchableApp] {
        let query = SearchName(query).compact
        guard !query.isEmpty else { return [] }
        let queryCharacters = Array(query)

        let ranked = apps.compactMap { app -> (app: LaunchableApp, rank: Rank)? in
            let scores = app.searchNames.compactMap { rank(query, characters: queryCharacters, against: $0) }
            guard let bestRank = scores.min() else { return nil }
            return (app, bestRank)
        }
        return ranked
            .sorted { lhs, rhs in
                ranksBefore(lhs.app, rank: lhs.rank, other: rhs.app, otherRank: rhs.rank)
            }
            .map(\.app)
    }

    private struct Rank: Comparable {
        enum Match: Int {
            case exact, prefix, substring, initials, subsequence, typo
        }

        let match: Match
        let penalty: Int
        let length: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            (lhs.match.rawValue, lhs.penalty, lhs.length) < (rhs.match.rawValue, rhs.penalty, rhs.length)
        }
    }

    private static func rank(_ query: String, characters: [Character], against name: SearchName) -> Rank? {
        let candidate = name.compact
        let length = candidate.count
        if candidate == query {
            return Rank(match: .exact, penalty: 0, length: length)
        }
        if candidate.hasPrefix(query) {
            return Rank(match: .prefix, penalty: 0, length: length)
        }
        if let range = candidate.range(of: query) {
            let offset = candidate.distance(from: candidate.startIndex, to: range.lowerBound)
            return Rank(match: .substring, penalty: offset, length: length)
        }
        if name.initials.hasPrefix(query) {
            return Rank(match: .initials, penalty: name.words.count - characters.count, length: length)
        }
        if let penalty = subsequencePenalty(characters, in: candidate) {
            return Rank(match: .subsequence, penalty: penalty, length: length)
        }

        let tolerance = characters.count >= 8 ? 2 : 1
        guard characters.count >= 4, abs(length - characters.count) <= tolerance else { return nil }
        let distance = editDistance(characters, Array(candidate))
        return distance <= tolerance ? Rank(match: .typo, penalty: distance, length: length) : nil
    }

    private static func ranksBefore(
        _ app: LaunchableApp, rank: Rank, other: LaunchableApp, otherRank: Rank
    ) -> Bool {
        if rank != otherRank { return rank < otherRank }
        return LaunchableApp.displayOrder(app, other)
    }

    private static func subsequencePenalty(_ query: [Character], in candidate: String) -> Int? {
        var matched = 0
        var firstOffset = 0
        for (offset, character) in candidate.enumerated() where character == query[matched] {
            if matched == 0 { firstOffset = offset }
            matched += 1
            if matched == query.count {
                let gaps = offset - firstOffset + 1 - query.count
                return 2 * gaps + firstOffset
            }
        }
        return nil
    }

    // Optimal string alignment distance counts an adjacent transposition as one edit.
    private static func editDistance(_ query: [Character], _ candidate: [Character]) -> Int {
        var previousPrevious: [Int] = []
        var previous = Array(0...candidate.count)

        for (row, queryCharacter) in query.enumerated() {
            var current = [row + 1]
            for (column, candidateCharacter) in candidate.enumerated() {
                let substitution = previous[column] + (queryCharacter == candidateCharacter ? 0 : 1)
                var distance = min(previous[column + 1] + 1, current[column] + 1, substitution)
                if row > 0, column > 0,
                   queryCharacter == candidate[column - 1], query[row - 1] == candidateCharacter {
                    distance = min(distance, previousPrevious[column - 1] + 1)
                }
                current.append(distance)
            }
            previousPrevious = previous
            previous = current
        }

        return previous[candidate.count]
    }
}
