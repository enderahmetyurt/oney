import CoreLocation
import Foundation

/// One planned or announced cut in Ünye: one time window, one or more neighbourhoods.
struct Outage: Identifiable, Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case power, water }

    struct Coord: Codable, Hashable, Sendable {
        let lat: Double
        let lon: Double
        var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    }

    let id: String
    let kind: Kind
    /// e.g. "Bakım Onarım Çalışmaları", "Ana şebeke arızası"
    let reason: String
    let start: Date?
    let end: Date?
    /// Display names, e.g. ["Yunus Emre"]
    let neighbourhoods: [String]
    /// Street / hamlet names as the source lists them.
    let streets: [String]
    /// The affected area, when the source gives one (YEDAŞ does).
    let polygon: [Coord]?
    /// Source text for when dates could not be parsed.
    let rawTime: String?

    var isOver: Bool { end.map { $0 < .now } ?? false }
    var isOngoing: Bool { (start.map { $0 <= .now } ?? false) && !isOver }

    func affects(_ neighbourhood: String) -> Bool {
        let key = Neighbourhoods.key(neighbourhood)
        return neighbourhoods.contains { Neighbourhoods.key($0) == key }
    }

    var center: CLLocationCoordinate2D? {
        guard let polygon, !polygon.isEmpty else { return nil }
        return .init(latitude: polygon.map(\.lat).reduce(0, +) / Double(polygon.count),
                     longitude: polygon.map(\.lon).reduce(0, +) / Double(polygon.count))
    }

    /// "23 Ara Çar 09:00–16:30"
    var whenText: String {
        guard let start else { return rawTime ?? "Saat belirtilmemiş" }
        let day = start.formatted(.dateTime.day().month(.abbreviated).weekday(.abbreviated)
            .locale(Locale(identifier: "tr_TR")))
        let from = Outage.hm.string(from: start)
        guard let end else { return "\(day) \(from)" }
        return "\(day) \(from)–\(Outage.hm.string(from: end))"
    }

    /// "Bugün", "Yarın" or the date, for grouping.
    var dayTitle: String {
        guard let start else { return "Tarihi belirsiz" }
        let cal = Calendar.istanbul
        if isOngoing { return "Şu an" }
        if cal.isDateInToday(start) { return "Bugün" }
        if cal.isDateInTomorrow(start) { return "Yarın" }
        return start.formatted(.dateTime.day().month(.wide).weekday(.wide).locale(Locale(identifier: "tr_TR")))
    }

    static let hm: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = .istanbul
        f.dateFormat = "HH:mm"
        return f
    }()
}

extension TimeZone {
    static let istanbul = TimeZone(identifier: "Europe/Istanbul")!
}

extension Calendar {
    static let istanbul: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .istanbul
        return c
    }()
}

/// Ünye's 85 official neighbourhoods (OpenStreetMap admin_level 8 boundaries).
enum Neighbourhoods {
    struct Item: Codable, Hashable, Identifiable, Sendable {
        var id: String { name }
        let name: String
        let lat: Double
        let lon: Double
    }

