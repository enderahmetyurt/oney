import CoreLocation
import Foundation

/// Calendar weekday as Turkey counts it (Monday first). Raw value matches `Calendar.weekday` (Sunday = 1).
enum Weekday: Int, Codable, CaseIterable, Identifiable, Sendable {
    case pazartesi = 2, sali = 3, carsamba = 4, persembe = 5, cuma = 6, cumartesi = 7, pazar = 1
    var id: Int { rawValue }

    static var ordered: [Weekday] { [.pazartesi, .sali, .carsamba, .persembe, .cuma, .cumartesi, .pazar] }

    var title: String {
        switch self {
        case .pazartesi: "Pazartesi"
        case .sali: "Salı"
        case .carsamba: "Çarşamba"
        case .persembe: "Perşembe"
        case .cuma: "Cuma"
        case .cumartesi: "Cumartesi"
        case .pazar: "Pazar"
        }
    }

    var short: String { String(title.prefix(3)) }

    static var today: Weekday { Weekday(rawValue: Calendar.istanbul.component(.weekday, from: .now))! }
}

// MARK: - Markets

struct Market: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var days: [Weekday]
    var place: String
    var note: String?
    var latitude: Double?
    var longitude: Double?
    /// Bundled entries carry where the information came from; the user's own entries do not.
    var source: String?
    var sourceURL: URL?
    /// Not open yet (e.g. under construction).
    var upcoming = false

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return .init(latitude: latitude, longitude: longitude)
    }

    var isToday: Bool { !upcoming && days.contains(.today) }
}

enum Markets {
    /// What the municipality has published. Dated: the user can hide or correct these.
    static let bundled: [Market] = [
        Market(id: UUID(uuidString: "6D1E6C1A-0001-4000-8000-000000000001")!,
               name: "Çarşamba Pazarı", days: [.carsamba],
               place: "Irmak Caddesi, Tabakhane Deresi batı yakası (Liseler Mh.)",
               note: "Ünye'nin büyük semt pazarı.",
               latitude: 41.12014, longitude: 37.28093,
               source: "Ünye Belediyesi, Haziran 2020",
               sourceURL: URL(string: "https://www.unye.bel.tr/haberler/guncel-haberler/unye-yeni-pazaryeri-ile-nefes-aldi/")),
        Market(id: UUID(uuidString: "6D1E6C1A-0001-4000-8000-000000000002")!,
               name: "Pazar günü pazarı", days: [.pazar],
               place: "Irmak Caddesi, Çarşamba Pazarı'nın kurulduğu yer",
               note: "Eskiden Fevzi Çakmak Mh.'de kurulurdu; 2020 kararıyla buraya taşındı.",
               latitude: 41.12014, longitude: 37.28093,
               source: "Ünye Kaymakamlığı kararı, Haziran 2020",
               sourceURL: URL(string: "https://www.yeniakit.com.tr/haber/unyede-pazar-yerleri-degisiyor-1274149.html")),
        Market(id: UUID(uuidString: "6D1E6C1A-0001-4000-8000-000000000003")!,
               name: "Atatürk Mahallesi Kapalı Semt Pazarı", days: [],
               place: "Atatürk Mahallesi",
               note: "Yapımı sürüyor; açılınca günlerini buradan ekleyebilirsin.",
               latitude: 41.14019, longitude: 37.2763,
               source: "Ünye Belediyesi, 18 Aralık 2026",
               sourceURL: URL(string: "https://www.unye.bel.tr/haberler/guncel-haberler/ataturk-mahallesi-semt-pazarinda-sona-dogru/"),
               upcoming: true),
    ]
}

// MARK: - Transit

/// A dolmuş / minibus line the user follows, with its departures from one stop.
struct TransitLine: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String              // "Ünye – Fatsa"
    var stop: String              // "Ünye Otogar"
    var times: [String]           // "07:30", sorted
    var days: [Weekday] = Weekday.ordered

    /// Minutes after midnight, sorted.
    var minutes: [Int] {
        times.compactMap { t in
            let p = t.split(separator: ":").compactMap { Int($0) }
            return p.count == 2 && (0..<24).contains(p[0]) && (0..<60).contains(p[1]) ? p[0] * 60 + p[1] : nil
        }.sorted()
    }

    /// Next departure from now, looking up to a week ahead.
    func next(after now: Date = .now) -> Date? {
        let cal = Calendar.istanbul
        let start = cal.startOfDay(for: now)
        for offset in 0..<8 {
            guard let day = cal.date(byAdding: .day, value: offset, to: start),
                  let wd = Weekday(rawValue: cal.component(.weekday, from: day)), days.contains(wd) else { continue }
            for m in minutes {
                let t = day.addingTimeInterval(TimeInterval(m * 60))
                if t > now { return t }
            }
        }
        return nil
    }

    /// Parses "07:30 8.15, 9:00" style input into "HH:mm" strings.
    static func parseTimes(_ text: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"(\d{1,2})[:.](\d{2})"#)
        let found = re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m -> Int? in
            guard let h = Range(m.range(at: 1), in: text).flatMap({ Int(text[$0]) }),
                  let mi = Range(m.range(at: 2), in: text).flatMap({ Int(text[$0]) }),
                  h < 24, mi < 60 else { return nil }
            return h * 60 + mi
        }
        return Array(Set(found)).sorted().map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }
    }
}

/// The user's own lists, on the phone only.
@MainActor
@Observable
final class LocalGuide {
    static let shared = LocalGuide()

    private static let marketsKey = "guide.markets.v1"
    private static let hiddenKey = "guide.markets.hidden.v1"
    private static let linesKey = "guide.lines.v1"

    var myMarkets: [Market] { didSet { save(myMarkets, Self.marketsKey) } }
    /// Bundled markets the user removed or replaced.
    var hiddenBundled: Set<UUID> { didSet { save(Array(hiddenBundled), Self.hiddenKey) } }
    var lines: [TransitLine] { didSet { save(lines, Self.linesKey) } }

    var markets: [Market] {
        Markets.bundled.filter { !hiddenBundled.contains($0.id) } + myMarkets
    }

    var nextDeparture: (TransitLine, Date)? {
        lines.compactMap { l in l.next().map { (l, $0) } }.min { $0.1 < $1.1 }
    }

    private init() {
        myMarkets = Self.load(Self.marketsKey) ?? []
        hiddenBundled = Set(Self.load(Self.hiddenKey) ?? [UUID]())
        lines = Self.load(Self.linesKey) ?? []
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
}
