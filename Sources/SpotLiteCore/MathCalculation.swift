import Foundation

package enum MathCalculation: Equatable {
    case awaitingExpression
    case result(String)
    case invalidExpression
    case nonFiniteResult
    case expressionTooLong

    package static let functionSignatures = MathFunction.available.sorted { $0.key < $1.key }.map { name, function in
        "\(name)(\(function.parameters))"
    }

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
        var parser = MathParser(normalized)
        guard let value = try? parser.evaluate() else { return .invalidExpression }
        guard value.isFinite else { return .nonFiniteResult }
        if let integer = Int64(exactly: value) { return .result(String(integer)) }
        let formatted = String(format: "%.15g", locale: Locale(identifier: "en_US_POSIX"), value)
        return .result(formatted)
    }
}

private struct MathParser {
    enum ParseError: Error { case invalidExpression }

    private var remaining: Substring
    private var factorDepth = 0

    init(_ expression: String) {
        remaining = expression[...]
    }

    mutating func evaluate() throws -> Double {
        let value = try sum()
        guard remaining.isEmpty else { throw ParseError.invalidExpression }
        return value
    }

    private mutating func sum() throws -> Double {
        var value = try product()
        while true {
            if consume("+") { value += try product() }
            else if consume("-") { value -= try product() }
            else { return value }
        }
    }

    private mutating func product() throws -> Double {
        var value = try factor()
        while true {
            if consume("*") { value *= try factor() }
            else if consume("/") { value /= try factor() }
            else if consume("%") { value = try value.truncatingRemainder(dividingBy: factor()) }
            else { return value }
        }
    }

    private mutating func factor() throws -> Double {
        // Bound recursion separately from the input length.
        guard factorDepth < 64 else { throw ParseError.invalidExpression }
        factorDepth += 1
        defer { factorDepth -= 1 }

        if consume("-") { return try -factor() }
        let base = try primary()
        // A full factor on the right permits negative exponents and associates powers to the right.
        if consume("^") { return try pow(base, factor()) }
        return base
    }

    private mutating func primary() throws -> Double {
        if consume("(") {
            let value = try sum()
            guard consume(")") else { throw ParseError.invalidExpression }
            return value
        }

        if let value = try number() { return value }

        let name = remaining.prefix { $0.isASCII && ($0.isLetter || $0.isNumber) }
        remaining = remaining.dropFirst(name.count)
        if name == "pi" { return .pi }
        guard let function = MathFunction.available[name], consume("(") else { throw ParseError.invalidExpression }

        var arguments: [Double] = []
        repeat { arguments.append(try sum()) } while consume(",")
        guard consume(")"), let value = function.evaluate(arguments) else { throw ParseError.invalidExpression }
        return value
    }

    private mutating func number() throws -> Double? {
        let input = remaining
        if input.hasPrefix("0x") {
            remaining = input.dropFirst(2).drop { $0.isASCII && $0.isHexDigit }
        } else {
            remaining = input.drop(while: Self.isDecimalDigit)
            if remaining.first == "." {
                remaining.removeFirst()
                try requireDecimalDigits()
            }
            guard remaining.startIndex != input.startIndex else { return nil }
            if remaining.first == "e" || remaining.first == "E" {
                remaining.removeFirst()
                if remaining.first == "+" || remaining.first == "-" { remaining.removeFirst() }
                try requireDecimalDigits()
            }
        }

        guard let value = Double(input[..<remaining.startIndex]) else { throw ParseError.invalidExpression }
        return value
    }

    private mutating func requireDecimalDigits() throws {
        let start = remaining.startIndex
        remaining = remaining.drop(while: Self.isDecimalDigit)
        guard remaining.startIndex != start else { throw ParseError.invalidExpression }
    }

    private static func isDecimalDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    private mutating func consume(_ character: Character) -> Bool {
        remaining = remaining.drop(while: \.isWhitespace)
        guard remaining.first == character else { return false }
        remaining.removeFirst()
        return true
    }
}

private enum MathFunction: Sendable {
    case unary(@Sendable (Double) -> Double)
    case binary(String, @Sendable (Double, Double) -> Double)
    case variadic(@Sendable ([Double]) -> Double)

    static let available: [Substring: Self] = [
        "abs": .unary(abs),
        "acos": .unary(acos),
        "asin": .unary(asin),
        "atan": .unary(atan),
        "atan2": .binary("y, x", atan2),
        "cbrt": .unary(cbrt),
        "ceil": .unary(ceil),
        "cos": .unary(cos),
        "exp": .unary(exp),
        "floor": .unary(floor),
        "hypot": .binary("x, y", hypot),
        "ln": .unary(log),
        "log": .binary("x, base") { value, base in
            guard base.isFinite, base > 0, base != 1 else { return .nan }
            return log(value) / log(base)
        },
        "max": .variadic { $0.dropFirst().reduce($0[0], max) },
        "min": .variadic { $0.dropFirst().reduce($0[0], min) },
        "mod": .binary("x, y") { $0.truncatingRemainder(dividingBy: $1) },
        "pow": .binary("x, exponent", pow),
        "round": .unary(round),
        "sin": .unary(sin),
        "sqrt": .unary(sqrt),
        "tan": .unary(tan),
        "trunc": .unary(trunc)
    ]

    var parameters: String {
        switch self {
        case .unary: "x"
        case let .binary(parameters, _): parameters
        case .variadic: "x, y, …"
        }
    }

    func evaluate(_ arguments: [Double]) -> Double? {
        switch (self, arguments.count) {
        case let (.unary(function), 1): function(arguments[0])
        case let (.binary(_, function), 2): function(arguments[0], arguments[1])
        case let (.variadic(function), 2...): function(arguments)
        default: nil
        }
    }
}
