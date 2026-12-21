import MapKit
import SwiftUI

/// Power: amber. Water: shallow-sea blue. Both deep enough for white glyphs in either mode.
let powerFill = Color(hex: 0xC98A12)
let waterFill = Color(hex: 0x2E7FB8)
let powerTint = Color(light: 0xA86F00, dark: 0xF2B84B)
let waterTint = Color(light: 0x23679A, dark: 0x7DB8E8)

extension Outage.Kind {
    var title: String { self == .power ? "Elektrik" : "Su" }
    var symbol: String { self == .power ? "bolt.fill" : "drop.fill" }
    var fill: Color { self == .power ? powerFill : waterFill }
    var tint: Color { self == .power ? powerTint : waterTint }
}

struct OutageRoute: Hashable {
    var selected: String?
}

// MARK: - Bugün card

/// Cuts in the user's neighbourhood first, then a count for the rest of Ünye.
struct OutageCard: View {
    let outages: [Outage]?
    let failed: Bool
    @AppStorage(OutagePrefs.neighbourhoodKey) private var home = ""

    private var mine: [Outage] { home.isEmpty ? [] : (outages ?? []).filter { $0.affects(home) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Kesintiler", systemImage: "bolt.slash.fill")
                    .font(.headline)
                    .foregroundStyle(powerTint)
                Spacer()
                if outages != nil {
                    NavigationLink(value: OutageRoute()) {
                        Text("Tümü").font(.subheadline.weight(.medium))
                    }
                }
            }

            if let outages {
                if home.isEmpty {
                    NavigationLink(value: OutageRoute()) {
                        Label("Mahalleni seç, kesinti olunca haber verelim", systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                    }
                } else if mine.isEmpty {
                    Label("\(home): önümüzdeki günlerde planlı kesinti yok", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.pine)
                } else {
                    ForEach(mine.prefix(3)) { o in
                        NavigationLink(value: OutageRoute(selected: o.id)) {
                            OutageRow(outage: o, compact: true)
                        }
                        .buttonStyle(.plain)
                        if o != mine.prefix(3).last { WaveDivider() }
                    }
                }
                let others = outages.count - mine.count
                if others > 0 {
                    Text(home.isEmpty ? "Ünye'de \(others) planlı kesinti var."
                                      : "Ünye'nin genelinde \(others) kesinti daha planlı.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else if failed {
                Text("Kesinti listesine şu an ulaşılamıyor.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text(" \n ").font(.subheadline).redacted(reason: .placeholder)
            }
        }
        .card()
    }
}

struct OutageRow: View {
    let outage: Outage
    var compact = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: outage.kind.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(outage.kind.fill, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(outage.whenText).font(.subheadline.weight(.semibold))
                    if outage.isOngoing {
                        Text("Şu an")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(outage.kind.fill, in: .capsule)
                            .foregroundStyle(.white)
                    }
                }
                Text(outage.neighbourhoods.isEmpty ? outage.kind.title : outage.neighbourhoods.joined(separator: ", "))
                    .font(.subheadline)
                    .lineLimit(compact ? 1 : nil)
                Text(outage.reason).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Full screen

struct OutagesView: View {
    var initialSelection: String?
    @State private var outages: [Outage]?
    @State private var loadedAt: Date?
    @State private var failed = false
    @State private var selected: String?
    @State private var position: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 41.08, longitude: 37.25),
        span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.35)))
    @State private var picking = false
    @AppStorage(OutagePrefs.neighbourhoodKey) private var home = ""
    @AppStorage(OutagePrefs.alertsKey) private var alerts = false

