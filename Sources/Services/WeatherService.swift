import Foundation
import SwiftUI

enum Unye {
    static let latitude = 41.1272
    static let longitude = 37.2878
    /// Open sea just off the coast, for marine data.
    static let seaLatitude = 41.16
    static let seaLongitude = 37.29
}

struct Weather: Sendable {
    var temperature: Double
    var feelsLike: Double
    var code: Int
    var windSpeed: Double
    var isDay: Bool
    var todayMax: Double
    var todayMin: Double
    var sunrise: Date?
    var sunset: Date?
    /// Next two hours in 15-minute steps, mm.
    var rainSteps: [(time: Date, mm: Double)]
    var hourly: [(time: Date, temp: Double, code: Int, rainChance: Int)]
}

struct Sea: Sendable {
    var waveHeight: Double
    var waterTemperature: Double?
}

enum WeatherService {
    private struct ForecastResponse: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let apparent_temperature: Double
            let weather_code: Int
            let wind_speed_10m: Double
            let is_day: Int
        }
        struct Minutely: Decodable { let time: [String]; let precipitation: [Double?] }
        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double?]
            let weather_code: [Int?]
            let precipitation_probability: [Int?]
        }
        struct Daily: Decodable {
            let temperature_2m_max: [Double]
            let temperature_2m_min: [Double]
            let sunrise: [String]
            let sunset: [String]
        }
        let current: Current
        let minutely_15: Minutely
        let hourly: Hourly
        let daily: Daily
    }

    private struct MarineResponse: Decodable {
        struct Current: Decodable { let wave_height: Double?; let sea_surface_temperature: Double? }
        let current: Current
    }

    private static let localTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Istanbul")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f
    }()

    static func weather() async throws -> Weather {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: "\(Unye.latitude)"),
            .init(name: "longitude", value: "\(Unye.longitude)"),
            .init(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,is_day"),
            .init(name: "minutely_15", value: "precipitation"),
            .init(name: "forecast_minutely_15", value: "8"),
            .init(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability"),
            .init(name: "forecast_hours", value: "24"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min,sunrise,sunset"),
            .init(name: "forecast_days", value: "1"),
            .init(name: "timezone", value: "Europe/Istanbul"),
        ]
        let r = try await HTTP.get(ForecastResponse.self, from: c.url!, fresh: true)
        let steps = zip(r.minutely_15.time, r.minutely_15.precipitation).compactMap { t, mm -> (Date, Double)? in
            guard let d = localTime.date(from: t) else { return nil }
            return (d, mm ?? 0)
        }
        var hourly: [(Date, Double, Int, Int)] = []
        for i in r.hourly.time.indices {
            guard let d = localTime.date(from: r.hourly.time[i]),
                  let t = r.hourly.temperature_2m[i], let code = r.hourly.weather_code[i] else { continue }
            hourly.append((d, t, code, r.hourly.precipitation_probability[i] ?? 0))
        }
        return Weather(
            temperature: r.current.temperature_2m,
            feelsLike: r.current.apparent_temperature,
            code: r.current.weather_code,
            windSpeed: r.current.wind_speed_10m,
            isDay: r.current.is_day == 1,
            todayMax: r.daily.temperature_2m_max.first ?? r.current.temperature_2m,
            todayMin: r.daily.temperature_2m_min.first ?? r.current.temperature_2m,
            sunrise: r.daily.sunrise.first.flatMap(localTime.date(from:)),
            sunset: r.daily.sunset.first.flatMap(localTime.date(from:)),
            rainSteps: steps,
            hourly: hourly
        )
    }

    static func sea() async throws -> Sea {
        var c = URLComponents(string: "https://marine-api.open-meteo.com/v1/marine")!
        c.queryItems = [
            .init(name: "latitude", value: "\(Unye.seaLatitude)"),
            .init(name: "longitude", value: "\(Unye.seaLongitude)"),
            .init(name: "current", value: "wave_height,sea_surface_temperature"),
        ]
        let r = try await HTTP.get(MarineResponse.self, from: c.url!, fresh: true)
        return Sea(waveHeight: r.current.wave_height ?? 0, waterTemperature: r.current.sea_surface_temperature)
    }
}

