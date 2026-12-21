import Foundation

/// The six daily times as the Diyanet publishes them for the Ünye district.
struct PrayerDay: Codable, Hashable, Sendable {
    /// Midnight, Istanbul time.
    let date: Date
    let hijri: String
    let times: [Prayer: Date]

    func time(_ p: Prayer) -> Date? { times[p] }
}

enum Prayer: String, Codable, CaseIterable, Identifiable, Sendable, CodingKeyRepresentable {
    case imsak, gunes, ogle, ikindi, aksam, yatsi
    var id: String { rawValue }

    var title: String {
        switch self {
        case .imsak: "İmsak"
        case .gunes: "Güneş"
        case .ogle: "Öğle"
        case .ikindi: "İkindi"
        case .aksam: "Akşam"
        case .yatsi: "Yatsı"
        }
    }

    var symbol: String {
        switch self {
        case .imsak: "moon.haze.fill"
        case .gunes: "sunrise.fill"
        case .ogle: "sun.max.fill"
        case .ikindi: "sun.min.fill"
        case .aksam: "sunset.fill"
        case .yatsi: "moon.stars.fill"
        }
    }

    /// Güneş is sunrise, not a call to prayer.
    var hasEzan: Bool { self != .gunes }
}

/// Monthly times from ezanvakti.emushaf.net, which republishes the Diyanet's
/// namazvakti.diyanet.gov.tr tables. One request gives about 30 days, so it is cached
/// and fetched again only when fewer than 7 days are left.
enum PrayerService {
    static let districtID = "9783" // ÜNYE, ORDU
    static let source = URL(string: "https://ezanvakti.emushaf.net/vakitler/\(districtID)")!
    static let sourceName = "Diyanet İşleri Başkanlığı"
    private static let cacheKey = "prayer.cache.v1"

    private struct Row: Decodable {
        let MiladiTarihKisa: String
        let HicriTarihUzun: String
        let Imsak: String, Gunes: String, Ogle: String, Ikindi: String, Aksam: String, Yatsi: String
    }

    static var cached: [PrayerDay] {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let days = try? JSONDecoder().decode([PrayerDay].self, from: data) else { return [] }
        return days
    }

    /// Today onward. Uses the cache while it still covers a week.
    static func days() async -> [PrayerDay] {
        let today = Calendar.istanbul.startOfDay(for: .now)
        let cache = cached.filter { $0.date >= today }
        let weekAhead = Calendar.istanbul.date(byAdding: .day, value: 7, to: today)!
        if let last = cache.last, last.date >= weekAhead { return cache }
        guard let fresh = try? await fetch() else { return cache }
        if let data = try? JSONEncoder().encode(fresh) { UserDefaults.standard.set(data, forKey: cacheKey) }
        return fresh.filter { $0.date >= today }
    }

    static func fetch() async throws -> [PrayerDay] {
        let rows = try await HTTP.get([Row].self, from: source, fresh: true)
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = .istanbul
        day.dateFormat = "dd.MM.yyyy HH:mm"
        return rows.compactMap { r in
            func at(_ hm: String) -> Date? { day.date(from: "\(r.MiladiTarihKisa) \(hm)") }
            guard let midnight = at("00:00") else { return nil }
            let pairs: [(Prayer, String)] = [(.imsak, r.Imsak), (.gunes, r.Gunes), (.ogle, r.Ogle),
                                             (.ikindi, r.Ikindi), (.aksam, r.Aksam), (.yatsi, r.Yatsi)]
            var times: [Prayer: Date] = [:]
            for (p, hm) in pairs { times[p] = at(hm) }
            guard times.count == 6 else { return nil }
            return PrayerDay(date: midnight, hijri: r.HicriTarihUzun, times: times)
        }
        .sorted { $0.date < $1.date }
    }

    /// The next time still ahead, e.g. (.aksam, 17:12).
    static func next(in days: [PrayerDay], after now: Date = .now) -> (Prayer, Date)? {
        for d in days {
            for p in Prayer.allCases {
                if let t = d.time(p), t > now { return (p, t) }
            }
        }
        return nil
    }
}
