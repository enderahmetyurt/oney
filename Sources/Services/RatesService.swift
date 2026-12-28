import Foundation

/// The currencies and gold coins Oney shows; raw values are the API's symbols.
enum RateKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case dollar = "USD", euro = "EUR"
    case gram = "GRA", quarter = "CEYREKALTIN", half = "YARIMALTIN", full = "TAMALTIN", republic = "CUMHURIYETALTINI"

    static let currencies: [RateKind] = [.dollar, .euro]
    static let gold: [RateKind] = [.gram, .quarter, .half, .full, .republic]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dollar: "Dolar"
        case .euro: "Euro"
        case .gram: "Gram altın"
        case .quarter: "Çeyrek altın"
        case .half: "Yarım altın"
        case .full: "Tam altın"
        case .republic: "Cumhuriyet altını"
        }
    }
}

struct Rate: Codable, Sendable {
    let kind: RateKind
    let buying: Double
    let selling: Double
    let change: Double // percent, today

    /// Kuruş matter for currencies, not for gold in the thousands.
    static func text(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 1000 ? 2 : 0)).locale(.tr))
    }

    var changeText: String { "%" + abs(change).formatted(.number.precision(.fractionLength(2)).locale(.tr)) }
}

struct Rates: Codable, Sendable {
    let rates: [Rate]
    let updatedAt: Date
    let fetchedAt: Date

    subscript(kind: RateKind) -> Rate? { rates.first { $0.kind == kind } }

    var updatedText: String {
        Calendar.istanbul.isDateInToday(updatedAt)
            ? Outage.hm.string(from: updatedAt)
            : updatedAt.formatted(.dateTime.day().month(.wide).hour().minute().locale(.tr))
    }
}

/// Free-market rates from Trunçgil Finans: free, no key. Use the documented v1 address;
/// the older /v4/today.json often returns truncated JSON.
enum RatesService {
    static let sourceName = "Trunçgil Finans"
    private static let source = URL(string: "https://finans.truncgil.com/api/v1/rates")!
    private static let cacheKey = "rates.cache.v1"

    private struct Response: Decodable {
        struct Meta: Decodable { let updated_at: String }
        struct Row: Decodable { let buying: Double?; let selling: Double?; let change: Double? }
        let meta: Meta
        let data: [String: Row]
    }

    static var cached: Rates? {
        UserDefaults.standard.data(forKey: cacheKey).flatMap { try? JSONDecoder().decode(Rates.self, from: $0) }
    }

    /// Asks the source at most once an hour unless forced.
    static func rates(force: Bool = false) async -> Rates? {
        if !force, let c = cached, Date.now.timeIntervalSince(c.fetchedAt) < 3600 { return c }
        guard let fresh = try? await fetch() else { return cached }
        if let data = try? JSONEncoder().encode(fresh) { UserDefaults.standard.set(data, forKey: cacheKey) }
        return fresh
    }

    private static func fetch() async throws -> Rates {
        let r = try await HTTP.get(Response.self, from: source, fresh: true)
        let rates = RateKind.allCases.compactMap { kind -> Rate? in
            // The API sends 0 or null for prices it doesn't have.
            guard let row = r.data[kind.rawValue], let b = row.buying, let s = row.selling, b > 0, s > 0 else { return nil }
            return Rate(kind: kind, buying: b, selling: s, change: row.change ?? 0)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Istanbul")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard !rates.isEmpty, let updated = f.date(from: r.meta.updated_at) else { throw URLError(.cannotParseResponse) }
        return Rates(rates: rates, updatedAt: updated, fetchedAt: .now)
    }
}
