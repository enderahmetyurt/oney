import MapKit
import SwiftUI
import UserNotifications

enum DailyRoute: Hashable {
    case prayer, hazelnut, markets, transit, notifications, about, rates
}

extension View {
    /// Destinations shared by Bugün and Keşfet.
    func dailyDestinations() -> some View {
        navigationDestination(for: DailyRoute.self) { route in
            switch route {
            case .prayer: PrayerView()
            case .hazelnut: HazelnutView()
            case .markets: MarketsView()
            case .transit: TransitView()
            case .notifications: NotificationSettingsView()
            case .about: AboutView()
            case .rates: RatesView()
            }
        }
    }
}

private let hazelFill = Color(hex: 0x8A5A2B)

// MARK: - Prayer

struct PrayerCard: View {
    let days: [PrayerDay]?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Namaz vakitleri", systemImage: "moon.stars.fill")
                        .font(.headline).foregroundStyle(Theme.sea)
                    Spacer()
                    NavigationLink(value: DailyRoute.prayer) {
                        Text("Aylık").font(.subheadline.weight(.medium))
                    }
                }
                if let days, let today = days.first {
                    if let (p, t) = PrayerService.next(in: days, after: ctx.date) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(p.hasEzan ? "\(p.title) ezanına" : "Güneşin doğmasına")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text(remaining(t, from: ctx.date))
                                .font(.title3.weight(.semibold).monospacedDigit())
                        }
                    }
                    HStack(spacing: 0) {
                        ForEach(Prayer.allCases) { p in
                            let next = PrayerService.next(in: days, after: ctx.date)?.0 == p
                            VStack(spacing: 4) {
                                Text(p.title).font(.caption2)
                                Text(today.time(p).map { Outage.hm.string(from: $0) } ?? "–")
                                    .font(.subheadline.weight(next ? .bold : .regular).monospacedDigit())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(next ? Theme.sea.opacity(0.15) : .clear, in: .rect(cornerRadius: 10))
                        }
                    }
                } else if days != nil {
                    Text("Vakitlere şu an ulaşılamıyor.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text(" \n ").font(.subheadline).redacted(reason: .placeholder)
                }
            }
            .card()
        }
    }

    private func remaining(_ t: Date, from now: Date) -> String {
        let m = max(0, Int(t.timeIntervalSince(now) / 60))
        return m >= 60 ? "\(m / 60) sa \(m % 60) dk" : "\(m) dk"
    }
}

struct PrayerView: View {
    @State private var days: [PrayerDay] = PrayerService.cached

    var body: some View {
        List {
            Section {
                ForEach(days, id: \.date) { d in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(d.date.formatted(.dateTime.day().month(.wide).weekday(.wide).locale(.tr)))
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(d.hijri).font(.caption).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 0) {
                            ForEach(Prayer.allCases) { p in
                                VStack(spacing: 2) {
                                    Text(p.title).font(.caption2).foregroundStyle(.secondary)
                                    Text(d.time(p).map { Outage.hm.string(from: $0) } ?? "–")
                                        .font(.footnote.monospacedDigit())
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .listRowBackground(Calendar.istanbul.isDateInToday(d.date) ? Theme.sea.opacity(0.12) : Theme.card)
                }
            } footer: {
                Text("Kaynak: \(PrayerService.sourceName), Ünye ilçesi vakitleri.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Namaz vakitleri")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: DailyRoute.notifications) { Image(systemName: "bell") }
                    .accessibilityLabel("Ezan bildirimleri")
            }
        }
        .task { days = await PrayerService.days() }
    }
}

// MARK: - Hazelnut

struct HazelnutCard: View {
    let bulletin: HazelnutBulletin?
    let failed: Bool