enum WeatherCode {
    static func symbol(_ code: Int, isDay: Bool = true) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51, 53, 55, 56, 57: "cloud.drizzle.fill"
        case 61, 63, 66, 80, 81: "cloud.rain.fill"
        case 65, 67, 82: "cloud.heavyrain.fill"
        case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
        case 95, 96, 99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    static func tint(_ code: Int) -> Color {
        switch code {
        case 0, 1, 2: Theme.sunset
        case 51...67, 80...82, 95...99: Theme.shallow
        case 71...77, 85, 86: Theme.shallow
        default: Color(hex: 0x8C8578)
        }
    }

    static func text(_ code: Int) -> String {
        switch code {
        case 0: "Açık"
        case 1: "Az bulutlu"
        case 2: "Parçalı bulutlu"
        case 3: "Kapalı"
        case 45, 48: "Sisli"
        case 51, 53, 55: "Çiseliyor"
        case 56, 57, 66, 67: "Dondurucu yağmur"
        case 61, 80: "Hafif yağmur"
        case 63, 81: "Yağmurlu"
        case 65, 82: "Kuvvetli yağmur"
        case 71, 85: "Hafif kar"
        case 73, 75, 86: "Karlı"
        case 77: "Kar taneleri"
        case 95, 96, 99: "Gök gürültülü"
        default: "—"
        }
    }
}

extension Weather {
    /// One-line answer to "will it rain in the next two hours?"
    var rainHeadline: String {
        let wet = rainSteps.filter { $0.mm >= 0.1 }
        let nowWet = rainSteps.first.map { $0.mm >= 0.1 } ?? false
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.timeZone = TimeZone(identifier: "Europe/Istanbul")
        f.dateFormat = "HH:mm"
        if wet.isEmpty { return "Önümüzdeki 2 saat yağmur yok" }
        if nowWet {
            if let dry = rainSteps.first(where: { $0.mm < 0.1 }) {
                return "Yağmur \(f.string(from: dry.time)) civarı diniyor"
            }
            return "Yağmur en az 2 saat sürecek"
        }
        return "Yağmur \(f.string(from: wet[0].time)) civarı başlıyor"
    }
}

extension Sea {
    var seaState: String {
        switch waveHeight {
        case ..<0.3: "Deniz çarşaf gibi"
        case ..<0.6: "Deniz sakin"
        case ..<1.2: "Hafif dalgalı"
        case ..<2.0: "Dalgalı"
        default: "Deniz çok dalgalı"
        }
    }
}

/// One day of the marine forecast, for the morning sea notification.
struct SeaDay: Sendable {
    let date: Date
    let maxWave: Double
    let waterTemperature: Double?

    var seaState: String { Sea(waveHeight: maxWave, waterTemperature: nil).seaState }
}

extension WeatherService {
    private struct MarineDaily: Decodable {
        struct Daily: Decodable {
            let time: [String]
            let wave_height_max: [Double?]
        }
        struct Hourly: Decodable {
            let time: [String]
            let sea_surface_temperature: [Double?]
        }
        let daily: Daily
        let hourly: Hourly?
    }

    /// Today and the next few days: highest wave and midday water temperature.
    static func seaForecast(days: Int = 4) async throws -> [SeaDay] {
        var c = URLComponents(string: "https://marine-api.open-meteo.com/v1/marine")!
        c.queryItems = [
            .init(name: "latitude", value: "\(Unye.seaLatitude)"),
            .init(name: "longitude", value: "\(Unye.seaLongitude)"),
            .init(name: "daily", value: "wave_height_max"),
            .init(name: "hourly", value: "sea_surface_temperature"),
            .init(name: "forecast_days", value: "\(days)"),
            .init(name: "timezone", value: "Europe/Istanbul"),
        ]
        let r = try await HTTP.get(MarineDaily.self, from: c.url!, fresh: true)
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = TimeZone(identifier: "Europe/Istanbul")
        day.dateFormat = "yyyy-MM-dd"
        return r.daily.time.indices.compactMap { i in
            guard let d = day.date(from: r.daily.time[i]), let wave = r.daily.wave_height_max[i] else { return nil }
            let noon = "\(r.daily.time[i])T12:00"
            let water = r.hourly.flatMap { h in h.time.firstIndex(of: noon).flatMap { h.sea_surface_temperature[$0] } }
            return SeaDay(date: d, maxWave: wave, waterTemperature: water)
        }
    }
}
