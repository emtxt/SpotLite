import Foundation

package enum Conversion: Equatable {
    case awaitingConversion
    case result(String)
    case invalidConversion
    case incompatibleUnits
    case nonFiniteResult
    case currency(CurrencyConversion)

    private static let units: [String: Dimension] = [
        "c": UnitTemperature.celsius, "°c": UnitTemperature.celsius,
        "f": UnitTemperature.fahrenheit, "°f": UnitTemperature.fahrenheit,
        "k": UnitTemperature.kelvin,
        "mm": UnitLength.millimeters, "cm": UnitLength.centimeters, "m": UnitLength.meters,
        "km": UnitLength.kilometers, "in": UnitLength.inches, "ft": UnitLength.feet,
        "yd": UnitLength.yards, "mi": UnitLength.miles,
        "mg": UnitMass.milligrams, "g": UnitMass.grams, "kg": UnitMass.kilograms,
        "oz": UnitMass.ounces, "lb": UnitMass.pounds, "lbs": UnitMass.pounds
    ]

    package static func evaluate(query: String) -> Self? {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.first == "~" else { return nil }
        let conversion = query.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "−", with: "-")
        guard !conversion.isEmpty else { return .awaitingConversion }

        let syntax = #/([-+]?(?:[0-9]+(?:[.,][0-9]+)?|[.,][0-9]+)(?:e[-+]?[0-9]+)?)\s*([a-z°]+)\s+to\s+([a-z°]+)/#
        guard let match = conversion.wholeMatch(of: syntax) else { return .invalidConversion }
        let amount = match.1.replacingOccurrences(of: ",", with: ".")
        let base = String(match.2)
        let quote = String(match.3)
        if let currency = CurrencyConversion(amount: amount, base: base, quote: quote) {
            return .currency(currency)
        }
        guard let value = Double(amount), let source = units[base], let destination = units[quote] else {
            return .invalidConversion
        }
        guard type(of: source) == type(of: destination) else { return .incompatibleUnits }
        guard value.isFinite else { return .nonFiniteResult }

        let isTemperature = source is UnitTemperature
        let converted = if isTemperature {
            Measurement(value: value, unit: source).converted(to: destination).value
        } else {
            // Convert the scale first so a large value can stay finite without passing through a base unit.
            value * Measurement(value: 1, unit: source).converted(to: destination).value
        }
        guard converted.isFinite else { return .nonFiniteResult }

        // Foundation's offset coefficients can leave a tiny residue at zero, such as 32 °F to °C.
        let isTemperatureZero = isTemperature && abs(converted) < abs(value) * 1e-12
        let number = converted == 0 || isTemperatureZero ? 0 : converted
        let formatted = String(format: "%.9g", locale: Locale(identifier: "en_US_POSIX"), number)
        return .result("\(formatted) \(destination.symbol)")
    }
}
