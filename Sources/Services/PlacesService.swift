import CoreLocation
import Foundation

enum PlaceKind: String, CaseIterable, Identifiable, Sendable {
    case dutyPharmacy, beach, park, playground, toilets, pharmacy, parking, fuel, sight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dutyPharmacy: "Nöbetçi eczane"
        case .beach: "Plaj"
        case .park: "Park"
        case .playground: "Oyun parkı"
        case .toilets: "WC"
        case .pharmacy: "Eczane"
        case .parking: "Otopark"
        case .fuel: "Akaryakıt"
        case .sight: "Görülecek"
        }
    }

    var symbol: String {
        switch self {
        case .dutyPharmacy: "cross.case.fill"
        case .beach: "beach.umbrella.fill"
        case .park: "tree.fill"
        case .playground: "figure.and.child.holdinghands"
        case .toilets: "toilet.fill"
        case .pharmacy: "cross.case.fill"
        case .parking: "parkingsign"
        case .fuel: "fuelpump.fill"
        case .sight: "star.fill"
        }
    }
}

struct Place: Identifiable, Hashable, Sendable {
    let id: String
    let kind: PlaceKind
    let name: String?
    let latitude: Double
    let longitude: Double
    let detail: String?
    var phone: String? = nil

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var displayName: String { name ?? kind.title }
}

/// Places around Ünye from OpenStreetMap (Overpass API).
enum PlacesService {
    private struct Response: Decodable {
        struct Element: Decodable {
            struct Center: Decodable { let lat: Double; let lon: Double }
            let type: String
            let id: Int
            let lat: Double?
            let lon: Double?
            let center: Center?
            let tags: [String: String]?
        }
        let elements: [Element]
    }

    /// Bundled snapshot; refresh with scripts/update_places.sh.
    /// (Live Overpass queries take 40+ s, too slow for the app.)
    static func places() async throws -> [Place] {
        guard let url = Bundle.main.url(forResource: "places", withExtension: "json") else { return [] }
        let r = try JSONDecoder().decode(Response.self, from: Data(contentsOf: url))
        return r.elements.compactMap { e in
            guard let tags = e.tags, let lat = e.lat ?? e.center?.lat, let lon = e.lon ?? e.center?.lon,
                  let kind = kind(for: tags) else { return nil }
            // Unnamed car parks along the road are noise; keep only named ones.
            if kind == .parking, tags["name"] == nil { return nil }
            return Place(id: "\(e.type)/\(e.id)", kind: kind, name: tags["name:tr"] ?? tags["name"],
                         latitude: lat, longitude: lon,
                         detail: tags["opening_hours"] ?? tags["brand"] ?? tags["operator"])
        }
    }

    private static func kind(for tags: [String: String]) -> PlaceKind? {
        if tags["natural"] == "beach" { return .beach }
        if let a = tags["amenity"] {
            switch a {
            case "toilets": return .toilets
            case "pharmacy": return .pharmacy
            case "parking": return .parking
            case "fuel": return .fuel
            default: break
            }
        }
        if tags["leisure"] == "playground" { return .playground }
        if tags["leisure"] == "park" { return .park }
        if tags["tourism"] != nil || tags["historic"] != nil { return tags["name"] == nil ? nil : .sight }
        return nil
    }
}
