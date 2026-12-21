import Foundation
import PDFKit

/// One line of the exchange's daily bulletin, e.g. "TOMBUL KABUKLU FINDIK 175,00 200,00 190,35 257.266 Kg".
struct HazelnutPrice: Codable, Hashable, Identifiable, Sendable {
    var id: String { "\(name)/\(low)/\(high)/\(kilograms)" }
    let name: String
    let low: Double
    let high: Double
    let average: Double
    let kilograms: Double

    var isInShellTombul: Bool { name.hasPrefix("TOMBUL KABUKLU") }
}

struct HazelnutBulletin: Codable, Sendable {
    let date: String           // "21 Aralık 2026", as the exchange labels it
    let fetchedAt: Date
    let prices: [HazelnutPrice]
    let pdf: URL

    /// Volume-weighted average of the plain "Tombul kabuklu fındık" lines: the figure people mean by "fındık fiyatı".
    var tombul: (average: Double, low: Double, high: Double, kilograms: Double)? {
        let rows = prices.filter(\.isInShellTombul)
        let kg = rows.map(\.kilograms).reduce(0, +)
        guard kg > 0 else { return nil }
        let avg = rows.map { $0.average * $0.kilograms }.reduce(0, +) / kg
        return (avg, rows.map(\.low).min()!, rows.map(\.high).max()!, kg)
    }
}

/// Ordu Ticaret Borsası publishes a one-page PDF every trading day, linked from its home page
/// (a Google Drive file whose id changes daily). Ünye's own exchange has no daily list.
enum HazelnutService {
    static let home = URL(string: "https://www.ordutb.org.tr/")!
    static let sourceName = "Ordu Ticaret Borsası günlük bülteni"
    private static let cacheKey = "hazelnut.cache.v1"

    static var cached: HazelnutBulletin? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(HazelnutBulletin.self, from: data)
    }

    /// The home page is ~750 KB, so check at most every 3 hours.
    static func bulletin(force: Bool = false) async -> HazelnutBulletin? {
        if !force, let c = cached, Date.now.timeIntervalSince(c.fetchedAt) < 3 * 3600 { return c }
        guard let fresh = try? await fetch() else { return cached }
        if let data = try? JSONEncoder().encode(fresh) { UserDefaults.standard.set(data, forKey: cacheKey) }
        return fresh
    }

    static func fetch() async throws -> HazelnutBulletin {
        var request = URLRequest(url: home)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, _) = try await HTTP.session.data(for: request)
        guard let html = String(data: data, encoding: .utf8),
              let (fileID, label) = dailyLink(in: html) else { throw URLError(.cannotParseResponse) }

        let pdfURL = URL(string: "https://drive.google.com/uc?export=download&id=\(fileID)")!
        let (pdfData, _) = try await HTTP.session.data(from: pdfURL)
        guard let doc = PDFDocument(data: pdfData) else { throw URLError(.cannotDecodeContentData) }
        let prices = parse(layoutText(doc))
        guard !prices.isEmpty else { throw URLError(.cannotParseResponse) }
        return HazelnutBulletin(date: label, fetchedAt: .now, prices: prices,
                                pdf: URL(string: "https://drive.google.com/file/d/\(fileID)/view")!)
    }

    /// The first Drive link after the "Günlük Bülten" menu entry; its text is the date.
    static func dailyLink(in html: String) -> (String, String)? {
        guard let start = html.range(of: "Günlük Bülten") else { return nil }
        let rest = String(html[start.upperBound...].prefix(4000))
        let pattern = #"drive\.google\.com/file/d/([A-Za-z0-9_-]+)[^>]*>\s*(?:<[^>]+>\s*)*([^<]{4,40})"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
              let id = Range(m.range(at: 1), in: rest), let label = Range(m.range(at: 2), in: rest) else { return nil }
        return (String(rest[id]), String(rest[label]).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// PDFKit's `string` returns table cells out of order, so rebuild each visual row:
    /// take every text run with its position, group runs on the same baseline, sort them left to right.
    static func layoutText(_ doc: PDFDocument) -> String {
        var rows: [String] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i),
                  let all = page.selection(for: page.bounds(for: .mediaBox)) else { continue }
            let runs = all.selectionsByLine().compactMap { sel -> (x: CGFloat, y: CGFloat, text: String)? in
                guard let t = sel.string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
                let b = sel.bounds(for: page)
                return (b.minX, b.midY, t)
            }
            var lines: [(y: CGFloat, items: [(x: CGFloat, text: String)])] = []
            for r in runs.sorted(by: { $0.y > $1.y }) {
                if let last = lines.indices.last, abs(lines[last].y - r.y) < 3 {
                    lines[last].items.append((r.x, r.text))
                } else {
                    lines.append((r.y, [(r.x, r.text)]))
                }
            }
            rows += lines.map { $0.items.sorted { $0.x < $1.x }.map(\.text).joined(separator: " ") }
        }
        return rows.joined(separator: "\n")
    }

    /// One row per hazelnut line. Cells within a row can come out of order, so instead of relying on
    /// column order: the largest decimal is the total (Tutar), the other three are low / average / high,
    /// and the quantity is total ÷ average.
    static func parse(_ text: String) -> [HazelnutPrice] {
        let decimal = try! NSRegularExpression(pattern: #"^\d{1,3}(?:\.\d{3})*,\d{2}$"#)
        let saleTypes: Set<String> = ["GTS", "HSM", "HST", "İHRC", "İHRC,", "TS", "KS"]
        func value(_ s: String) -> Double? {
            Double(s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "."))
        }
        return text.split(separator: "\n").compactMap { line -> HazelnutPrice? in
            let row = String(line)
            guard row.contains("FINDIK") || row.contains("FİNDIK") else { return nil }
            let tokens = row.split(separator: " ").map(String.init)
            let decimals = tokens.filter {
                decimal.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil
            }.compactMap(value).sorted()
            guard decimals.count >= 4, let total = decimals.last else { return nil }
            let prices = Array(decimals.dropLast().suffix(3))
            let avg = prices[1]
            guard avg > 0 else { return nil }
            let name = tokens.filter { t in
                t.contains(where: \.isLetter) && t != "Kg" && !saleTypes.contains(t)
                    || (t.contains("-") && t.contains(where: \.isNumber) && !t.contains(","))
            }.joined(separator: " ")
            guard !name.isEmpty else { return nil }
            return HazelnutPrice(name: name, low: prices[0], high: prices[2], average: avg,
                                 kilograms: (total / avg).rounded())
        }
    }
}