    static let all: [Item] = {
        guard let url = Bundle.main.url(forResource: "neighbourhoods", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([Item].self, from: data) else { return [] }
        return items
    }()

    /// Folds case, Turkish letters, spaces and the "Mh." / "Mahallesi" suffix,
    /// so "YUNUS EMRE MH.", "Yunusemre" and "Yunus Emre Mahallesi" all match.
    static func key(_ s: String) -> String {
        var s = s.uppercased(with: Locale(identifier: "tr_TR"))
        s = s.replacingOccurrences(of: #"\s*(MAHALLES[İI]|MAHALES[İI]|MAH\.?|MH\.?)\s*$"#, with: "",
                                   options: .regularExpression)
        let fold: [Character: Character] = ["Ç": "C", "Ğ": "G", "İ": "I", "Ö": "O", "Ş": "S", "Ü": "U", "Â": "A"]
        return String(s.compactMap { c in c == " " || c == "." ? nil : (fold[c] ?? c) })
    }

    /// The pretty name for a source spelling, e.g. "TEKKİRAZ MH." → "Tekkiraz".
    static func displayName(_ raw: String) -> String {
        let k = key(raw)
        if let hit = all.first(where: { key($0.name) == k }) { return hit.name }
        let cleaned = raw.replacingOccurrences(of: #"\s*(MAHALLES[İI]|MH\.?|MAH\.?)\s*$"#, with: "",
                                               options: [.regularExpression, .caseInsensitive])
        return cleaned.lowercased(with: Locale(identifier: "tr_TR")).capitalized(with: Locale(identifier: "tr_TR"))
    }
}

enum OutageService {
    static let powerSource = URL(string: "https://www.yesilirmakedas.com/api/planli-kesinti-harita")!
    static let powerPage = URL(string: "https://www.yesilirmakedas.com/planli-kesinti")!
    static let waterSource = URL(string: "https://oski.gov.tr/sukesintileri/")!

