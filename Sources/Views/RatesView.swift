import SwiftUI

/// Dollar, euro and gram gold on Bugün.
struct RatesCard: View {
    let rates: Rates?
    let failed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Döviz ve altın", systemImage: "turkishlirasign.circle.fill")
                    .font(.headline).foregroundStyle(Theme.hazel)
                Spacer()
                NavigationLink(value: DailyRoute.rates) {
                    Text("Tümü").font(.subheadline.weight(.medium))
                }
            }
            if rates == nil && failed {
                Text("Fiyatlara şu an ulaşılamıyor").font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach([RateKind.dollar, .euro, .gram]) { kind in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title).font(.caption).foregroundStyle(.secondary)
                            if let rate = rates?[kind] {
                                Text(Rate.text(rate.selling)).font(.title3.weight(.semibold).monospacedDigit())
                                ChangeLabel(rate: rate)
                            } else {
                                Text(rates == nil ? "00,00" : "–").font(.title3.weight(.semibold))
                                    .redacted(reason: rates == nil ? .placeholder : [])
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                if let rates {
                    Text("Satış fiyatı, TL · \(rates.updatedText)").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }
}

private struct ChangeLabel: View {
    let rate: Rate

    var body: some View {
        let up = rate.change > 0, flat = rate.change == 0
        HStack(spacing: 3) {
            Image(systemName: flat ? "minus" : up ? "arrow.up" : "arrow.down").imageScale(.small)
            Text(rate.changeText).monospacedDigit()
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(flat ? Color.secondary : up ? Theme.pine : pharmacyRed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(flat ? "Değişmedi" : "\(rate.changeText) \(up ? "arttı" : "azaldı")")
    }
}

struct RatesView: View {
    @State private var rates: Rates? = RatesService.cached
    @State private var failed = false

    var body: some View {
        List {
            if let rates {
                section("Döviz", RateKind.currencies, rates)
                section("Altın", RateKind.gold, rates)
                Section {} footer: {
                    Text("Fiyatlar TL, son güncelleme \(rates.updatedText). Kaynak: \(RatesService.sourceName), serbest piyasa. Bilgi amaçlıdır; banka ve kuyumcu fiyatları farklı olabilir.")
                }
            } else if failed {
                ContentUnavailableView("Fiyatlar alınamadı", systemImage: "wifi.slash",
                                       description: Text("Aşağı çekip tekrar dene."))
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Döviz ve altın")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(force: true) }
        .task { await load(force: false) }
    }

    private func section(_ title: String, _ kinds: [RateKind], _ rates: Rates) -> some View {
        Section(title) {
            ForEach(kinds.compactMap { rates[$0] }, id: \.kind) { r in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.kind.title)
                        ChangeLabel(rate: r)
                    }
                    Spacer()
                    price("Alış", r.buying)
                    price("Satış", r.selling)
                }
                .listRowBackground(Theme.card)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func price(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(Rate.text(value)).font(.body.weight(.semibold).monospacedDigit())
        }
        .frame(minWidth: 76, alignment: .trailing)
    }

    private func load(force: Bool) async {
        let r = await RatesService.rates(force: force)
        guard !Task.isCancelled else { return }
        rates = r ?? rates
        failed = rates == nil
    }
}
