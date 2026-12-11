import Foundation

package struct CurrencyPair: Equatable, Hashable, Sendable {
    package let base: String
    package let quote: String

    fileprivate init(base: String, quote: String) {
        self.base = base
        self.quote = quote
    }
}

package struct CurrencyConversion: Equatable, Sendable {
    private static let locale = Locale(identifier: "en_US_POSIX")

    package let pair: CurrencyPair
    private let amount: Decimal

    init?(amount: String, base: String, quote: String) {
        let base = base.uppercased()
        let quote = quote.uppercased()
        guard Locale.Currency(base).isISOCurrency, Locale.Currency(quote).isISOCurrency,
              let amount = Decimal(string: amount, locale: Self.locale), !amount.isNaN else { return nil }
        pair = CurrencyPair(base: base, quote: quote)
        self.amount = amount
    }

    package func formatted(using rate: CurrencyRate) -> String? {
        let converted = amount * rate.rate
        guard !converted.isNaN else { return nil }
        return converted.formatted(
            .currency(code: pair.quote).presentation(.isoCode).locale(Self.locale)
        )
    }
}

package struct CurrencyRate: Decodable, Equatable, Sendable {
    let base: String
    let quote: String
    let rate: Decimal
    package let date: String
}

package enum CurrencyRateError: Error, Equatable {
    case unsupportedPair
    case unavailable
}

package actor CurrencyRates {
    package typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let session = URLSession(configuration: .ephemeral)
    private let transport: Transport
    private let clock = ContinuousClock()
    private let cacheLifetime: Duration
    private var cache: [CurrencyPair: (rate: CurrencyRate, expires: ContinuousClock.Instant)] = [:]
    private var pending: [CurrencyPair: Task<CurrencyRate, Error>] = [:]

    package init(
        cacheLifetime: Duration = .seconds(3600),
        transport: Transport? = nil
    ) {
        self.cacheLifetime = cacheLifetime
        self.transport = transport ?? { try await Self.session.data(for: $0) }
    }

    package func rate(for pair: CurrencyPair) async throws -> CurrencyRate {
        try Task.checkCancellation()
        if let cached = cache[pair], cached.expires > clock.now { return cached.rate }
        if let task = pending[pair] { return try await task.value }

        // Keep one request alive while the launcher swaps tasks for edits to the amount.
        let task = Task { [transport] in try await Self.fetch(pair, using: transport) }
        pending[pair] = task
        defer { pending[pair] = nil }
        let rate = try await task.value
        cache[pair] = (rate, clock.now.advanced(by: cacheLifetime))
        return rate
    }

    private static func fetch(_ pair: CurrencyPair, using transport: Transport) async throws -> CurrencyRate {
        let endpoint = URL(string: "https://api.frankfurter.dev/v2/rate")!
        let url = endpoint.appending(path: pair.base).appending(path: pair.quote)
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        let (data, response) = try await transport(request)
        guard let response = response as? HTTPURLResponse else { throw CurrencyRateError.unavailable }
        if response.statusCode == 404 || response.statusCode == 422 { throw CurrencyRateError.unsupportedPair }
        guard response.statusCode == 200 else { throw CurrencyRateError.unavailable }

        let rate = try JSONDecoder().decode(CurrencyRate.self, from: data)
        guard rate.base == pair.base, rate.quote == pair.quote, rate.rate > 0,
              rate.date.wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2}/#) != nil else {
            throw CurrencyRateError.unavailable
        }
        return rate
    }
}
