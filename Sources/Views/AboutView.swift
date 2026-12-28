import SwiftUI

/// Version, data sources and contact. Opened from the logo on Bugün.
struct AboutView: View {
    private struct Source: Identifiable {
        let title: String
        let name: String
        let symbol: String
        let url: String
        var id: String { title }
    }

    /// Keep in step with the table in README.md.
    private static let sources: [Source] = [
        .init(title: "Hava, yağış ve deniz", name: "Open-Meteo", symbol: "cloud.sun.fill", url: "https://open-meteo.com"),
        .init(title: "Haberler ve duyurular", name: "Ünye Belediyesi", symbol: "newspaper.fill", url: "https://www.unye.bel.tr"),
        .init(title: "Nöbetçi eczane", name: "Ordu Eczacı Odası", symbol: "cross.case.fill", url: "https://ordu.eczanesistemi.net/list/718"),
        .init(title: "Elektrik kesintileri", name: "YEDAŞ", symbol: "bolt.slash.fill", url: "https://www.yesilirmakedas.com/planli-kesinti"),
        .init(title: "Su kesintileri", name: "OSKİ", symbol: "drop.fill", url: "https://oski.gov.tr/sukesintileri/"),
        .init(title: "Namaz vakitleri", name: "Diyanet vakitleri, ezanvakti.emushaf.net", symbol: "moon.stars.fill", url: "https://ezanvakti.emushaf.net/vakitler/9783"),
        .init(title: "Döviz ve altın", name: "Trunçgil Finans", symbol: "turkishlirasign.circle.fill", url: "https://finans.truncgil.com"),
        .init(title: "Fındık fiyatı", name: "Ordu Ticaret Borsası", symbol: "leaf.fill", url: "https://www.ordutb.org.tr/"),
        .init(title: "Haritadaki yerler", name: "© OpenStreetMap katkıcıları, ODbL", symbol: "map.fill", url: "https://www.openstreetmap.org/copyright"),
    ]

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "Sürüm \(v) (\(build))"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 6) {
                    Image("Logo").resizable().frame(width: 112, height: 112)
                        .clipShape(.rect(cornerRadius: 26))
                        .accessibilityHidden(true)
                    Text("Oney").font(.title.bold()).foregroundStyle(Theme.hazel)
                    Text("Ünye'nin cebindeki hali").font(.subheadline)
                    Text(version).font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .listRowBackground(Color.clear)
            }

            Section {
                ForEach(Self.sources) { s in
                    link(s.title, detail: s.name, symbol: s.symbol, url: s.url)
                }
            } header: { Text("Veri kaynakları") } footer: {
                Text("Oney resmi bir uygulama değildir. Bilgiler kurumların herkese açık sayfalarından doğrudan telefonuna gelir, hatalı ya da eksik olabilir.")
            }

            Section {
                link("Hata bildir ya da öneri gönder", detail: "GitHub hesabı gerekir", symbol: "exclamationmark.bubble.fill",
                     url: "https://github.com/enderahmetyurt/oney/issues")
                link("Kaynak kodu", detail: "GitHub, MIT lisansı", symbol: "chevron.left.forwardslash.chevron.right",
                     url: "https://github.com/enderahmetyurt/oney")
            } header: { Text("İletişim") } footer: {
                Text("Ender Ahmet Yurt tarafından Ünye için yapıldı.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Hakkında")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func link(_ title: String, detail: String, symbol: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).foregroundStyle(Color.primary)
                        Text(detail).font(.footnote).foregroundStyle(Color.secondary)
                    }
                } icon: { Image(systemName: symbol) }
                Spacer()
                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .listRowBackground(Theme.card)
    }
}
