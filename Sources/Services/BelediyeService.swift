import Foundation

/// A post from unye.bel.tr's WordPress REST API (news, announcements, events, city guide).
struct WPPost: Decodable, Identifiable, Hashable, Sendable {
    struct Rendered: Decodable, Hashable, Sendable { let rendered: String }
    struct Embedded: Decodable, Hashable, Sendable {
        struct Media: Decodable, Hashable, Sendable {
            struct Details: Decodable, Hashable, Sendable {
                struct Size: Decodable, Hashable, Sendable { let source_url: String }
                let sizes: [String: Size]?
            }
            let source_url: String?
            let media_details: Details?
        }
        let featuredmedia: [Media]?
        enum CodingKeys: String, CodingKey { case featuredmedia = "wp:featuredmedia" }
    }

    let id: Int
    let date: String
    let link: String
    let title: Rendered
    let excerpt: Rendered?
    let content: Rendered?
    let _embedded: Embedded?

    var titleText: String { title.rendered.plainText }
    var excerptText: String { (excerpt?.rendered ?? "").plainText }
    var bodyText: String { (content?.rendered ?? "").plainText }
    var url: URL? { URL(string: link) }

    var publishedAt: Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Istanbul")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: date)
    }

    func imageURL(size: String = "medium_large") -> URL? {
        guard let media = _embedded?.featuredmedia?.first else { return nil }
        let sized = media.media_details?.sizes?[size]?.source_url
            ?? media.media_details?.sizes?["large"]?.source_url
            ?? media.source_url
        return sized.flatMap(URL.init(string:))
    }

    static func == (a: WPPost, b: WPPost) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Feed: String, CaseIterable, Identifiable, Sendable {
    case haberler, duyurular, vefat, etkinlikler, meclis

    var id: String { rawValue }

    var title: String {
        switch self {
        case .haberler: "Haberler"
        case .duyurular: "Duyurular"
        case .vefat: "Vefat"
        case .etkinlikler: "Etkinlikler"
        case .meclis: "Meclis"
        }
    }

    /// REST path and taxonomy filter on unye.bel.tr.
    fileprivate var query: (path: String, filter: (String, String)?) {
        switch self {
        case .haberler: ("posts", nil)
        case .duyurular: ("duyuru", ("duyurular", "15"))
        case .vefat: ("duyuru", ("duyurular", "71"))
        case .etkinlikler: ("etkinlik", nil)
        case .meclis: ("duyuru", ("duyurular", "54,55"))
        }
    }
}

/// City guide categories ("sehrimiz" taxonomy) worth showing in Keşfet.
enum GuideCategory: Int, CaseIterable, Identifiable, Sendable {
    case gezilecek = 59, tarihi = 25, plajlar = 38, mesire = 60, rotalar = 31, yoresel = 58, hakkinda = 27

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .gezilecek: "Gezilecek Yerler"
        case .tarihi: "Tarihi Mekanlar"
        case .plajlar: "Plajlar"
        case .mesire: "Mesire Alanları"
        case .rotalar: "Gezi Rotaları"
        case .yoresel: "Yöresel Ürünler"
        case .hakkinda: "Ünye Hakkında"
        }
    }

    var symbol: String {
        switch self {
        case .gezilecek: "binoculars.fill"
        case .tarihi: "building.columns.fill"
        case .plajlar: "beach.umbrella.fill"
        case .mesire: "tree.fill"
        case .rotalar: "map.fill"
        case .yoresel: "basket.fill"
        case .hakkinda: "info.circle.fill"
        }
    }
}

enum BelediyeService {
    private static let base = "https://www.unye.bel.tr/wp-json/wp/v2/"

    /// The site sends `max-age=31536000`, so feeds skip the local cache unless `fresh` is false
    /// (used to show the last saved response when the site can't be reached).
    static func posts(_ feed: Feed, page: Int = 1, perPage: Int = 20, fresh: Bool = true) async throws -> [WPPost] {
        let q = feed.query
        var items: [URLQueryItem] = [
            .init(name: "per_page", value: "\(perPage)"),
            .init(name: "page", value: "\(page)"),
            .init(name: "_embed", value: "wp:featuredmedia"),
            .init(name: "_fields", value: "id,date,link,title,excerpt,content,_links,_embedded"),
        ]
        if let (tax, ids) = q.filter { items.append(.init(name: tax, value: ids)) }
        return try await fetch(path: q.path, items: items, fresh: fresh)
    }

    static func guide(_ category: GuideCategory) async throws -> [WPPost] {
        try await fetch(path: "sehir-rehberi", items: [
            .init(name: "sehrimiz", value: "\(category.rawValue)"),
            .init(name: "per_page", value: "50"),
            .init(name: "_embed", value: "wp:featuredmedia"),
            .init(name: "_fields", value: "id,date,link,title,excerpt,content,_links,_embedded"),
        ], fresh: false)
    }

    private static func fetch(path: String, items: [URLQueryItem], fresh: Bool) async throws -> [WPPost] {
        var c = URLComponents(string: base + path)!
        c.queryItems = items
        return try await HTTP.get([WPPost].self, from: c.url!, fresh: fresh)
    }
}
