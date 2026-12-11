@testable import SpotLiteCore
import Testing

struct UnitConversionTests {
    @Test(arguments: [
        ("~72 f to c", "22.2222222 °C"),
        ("~32 °F to °C", "0 °C"),
        (" ~−40°C TO F ", "-40 °F"),
        ("~0 c to k", "273.15 K"),
        ("~1 m to cm", "100 cm"),
        ("~5,5 km to m", "5500 m"),
        ("~1e-12 m to mm", "1E-09 mm"),
        ("~1e308 km to mi", "6.21371192E+307 mi"),
        ("~2.5 kg to g", "2500 g"),
        ("~16 oz to lbs", "1 lb")
    ])
    func convertsSupportedUnits(query: String, result: String) {
        #expect(Conversion.evaluate(query: query) == .result(result))
    }

    @Test func reportsUnfinishedOrInvalidConversions() {
        #expect(Conversion.evaluate(query: "Calculator") == nil)
        #expect(Conversion.evaluate(query: "~ ") == .awaitingConversion)
        #expect(Conversion.evaluate(query: "~1 km") == .invalidConversion)
        #expect(Conversion.evaluate(query: "~1 km to furlong") == .invalidConversion)
        #expect(Conversion.evaluate(query: "~1 m to kg") == .incompatibleUnits)
        #expect(Conversion.evaluate(query: "~1e309 m to mm") == .nonFiniteResult)
        #expect(Conversion.evaluate(query: "~1e308 m to mm") == .nonFiniteResult)
    }
}
