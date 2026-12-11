@testable import SpotLiteCore
import Testing

struct MathCalculationTests {
    @Test(arguments: [
        ("=2 + 3 * 4", "14"),
        ("=(2 + 3) * 4", "20"),
        (" = (6 × 3 − 2) ÷ 4 ", "4"),
        ("=sqrt(81) + pow(2, 3)", "17"),
        ("=pow(2, 8)", "256"),
        ("=0.1+0.2", "0.3"),
        ("=9007199254740990+1", "9007199254740991")
    ])
    func evaluatesAndFormatsExpressions(query: String, result: String) {
        #expect(MathCalculation.evaluate(query: query) == .result(result))
    }

    @Test(arguments: ["", "2 + 3", "App=Name"])
    func requiresAnEqualsPrefix(query: String) {
        #expect(MathCalculation.evaluate(query: query) == nil)
    }

    @Test func distinguishesIncompleteInvalidAndNonFiniteResults() {
        #expect(MathCalculation.evaluate(query: "= ") == .awaitingExpression)
        #expect(MathCalculation.evaluate(query: "=2 +") == .invalidExpression)
        #expect(MathCalculation.evaluate(query: "=2^8") == .invalidExpression)
        #expect(MathCalculation.evaluate(query: "=unknown(2)") == .invalidExpression)
        #expect(MathCalculation.evaluate(query: "=1 / 0") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=sqrt(-1)") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=" + String(repeating: "1+", count: 600)) == .expressionTooLong)
    }
}
