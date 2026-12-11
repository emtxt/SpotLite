import Foundation
@testable import SpotLiteCore
import Testing

struct CurrencyRatesTests {
    @Test func fetchesAndCachesOnlyTheRequestedPair() async throws {
        let transport = RateTransport()
        let rates = CurrencyRates { try await transport.respond($0) }
        let conversion = try currencyConversion("~100 usd to EUR")
        let otherAmount = try currencyConversion("~200 usd to eur")
        #expect(conversion.pair == otherAmount.pair)

        async let first = rates.rate(for: conversion.pair)
        async let second = rates.rate(for: otherAmount.pair)
        let (rate, sharedRate) = try await (first, second)
        #expect(rate == sharedRate)
        #expect(try await rates.rate(for: conversion.pair) == rate)
        #expect(rate.date == "2026-07-17")
        #expect(conversion.formatted(using: rate) == "EUR\u{00a0}87.39")
        #expect(otherAmount.formatted(using: rate) == "EUR\u{00a0}174.78")
        #expect(await transport.urls.map(\.absoluteString) == ["https://api.frankfurter.dev/v2/rate/USD/EUR"])
    }

    @Test func expiredRatesAreFetchedAgain() async throws {
        let transport = RateTransport()
        let rates = CurrencyRates(cacheLifetime: .zero) { try await transport.respond($0) }
        let pair = try currencyConversion("~1 usd to eur").pair

        _ = try await rates.rate(for: pair)
        _ = try await rates.rate(for: pair)
        #expect(await transport.urls.count == 2)
    }

    @Test func unsupportedPairsDoNotProduceOrCacheRates() async throws {
        let transport = RateTransport(status: 404)
        let rates = CurrencyRates { try await transport.respond($0) }
        let pair = try currencyConversion("~1 usd to eur").pair

        await #expect(throws: CurrencyRateError.unsupportedPair) { try await rates.rate(for: pair) }
        await #expect(throws: CurrencyRateError.unsupportedPair) { try await rates.rate(for: pair) }
        #expect(await transport.urls.count == 2)
        #expect(Conversion.evaluate(query: "~1 usd to kg") == .invalidConversion)
        #expect(Conversion.evaluate(query: "~1 lbs to oz") == .result("16 oz"))
    }

    private func currencyConversion(_ query: String) throws -> CurrencyConversion {
        let conversion = Conversion.evaluate(query: query)
        guard case let .currency(request) = conversion else { throw TestError.expectedCurrencyConversion }
        return request
    }

    private enum TestError: Error {
        case expectedCurrencyConversion
    }
}

private actor RateTransport {
    private(set) var urls: [URL] = []
    let status: Int

    init(status: Int = 200) {
        self.status = status
    }

    func respond(_ request: URLRequest) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        urls.append(url)
        let data = Data("""
            {"date":"2026-07-17","base":"USD","quote":"EUR","rate":0.8739}
            """.utf8)
        return (data, try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
    }
}
