import CoreLocation
import Foundation

struct DutyPharmacy: Identifiable, Hashable, Sendable {
    var id: String { name + phone }
    let name: String
    /// e.g. "Gündüz-Gece", "Gece"
    let shift: String?
    let address: String
    /// Landmark directions, e.g. "Hükümet Caddesi Pera Pastanesi karşısı"
    let note: String?
    let phone: String
    let latitude: Double?
    let longitude: Double?

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return .init(latitude: latitude, longitude: longitude)
    }

    var phoneURL: URL? {
        URL(string: "tel:" + phone.filter { $0.isNumber || $0 == "+" })
    }
}

/// On-duty pharmacies in Ünye, from the Ordu Chamber of Pharmacists' duty system
/// (the same list ordueczaciodasi.org.tr embeds).
enum PharmacyService {
    static let source = URL(string: "https://ordu.eczanesistemi.net/list/718")!
    static let sourceName = "Ordu Eczacı Odası"

    static func onDuty() async throws -> [DutyPharmacy] {
        var request = URLRequest(url: source)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await HTTP.session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        guard let html = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
        return parse(html)
    }

    static func parse(_ html: String) -> [DutyPharmacy] {
        // Each pharmacy is one bordered <div> holding a maps link, an address <p> and a note/phone <p>.
        let blocks = html.components(separatedBy: "border-bottom").dropFirst()
        return blocks.compactMap { block in
            guard let title = first(#"<a[^>]*maps[^>]*>(.*?)</a>"#, in: block)?.plainText, !title.isEmpty else {
                return nil
            }
            var shift: String?
            var name = title
            if let colon = title.range(of: ":") {
                shift = title[..<colon.lowerBound].trimmingCharacters(in: .whitespaces)
                name = title[colon.upperBound...].trimmingCharacters(in: .whitespaces)
            }

            var lat: Double?, lon: Double?
            if let q = first(#"maps\.google\.com/\?q=([-0-9.]+,[-0-9.]+)"#, in: block) {
                let parts = q.split(separator: ",")
                lat = Double(parts[0]); lon = Double(parts[1])
            }

            let paragraphs = all(#"<p>(.*?)</p>"#, in: block)
            let address = paragraphs.first?.plainText ?? ""
            let phone = first(#"href="tel:([^"]+)""#, in: block) ?? ""
            var note: String?
            if paragraphs.count > 1, let paren = first(#"\(\s*(.*?)\s*\)"#, in: paragraphs[1].plainText) {
                note = paren.isEmpty ? nil : paren
            }

            return DutyPharmacy(
                name: name.capitalizedTurkishIfShouting,
                shift: shift?.capitalizedTurkishIfShouting,
                address: address,
                note: note,
                phone: phone,
                latitude: lat, longitude: lon
            )
        }
    }

    private static func first(_ pattern: String, in s: String) -> String? {
        all(pattern, in: s).first
    }

    private static func all(_ pattern: String, in s: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap {
            $0.numberOfRanges > 1 ? ns.substring(with: $0.range(at: 1)) : nil
        }
    }
}