    /// Both sources at once; a failing one does not hide the other.
    static func all() async -> (outages: [Outage], powerOK: Bool, waterOK: Bool) {
        async let p = try? power()
        async let w = try? water()
        let (power, water) = await (p, w)
        let list = ((power ?? []) + (water ?? []))
            .filter { !$0.isOver }
            .sorted { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
        return (list, power != nil, water != nil)
    }

    // MARK: YEDAŞ — planned power cuts

    private struct YedasResponse: Decodable {
        struct Result: Decodable { let data: [Item] }
        struct Item: Decodable {
            struct Address: Decodable {
                let district_name: String?
                let mah_name: String?
                let street: String?
            }
            struct Geo: Decodable {
                struct Geometry: Decodable { let coordinates: [[[Double]]]? }
                let geometry: Geometry?
            }
            let id: String
            let title: String?
            let details: String?
            let address: [Address]
            let geoJson: Geo?
        }
        let result: Result
    }

    static func power() async throws -> [Outage] {
        var request = URLRequest(url: powerSource)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await HTTP.session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        let items = try JSONDecoder().decode(YedasResponse.self, from: data).result.data
        return items.flatMap { item -> [Outage] in
            let ours = item.address.filter { $0.district_name?.uppercased(with: Locale(identifier: "tr_TR")) == "ÜNYE" }
            guard !ours.isEmpty else { return [] }
            let hoods = unique(ours.compactMap(\.mah_name).map(Neighbourhoods.displayName))
            let streets = unique(ours.compactMap(\.street).map(\.capitalizedTurkishIfShouting))
            let ring = item.geoJson?.geometry?.coordinates?.first?.compactMap { p -> Outage.Coord? in
                p.count >= 2 ? .init(lat: p[1], lon: p[0]) : nil
            }
            // One item can list several days; split it into one outage per window.
            let windows = parseWindows(item.details ?? "")
            let reason = item.title ?? "Planlı çalışma"
            if windows.isEmpty {
                return [Outage(id: "power/\(item.id)", kind: .power, reason: reason, start: nil, end: nil,
                               neighbourhoods: hoods, streets: streets, polygon: ring, rawTime: item.details)]
            }
            return windows.enumerated().map { i, w in
                Outage(id: "power/\(item.id)/\(i)", kind: .power, reason: reason, start: w.0, end: w.1,
                       neighbourhoods: hoods, streets: streets, polygon: ring, rawTime: nil)
            }
        }
    }

    /// "Başlangıç Zamanı\n23.12.2026 09:00:00\nBitiş Zamanı\n23.12.2026 16:30:00\n…"
    static func parseWindows(_ details: String) -> [(Date, Date)] {
        let dates = matches(#"\d{1,2}\.\d{1,2}\.\d{4}\s+\d{1,2}:\d{2}(?::\d{2})?"#, in: details).compactMap(parseDate)
        return stride(from: 0, to: dates.count - 1, by: 2).map { (dates[$0], dates[$0 + 1]) }
    }

    // MARK: OSKİ — water cuts

    static func water() async throws -> [Outage] {
        var request = URLRequest(url: waterSource)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        // The page is small; if it has not answered in 10 s it will not, and the power list should not wait.
        request.timeoutInterval = 10
        let (data, response) = try await HTTP.session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        guard let html = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
        return parseWater(html)
    }

    /// The table has four columns: Başlangıç, Bitiş, Nedeni, Etkilenen Yerler.
    /// The page lists all of Ordu, so only rows that mention Ünye are kept.
    static func parseWater(_ html: String) -> [Outage] {
        guard let body = matches(#"<tbody[^>]*>(.*?)</tbody>"#, in: html, group: 1).first else { return [] }
        return matches(#"<tr[^>]*>(.*?)</tr>"#, in: body, group: 1).enumerated().compactMap { i, row in
            let cells = matches(#"<td[^>]*>(.*?)</td>"#, in: row, group: 1).map(\.plainText)
            guard cells.count >= 4 else { return nil }
            let places = cells[3]
            let upper = places.uppercased(with: Locale(identifier: "tr_TR"))
            guard upper.contains("ÜNYE") else { return nil }
            // Neighbourhoods named in the text, matched against the official list.
            // Whole words (or two joined, for "Yunus Emre"), so "Kale" does not match "Kaledere".
            let words = places.split { !$0.isLetter }.map { Neighbourhoods.key(String($0)) }
            let tokens = Set(words + zip(words, words.dropFirst()).map { $0 + $1 })
            let hoods = Neighbourhoods.all.filter { tokens.contains(Neighbourhoods.key($0.name)) }.map(\.name)
            let start = parseDate(cells[0])
            let end = parseDate(cells[1])
            return Outage(id: "water/\(i)/\(cells[0])", kind: .water,
                          reason: cells[2].isEmpty ? "Su kesintisi" : cells[2].capitalizedTurkishIfShouting,
                          start: start, end: end, neighbourhoods: hoods,
                          streets: [places.capitalizedTurkishIfShouting], polygon: nil,
                          rawTime: start == nil ? "\(cells[0]) – \(cells[1])" : nil)
        }
    }

    // MARK: Helpers

    static func parseDate(_ s: String) -> Date? {
        let text = s.trimmingCharacters(in: .whitespacesAndNewlines)
        for format in ["dd.MM.yyyy HH:mm:ss", "dd.MM.yyyy HH:mm", "d.M.yyyy HH:mm:ss", "d.M.yyyy HH:mm",
                       "dd/MM/yyyy HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm"] {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = .istanbul
            f.dateFormat = format
            if let d = f.date(from: text) { return d }
        }
        return nil
    }

    private static func unique(_ list: [String]) -> [String] {
        var seen = Set<String>()
        return list.filter { seen.insert($0).inserted }
    }

    private static func matches(_ pattern: String, in s: String, group: Int = 0) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive])
        else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap {
            $0.numberOfRanges > group ? ns.substring(with: $0.range(at: group)) : nil
        }
    }
}

/// Last good list on the phone, so screens open instantly and the 1.4 MB YEDAŞ file
/// is fetched at most every 30 minutes.
enum OutageStore {
    private static let key = "outages.cache.v1"
    private struct Cache: Codable { let at: Date; let outages: [Outage] }

    static var cached: (at: Date, outages: [Outage])? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let c = try? JSONDecoder().decode(Cache.self, from: data) else { return nil }
        return (c.at, c.outages.filter { !$0.isOver })
    }

    static func save(_ outages: [Outage]) {
        if let data = try? JSONEncoder().encode(Cache(at: .now, outages: outages)) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// Fresh list, or the cache when it is newer than `maxAge`.
    static func load(maxAge: TimeInterval = 30 * 60) async -> [Outage]? {
        if let c = cached, Date.now.timeIntervalSince(c.at) < maxAge { return c.outages }
        let r = await OutageService.all()
        guard r.powerOK || r.waterOK else { return cached?.outages }
        save(r.outages)
        return r.outages
    }
}