    private var list: [Outage] { outages ?? [] }
    private var mine: [Outage] { home.isEmpty ? [] : list.filter { $0.affects(home) } }
    private var groups: [(String, [Outage])] {
        var order: [String] = []
        var byDay: [String: [Outage]] = [:]
        for o in list {
            if byDay[o.dayTitle] == nil { order.append(o.dayTitle) }
            byDay[o.dayTitle, default: []].append(o)
        }
        return order.map { ($0, byDay[$0]!) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                settingsCard

                Map(position: $position) {
                    ForEach(list.filter { $0.polygon != nil }) { o in
                        MapPolygon(coordinates: o.polygon!.map(\.coordinate))
                            .foregroundStyle(o.kind.fill.opacity(o.id == selected ? 0.55 : 0.25))
                            .stroke(o.kind.fill, lineWidth: o.id == selected ? 3 : 1)
                    }
                    if let h = Neighbourhoods.all.first(where: { $0.name == home }) {
                        Marker(h.name, systemImage: "house.fill", coordinate: .init(latitude: h.lat, longitude: h.lon))
                            .tint(Theme.sea)
                    }
                }
                .frame(height: 260)
                .clipShape(.rect(cornerRadius: 20))

                if !mine.isEmpty {
                    section("\(home) mahallen", mine)
                }

                if outages != nil && list.isEmpty {
                    ContentUnavailableView("Planlı kesinti yok", systemImage: "checkmark.circle",
                                           description: Text("Ünye için duyurulmuş elektrik ya da su kesintisi görünmüyor."))
                } else if failed && outages == nil {
                    ContentUnavailableView("Kesinti listesi alınamadı", systemImage: "wifi.slash",
                                           description: Text("Aşağı çekip tekrar dene."))
                }

                ForEach(groups, id: \.0) { title, items in
                    section(title, items)
                }

                VStack(spacing: 4) {
                    Text("Kaynak: YEDAŞ planlı kesinti haritası, OSKİ su kesintileri")
                    if let loadedAt {
                        Text("Güncellendi \(loadedAt.formatted(date: .omitted, time: .shortened))")
                    }
                    Text("Plansız arızalar bu listede görünmeyebilir. Elektrik 186, su 185.")
                    Link("YEDAŞ haritasını aç", destination: OutageService.powerPage)
                }
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Kesintiler")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(force: true) }
        .task(id: initialSelection) {
            if outages == nil { await load(force: false) }
            if let id = initialSelection { select(id) }
        }
        .sheet(isPresented: $picking) {
            NeighbourhoodPicker(selection: $home)
        }
        .onChange(of: home) { Task { await resync() } }
        .onChange(of: alerts) { _, on in
            Task {
                if on, !(await OutageNotifier.requestPermission()) { alerts = false }
                await resync()
            }
        }
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { picking = true } label: {
                HStack {
                    Label("Mahallem", systemImage: "house.fill")
                    Spacer()
                    Text(home.isEmpty ? "Seç" : home).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            WaveDivider()
            Toggle(isOn: $alerts) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Bildirim gönder", systemImage: "bell.fill")
                    Text("Yeni kesinti duyurulunca ve başlamadan 1 saat önce.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .disabled(home.isEmpty)
        }
        .font(.body)
        .card()
    }

    private func section(_ title: String, _ items: [Outage]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: title)
            ForEach(items) { o in
                OutageDetailRow(outage: o, expanded: o.id == selected)
                    .padding(.vertical, 10)
                    .onTapGesture { withAnimation { select(o.id) } }
                if o != items.last { WaveDivider() }
            }
        }
        .card()
    }

    private func load(force: Bool) async {
        if !force, let c = OutageStore.cached {
            outages = c.outages
            loadedAt = c.at
        }
        let fresh = await OutageStore.load(maxAge: force ? 0 : 30 * 60)
        guard !Task.isCancelled else { return }
        if let fresh {
            outages = fresh
            loadedAt = OutageStore.cached?.at
            failed = false
            await OutageNotifier.sync(fresh, announceNew: false)
        } else if outages == nil {
            failed = true
        }
    }

    private func resync() async {
        await OutageNotifier.sync(list, announceNew: false)
        OutageNotifier.scheduleRefresh()
    }

    private func select(_ id: String) {
        selected = selected == id ? nil : id
        guard let o = list.first(where: { $0.id == id }) else { return }
        if let poly = o.polygon, !poly.isEmpty {
            let lats = poly.map(\.lat), lons = poly.map(\.lon)
            let span = MKCoordinateSpan(latitudeDelta: max(0.01, (lats.max()! - lats.min()!) * 1.6),
                                        longitudeDelta: max(0.01, (lons.max()! - lons.min()!) * 1.6))
            let c = CLLocationCoordinate2D(latitude: (lats.max()! + lats.min()!) / 2,
                                           longitude: (lons.max()! + lons.min()!) / 2)
            withAnimation { position = .region(MKCoordinateRegion(center: c, span: span)) }
        } else if let h = Neighbourhoods.all.first(where: { o.neighbourhoods.contains($0.name) }) {
            withAnimation {
                position = .region(MKCoordinateRegion(center: .init(latitude: h.lat, longitude: h.lon),
                                                      latitudinalMeters: 2500, longitudinalMeters: 2500))
            }
        }
    }
}

private struct OutageDetailRow: View {
    let outage: Outage
    let expanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OutageRow(outage: outage)
            if expanded && !outage.streets.isEmpty {
                Text(outage.streets.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 44)
            } else if !outage.streets.isEmpty {
                Text("\(outage.streets.count) sokak / mevki · ayrıntı için dokun")
                    .font(.caption).foregroundStyle(.tertiary)
                    .padding(.leading, 44)
            }
        }
    }
}

// MARK: - Neighbourhood picker

struct NeighbourhoodPicker: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [Neighbourhoods.Item] {
        let q = Neighbourhoods.key(query)
        return q.isEmpty ? Neighbourhoods.all : Neighbourhoods.all.filter { Neighbourhoods.key($0.name).contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !selection.isEmpty {
                    Button("Seçimi kaldır", role: .destructive) { selection = ""; dismiss() }
                }
                ForEach(filtered) { item in
                    Button {
                        selection = item.name
                        dismiss()
                    } label: {
                        HStack {
                            Text(item.name).foregroundStyle(.primary)
                            Spacer()
                            if item.name == selection { Image(systemName: "checkmark").foregroundStyle(Theme.sea) }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Mahalle ara")
            .navigationTitle("Mahallen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } }
            }
        }
    }
}
