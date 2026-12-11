@testable import SpotLiteCore
import Testing

struct MathCalculationTests {
    @Test(arguments: [
        ("=2 + 3 * 4", "14"),
        ("=(2 + 3) * 4", "20"),
        ("=10 - 3 - 2", "5"),
        ("=24 / 3 * 2 % 5", "1"),
        ("=2 * -(3 - 5)", "4"),
        ("=-5 % 3", "-2"),
        (" = (6 × 3 − 2) ÷ 4 ", "4"),
        ("=0x2A + .5 + 2.5e-1 + 1E+2", "142.75"),
        ("=2e-2-1", "-0.98"),
        ("=.5E1 + 0xff", "260"),
        ("=pi", "3.14159265358979"),
        ("=2e3 + ln(exp(1))", "2001"),
        ("=log(8, 2)", "3"),
        ("=log(100, 10)", "2"),
        ("=log(0.25, 0.5)", "2"),
        ("=cbrt(-27)", "-3"),
        ("=hypot(3, 4)", "5"),
        ("=trunc(-2.9)", "-2"),
        ("=sqrt(81) + pow(2, 3)", "17"),
        ("=pow(2, 8)", "256"),
        ("=floor(2.9) + ceil(2.1) + round(-2.5)", "2"),
        ("=cos(pi) + sin(pi/2) + tan(0)", "0"),
        ("=acos(0)/pi + asin(1)/pi + atan(1)/pi + atan2(1, 0)/pi", "1.75"),
        ("=abs(mod(-5.5, 2)) + ln(1)", "1.5"),
        ("=max(-3, 5, min(9, 8, 7))", "7"),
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

    @Test(arguments: ["=2^", "=2^^3", "=1 < 2", "=true", "=+2", "=unknown(2)", "=sqrt()", "=sqrt(1, 2)",
                      "=min(1)", "=pow(2,)", "=hypot(3)", "=pi()", "=(2 + 3", "=2 3", "=[1, 2]",
                      "=tau", "=e", "=phi", "=sqrt2", "=ln2", "=ln10",
                      "=log(2)", "=ln(8, 2)", "=log2(8)", "=log10(100)"])
    func rejectsUnsupportedSymbolsAndMalformedSyntax(query: String) {
        #expect(MathCalculation.evaluate(query: query) == .invalidExpression)
    }

    @Test(arguments: ["=.", "=1.", "=1.e2", "=2e", "=2e-", "=2e +1", "=0x", "=0X2A", "=0x1p2", "=２"])
    func rejectsMalformedNumbers(query: String) {
        #expect(MathCalculation.evaluate(query: query) == .invalidExpression)
    }

    @Test(arguments: [
        ("=2^8", "256"),
        ("=2^3^2", "512"),
        ("=(2^3)^2", "64"),
        ("=-2^2", "-4"),
        ("=(-2)^2", "4"),
        ("=2^-2^2", "0.0625"),
        ("=2 * 3^2 + 1", "19"),
        ("=9^0.5", "3")
    ])
    func evaluatesPowersWithStandardPrecedence(query: String, result: String) {
        #expect(MathCalculation.evaluate(query: query) == .result(result))
    }

    @Test func distinguishesIncompleteInvalidAndNonFiniteResults() {
        #expect(MathCalculation.evaluate(query: "= ") == .awaitingExpression)
        #expect(MathCalculation.evaluate(query: "=2 +") == .invalidExpression)
        #expect(MathCalculation.evaluate(query: "=1 / 0") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=sqrt(-1)") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=(-2)^0.5") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=ln(0)") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=log(-8, 2)") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=log(8, 0)") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=log(8, 1)") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=log(8, -2)") == .nonFiniteResult)
        #expect(MathCalculation.evaluate(query: "=" + String(repeating: "1+", count: 600)) == .expressionTooLong)
    }

    @Test func boundsNestingSeparatelyFromInputLength() {
        func nested(_ levels: Int) -> String {
            "=" + String(repeating: "(", count: levels) + "1" + String(repeating: ")", count: levels)
        }
        #expect(MathCalculation.evaluate(query: nested(63)) == .result("1"))
        #expect(MathCalculation.evaluate(query: nested(511)) == .invalidExpression)
        let powerChain = "=" + String(repeating: "1^", count: 511) + "1"
        #expect(MathCalculation.evaluate(query: powerChain) == .invalidExpression)
    }
}