    var body: some View {
        NavigationLink(value: DailyRoute.hazelnut) {
            HStack(spacing: 14) {
                Image(systemName: "leaf.fill")
                    .font(.title2).foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(hazelFill, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fındık · tombul kabuklu").font(.caption).foregroundStyle(.secondary)
                    if let b = bulletin, let t = b.tombul {
                        Text("\(t.average.formatted(.number.precision(.fractionLength(2)))) TL/kg")
                            .font(.title3.weight(.semibold))
                        Text("\(b.date) · \(t.low.formatted(.number.precision(.fractionLength(0))))–\(t.high.formatted(.number.precision(.fractionLength(0)))) TL arası")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if failed || bulletin != nil {
                        Text("Bültene şu an ulaşılamıyor").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("000,00 TL/kg").font(.title3).redacted(reason: .placeholder)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .card()
    }
}

struct HazelnutView: View {
    @State private var bulletin: HazelnutBulletin? = HazelnutService.cached
    @State private var failed = false

    var body: some View {
        List {
            if let b = bulletin {
                if let t = b.tombul {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tombul kabuklu fındık, ağırlıklı ortalama").font(.subheadline).foregroundStyle(.secondary)
                            Text("\(t.average.formatted(.number.precision(.fractionLength(2)))) TL/kg")
                                .font(.system(size: 34, weight: .semibold, design: .rounded))
                            Text("En düşük \(t.low.formatted(.number.precision(.fractionLength(2)))) · en yüksek \(t.high.formatted(.number.precision(.fractionLength(2)))) · \(Int(t.kilograms).formatted()) kg işlem")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    } header: { Text(b.date) }
                }
                Section("Bültendeki tüm fındık işlemleri") {
                    ForEach(b.prices) { p in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name.capitalizedTurkishIfShouting).font(.subheadline)
                                Text("\(Int(p.kilograms).formatted()) kg · \(p.low.formatted(.number.precision(.fractionLength(2))))–\(p.high.formatted(.number.precision(.fractionLength(2))))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(p.average.formatted(.number.precision(.fractionLength(2))))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                    }
                }
                Section {
                    Link("Bülteni PDF olarak aç", destination: b.pdf)
                } footer: {
                    Text("Kaynak: \(HazelnutService.sourceName). Ünye Ticaret Borsası günlük fiyat yayınlamıyor; Ordu'daki işlemler bölge için en yakın resmi gösterge. Fiyatlar TL/kg.")
                }
            } else if failed {
                ContentUnavailableView("Bülten alınamadı", systemImage: "wifi.slash",
                                       description: Text("Aşağı çekip tekrar dene."))
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Fındık fiyatı")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(force: true) }
        .task { await load(force: false) }
    }

    private func load(force: Bool) async {
        let b = await HazelnutService.bulletin(force: force)
        guard !Task.isCancelled else { return }
        bulletin = b ?? bulletin
        failed = bulletin == nil
    }
}

// MARK: - Bugün: market today + next dolmuş

struct TodayLocalCard: View {
    @State private var guide = LocalGuide.shared

    private var todays: [Market] { guide.markets.filter(\.isToday) }

    var body: some View {
        if !todays.isEmpty || guide.nextDeparture != nil {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(todays) { m in
                    NavigationLink(value: DailyRoute.markets) {
                        row(symbol: "basket.fill", color: Theme.pine,
                            title: "Bugün \(m.name) kurulu", detail: m.place)
                    }
                    .buttonStyle(.plain)
                }
                if !todays.isEmpty && guide.nextDeparture != nil { WaveDivider() }
                if let (line, t) = guide.nextDeparture {
                    NavigationLink(value: DailyRoute.transit) {
                        row(symbol: "bus.fill", color: Theme.sea,
                            title: "Sıradaki dolmuş \(Outage.hm.string(from: t))",
                            detail: "\(line.name) · \(line.stop)\(Calendar.istanbul.isDateInToday(t) ? "" : " · \(t.formatted(.dateTime.weekday(.wide).locale(.tr)))")")
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private func row(symbol: String, color: Color, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.white)
                .frame(width: 32, height: 32).background(color, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
    }
}

// MARK: - Markets

struct MarketsView: View {
    @State private var guide = LocalGuide.shared
    @State private var editing: Market?

    var body: some View {
        List {
            Section {
                ForEach(Weekday.ordered) { day in
                    let ms = guide.markets.filter { !$0.upcoming && $0.days.contains(day) }
                    HStack(alignment: .firstTextBaseline) {
                        Text(day.title)
                            .font(.subheadline.weight(day == .today ? .bold : .regular))
                            .frame(width: 92, alignment: .leading)
                        Text(ms.isEmpty ? "–" : ms.map(\.name).joined(separator: ", "))
                            .font(.subheadline)
                            .foregroundStyle(ms.isEmpty ? .secondary : .primary)
                    }
                    .listRowBackground(day == .today ? Theme.pine.opacity(0.15) : Theme.card)
                }
            } header: { Text("Haftalık") }

            Section {
                ForEach(guide.markets) { m in
                    MarketRow(market: m)
                        .contentShape(.rect)
                        .onTapGesture { editing = m }
                        .swipeActions {
                            Button("Sil", role: .destructive) { delete(m) }
                        }
                }
            } header: {
                Text("Pazarlar")
            } footer: {
                Text("Hazır bilgiler belediyenin haberlerinden; tarihleri yanında yazıyor. Değiştiyse dokunup düzeltebilir ya da kaydırıp silebilirsin.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Pazarlar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = Market(name: "", days: [], place: "") } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Pazar ekle")
            }
        }
        .sheet(item: $editing) { m in
            MarketEditor(market: m) { save($0, replacing: m) }
        }
    }

    private func delete(_ m: Market) {
        if Markets.bundled.contains(where: { $0.id == m.id }) { guide.hiddenBundled.insert(m.id) }
        guide.myMarkets.removeAll { $0.id == m.id }
    }

    /// Editing a bundled entry hides it and keeps the user's copy instead.
    private func save(_ new: Market, replacing old: Market) {
        if Markets.bundled.contains(where: { $0.id == old.id }) {
            guide.hiddenBundled.insert(old.id)
            var copy = new
            copy.id = UUID()
            copy.source = nil
            guide.myMarkets.append(copy)
        } else if let i = guide.myMarkets.firstIndex(where: { $0.id == old.id }) {
            guide.myMarkets[i] = new
        } else {
            guide.myMarkets.append(new)
        }
    }
}

private struct MarketRow: View {
    let market: Market

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(market.name).font(.headline)
                if market.isToday {
                    Text("Bugün").font(.caption2.weight(.bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.pine, in: .capsule).foregroundStyle(.white)
                }
                if market.upcoming {
                    Text("Yapımda").font(.caption2.weight(.bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.sand.opacity(0.2), in: .capsule)
                }
            }
            if !market.days.isEmpty {
                Text(Weekday.ordered.filter { market.days.contains($0) }.map(\.title).joined(separator: ", "))
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.pine)
            }
            Text(market.place).font(.subheadline)
            if let note = market.note { Text(note).font(.footnote).foregroundStyle(.secondary) }
            HStack(spacing: 14) {
                if let c = market.coordinate {
                    Button("Haritada aç") { openInMaps(c, name: market.name) }
                }
                if let source = market.source {
                    if let url = market.sourceURL { Link(source, destination: url) } else { Text(source) }
                }
            }
            .font(.footnote)
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
    }
}

private struct MarketEditor: View {
    @State var market: Market
    let onSave: (Market) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Adı (ör. Cuma Pazarı)", text: $market.name)
                TextField("Yeri", text: $market.place)
                TextField("Not", text: Binding(get: { market.note ?? "" }, set: { market.note = $0.isEmpty ? nil : $0 }))
                Section("Günleri") {
                    ForEach(Weekday.ordered) { d in
                        Toggle(d.title, isOn: Binding(
                            get: { market.days.contains(d) },
                            set: { on in
                                if on { market.days.append(d) } else { market.days.removeAll { $0 == d } }
                                if on { market.upcoming = false }
                            }))
                    }
                }
            }
            .navigationTitle(market.name.isEmpty ? "Yeni pazar" : market.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") { onSave(market); dismiss() }
                        .disabled(market.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Transit

struct TransitView: View {
    @State private var guide = LocalGuide.shared
    @State private var editing: TransitLine?

    var body: some View {
        List {
            if guide.lines.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kullandığın hatları ekle").font(.headline)
                        Text("Ünye'deki dolmuş ve minibüs saatleri internette yayınlanmıyor. Duraktaki ya da şoförden aldığın saatleri bir kez gir; Oney sıradakini Bugün ekranında gösterir.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button("Hat ekle") { editing = TransitLine(name: "", stop: "Ünye Otogar", times: []) }
                            .buttonStyle(.borderedProminent).tint(Theme.sea)
                    }
                    .padding(.vertical, 6)
                }
            }
            ForEach(guide.lines) { line in
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        if let next = line.next() {
                            Label("Sıradaki \(Outage.hm.string(from: next))\(Calendar.istanbul.isDateInToday(next) ? "" : ", \(next.formatted(.dateTime.weekday(.wide).locale(.tr)))")",
                                  systemImage: "clock.fill")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sea)
                        }
                        Text(line.times.joined(separator: "  ")).font(.footnote.monospacedDigit())
                        if line.days.count < 7 {
                            Text(Weekday.ordered.filter { line.days.contains($0) }.map(\.short).joined(separator: ", "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(.rect)
                    .onTapGesture { editing = line }
                    .swipeActions {
                        Button("Sil", role: .destructive) { guide.lines.removeAll { $0.id == line.id } }
                    }
                } header: {
                    Text("\(line.name) · \(line.stop)")
                }
            }
            Section {
                Link("Havaş Ünye seferleri", destination: URL(string: "https://www.havas.net/")!)
            } footer: {
                Text("Havalimanı servislerinin saatleri uçuşlara göre değişir; yolculuktan önce Havaş'tan kontrol et.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Dolmuş saatleri")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = TransitLine(name: "", stop: "Ünye Otogar", times: []) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Hat ekle")
            }
        }
        .sheet(item: $editing) { line in
            LineEditor(line: line) { new in
                if let i = guide.lines.firstIndex(where: { $0.id == new.id }) { guide.lines[i] = new } else { guide.lines.append(new) }
            }
        }
    }
}

private struct LineEditor: View {
    @State var line: TransitLine
    @State private var timesText: String
    let onSave: (TransitLine) -> Void
    @Environment(\.dismiss) private var dismiss

    init(line: TransitLine, onSave: @escaping (TransitLine) -> Void) {
        _line = State(initialValue: line)
        _timesText = State(initialValue: line.times.joined(separator: " "))
        self.onSave = onSave
    }

    private var parsed: [String] { TransitLine.parseTimes(timesText) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Hat (ör. Ünye – Fatsa)", text: $line.name)
                TextField("Durak", text: $line.stop)
                Section {
                    TextField("07:30 08:15 09:00 …", text: $timesText, axis: .vertical)
                        .keyboardType(.numbersAndPunctuation)
                        .font(.body.monospacedDigit())
                } header: { Text("Kalkış saatleri") } footer: {
                    Text(parsed.isEmpty ? "Saatleri boşluk ya da virgülle ayırarak yaz." : "\(parsed.count) sefer: \(parsed.joined(separator: " "))")
                }
                Section("Çalıştığı günler") {
                    ForEach(Weekday.ordered) { d in
                        Toggle(d.title, isOn: Binding(
                            get: { line.days.contains(d) },
                            set: { on in if on { line.days.append(d) } else { line.days.removeAll { $0 == d } } }))
                    }
                }
            }
            .navigationTitle(line.name.isEmpty ? "Yeni hat" : line.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        line.times = parsed
                        onSave(line)
                        dismiss()
                    }
                    .disabled(line.name.trimmingCharacters(in: .whitespaces).isEmpty || parsed.isEmpty)
                }
            }
        }
    }
}

// MARK: - Notification settings

struct NotificationSettingsView: View {
    @AppStorage(DailyNotifier.ezanKey) private var ezan = ""
    @AppStorage(DailyNotifier.seaKey) private var sea = false
    @AppStorage(DailyNotifier.seaHourKey) private var seaHour = 8
    @AppStorage(OutagePrefs.neighbourhoodKey) private var home = ""
    @AppStorage(OutagePrefs.alertsKey) private var outageAlerts = false
    @State private var denied = false
    @State private var queued: [(title: String, date: Date)] = []

    private var chosen: Set<Prayer> { Set(ezan.split(separator: ",").compactMap { Prayer(rawValue: String($0)) }) }

    var body: some View {
        Form {
            if denied {
                Section {
                    Label("Bildirim izni kapalı. Ayarlar > Oney > Bildirimler'den açabilirsin.", systemImage: "bell.slash")
                        .font(.subheadline)
                }
            }
            Section {
                ForEach(Prayer.allCases) { p in
                    Toggle(isOn: Binding(get: { chosen.contains(p) }, set: { set(p, $0) })) {
                        Label(p.hasEzan ? "\(p.title) ezanı" : "Güneş doğuşu", systemImage: p.symbol)
                    }
                }
            } header: { Text("Ezan") } footer: {
                Text("Vakit girince bildirim gelir, telefonun bildirim sesiyle. Ünye ilçesi Diyanet vakitleri.")
            }

            Section {
                Toggle(isOn: $sea) { Label("Sabah deniz durumu", systemImage: "water.waves") }
                if sea {
                    Picker("Saat", selection: $seaHour) {
                        ForEach(5..<12) { h in Text(String(format: "%02d:00", h)).tag(h) }
                    }
                }
            } header: { Text("Deniz") } footer: {
                Text("Örneğin \"Deniz sakin · dalga en çok 0,4 m · su 13°\". Tahmin Open-Meteo'dan.")
            }

            if !queued.isEmpty {
                Section {
                    ForEach(Array(queued.prefix(3).enumerated()), id: \.offset) { _, q in
                        HStack {
                            Text(q.title)
                            Spacer()
                            Text(q.date.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(.tr)))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                } header: { Text("Sıradaki bildirimler") } footer: {
                    Text("Telefonda sırada \(queued.count) bildirim var. Uygulamayı açtıkça yenilenir.")
                }
            }

            Section {
                NavigationLink(value: OutageRoute()) {
                    HStack {
                        Label("Elektrik ve su kesintileri", systemImage: "bolt.slash.fill")
                        Spacer()
                        Text(outageAlerts && !home.isEmpty ? home : "Kapalı").foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Kesintiler") }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Bildirimler")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: ezan) { Task { await apply { await Task.detached { await DailyNotifier.scheduleEzan() }.value } } }
        .onChange(of: sea) { Task { await apply { await Task.detached { await DailyNotifier.scheduleSea() }.value } } }
        .onChange(of: seaHour) { Task { await apply { await Task.detached { await DailyNotifier.scheduleSea() }.value } } }
        .task {
            denied = !(await DailyNotifier.allowed()) && (sea || !chosen.isEmpty)
            await loadQueue()
        }
    }

    private func set(_ p: Prayer, _ on: Bool) {
        var s = chosen
        if on { s.insert(p) } else { s.remove(p) }
        ezan = Prayer.allCases.filter { s.contains($0) }.map(\.rawValue).joined(separator: ",")
    }

    private func apply(_ work: () async -> Void) async {
        if !(await DailyNotifier.allowed()) {
            denied = !(await OutageNotifier.requestPermission())
        }
        await work()
        OutageNotifier.scheduleRefresh()
        await loadQueue()
    }

    private func loadQueue() async {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        queued = pending.compactMap { r in
            guard let t = r.trigger as? UNCalendarNotificationTrigger, let d = t.nextTriggerDate() else { return nil }
            return (r.content.title, d)
        }
        .sorted { $0.date < $1.date }
    }
}

// MARK: - Keşfet shortcuts

struct DailyShortcuts: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            tile("Namaz vakitleri", "moon.stars.fill", Theme.sea, .prayer)
            tile("Fındık fiyatı", "leaf.fill", hazelFill, .hazelnut)
            tile("Pazarlar", "basket.fill", Color(hex: 0x3E7D4F), .markets)
            tile("Dolmuş saatleri", "bus.fill", Color(hex: 0x2E8C99), .transit)
        }
        .padding(.horizontal)
    }

    private func tile(_ title: String, _ symbol: String, _ color: Color, _ route: DailyRoute) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(.white)
                    .frame(width: 36, height: 36).background(color, in: .circle)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Theme.card, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

func openInMaps(_ c: CLLocationCoordinate2D, name: String) {
    let item: MKMapItem
    if #available(iOS 26, *) {
        item = MKMapItem(location: CLLocation(latitude: c.latitude, longitude: c.longitude), address: nil)
    } else {
        item = MKMapItem(placemark: MKPlacemark(coordinate: c))
    }
    item.name = name
    item.openInMaps()
}

extension Locale {
    static let tr = Locale(identifier: "tr_TR")
}
