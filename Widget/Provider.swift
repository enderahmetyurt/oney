import Foundation
import WidgetKit

/// What the widgets show; small and Codable so the last good copy can be kept.
struct Snapshot: Codable, Sendable {
    struct Now: Codable, Sendable {
        var temperature: Double
        var code: Int
        var isDay: Bool
        var max: Double
        var min: Double
        var rain: String
    }

    struct Pharmacy: Codable, Sendable, Identifiable {
        var id: String
        var name: String
        var shift: String?
        /// Landmark note, or the address when there is none.
        var hint: String
    }

    var weather: Now?
    var waterTemperature: Double?
    var pharmacies: [Pharmacy]?
    var pharmaciesAt: Date?

    /// Yesterday's duty list is worse than none: only trust a recent one.
    var freshPharmacies: [Pharmacy]? {
        guard let pharmacies, let at = pharmaciesAt, Date.now.timeIntervalSince(at) < 3 * 3600 else { return nil }
        return pharmacies
    }

    static let preview = Snapshot(
        weather: Now(temperature: 16, code: 1, isDay: true, max: 17, min: 8, rain: "Önümüzdeki 2 saat yağmur yok"),
        waterTemperature: 13,
        pharmacies: [
            Pharmacy(id: "a", name: "Beşlioğlu Eczanesi", shift: "Gündüz-gece", hint: "Hükümet Caddesi Pera Pastanesi karşısı"),
            Pharmacy(id: "b", name: "Akgül Eczanesi", shift: "Gündüz-gece", hint: "Bayramca Mah. Civelek Market arkası"),
        ],
        pharmaciesAt: .now)
}

struct OneyEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
}

struct OneyProvider: TimelineProvider {
    func placeholder(in context: Context) -> OneyEntry {
        OneyEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (OneyEntry) -> Void) {
        if context.isPreview {
            completion(OneyEntry(date: .now, snapshot: Store.last ?? .preview))
            return
        }
        let done = Unchecked(completion)
        Task { done.value(OneyEntry(date: .now, snapshot: await Store.refresh())) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OneyEntry>) -> Void) {
        let done = Unchecked(completion)
        Task {
            let snapshot = await Store.refresh()
            // Weather moves slowly and the duty list changes once a day: half-hourly is plenty.
            let next = Date.now.addingTimeInterval(30 * 60)
            done.value(Timeline(entries: [OneyEntry(date: .now, snapshot: snapshot)], policy: .after(next)))
        }
    }
}

/// WidgetKit's completion handlers are not marked Sendable; they are safe to call from any thread.
private struct Unchecked<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

enum Store {
    private static let key = "snapshot"

    static var last: Snapshot? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    /// Fetches everything at once; keeps the previous value of whatever fails.
    static func refresh() async -> Snapshot {
        async let w = try? WeatherService.weather()
        async let s = try? WeatherService.sea()
        async let p = try? PharmacyService.onDuty()
        let (weather, sea, pharmacies) = await (w, s, p)

        var snap = last ?? Snapshot()
        if let weather {
            snap.weather = .init(temperature: weather.temperature, code: weather.code, isDay: weather.isDay,
                                 max: weather.todayMax, min: weather.todayMin, rain: weather.rainHeadline)
        }
        if let water = sea?.waterTemperature { snap.waterTemperature = water }
        if let pharmacies {
            snap.pharmacies = pharmacies.map {
                .init(id: $0.id, name: $0.name, shift: $0.shift, hint: $0.note ?? $0.address)
            }
            snap.pharmaciesAt = .now
        }
        if let data = try? JSONEncoder().encode(snap) { UserDefaults.standard.set(data, forKey: key) }
        return snap
    }
}

enum DeepLink {
    static let today = URL(string: "oney://bugun")!
    static let pharmacies = URL(string: "oney://eczane")!

    static func pharmacy(_ id: String) -> URL {
        var c = URLComponents(string: "oney://eczane")!
        c.queryItems = [URLQueryItem(name: "id", value: id)]
        return c.url!
    }
}
