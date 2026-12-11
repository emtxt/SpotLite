import class Expression.Expression
import Foundation

private typealias NumericExpression = Expression

package enum MathCalculation: Equatable {
    case awaitingExpression
    case result(String)
    case invalidExpression
    case nonFiniteResult
    case expressionTooLong

    package static func evaluate(query: String) -> Self? {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.first == "=" else { return nil }
        let expression = query.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !expression.isEmpty else { return .awaitingExpression }
        // Bound the work of the recursive parser when a large input is pasted into the launcher.
        guard expression.utf8.count <= 1024 else { return .expressionTooLong }

        let normalized = expression
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
        let parsed = NumericExpression.parse(normalized, usingCache: false)
        let calculation = NumericExpression(parsed)
        guard let value = try? calculation.evaluate() else { return .invalidExpression }
        guard value.isFinite else { return .nonFiniteResult }
        if let integer = Int64(exactly: value) { return .result(String(integer)) }
        let formatted = String(format: "%.15g", locale: Locale(identifier: "en_US_POSIX"), value)
        return .result(formatted)
    }
}
