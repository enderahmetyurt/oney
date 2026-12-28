import SwiftUI

struct TodayView: View {
    @Binding var path: NavigationPath
    @State private var weather: Weather?
    @State private var sea: Sea?
    @State private var announcements: [WPPost] = []
    @State private var failed = false
    @State private var pharmacies: [DutyPharmacy]?
    @State private var pharmacyFailed = false
    @State private var outages: [Outage]?
    @State private var outageFailed = false
    @State private var prayerDays: [PrayerDay]?
    @State private var hazelnut: HazelnutBulletin?
    @State private var hazelnutFailed = false
    @State private var rates: Rates?
    @State private var ratesFailed = false
    @AppStorage(TodayLayout.key) private var layout = TodayLayout()
    @State private var editingLayout = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(layout.visible) { card(for: $0) }

                    if layout.visible.isEmpty {
                        ContentUnavailableView {
                            Label("Ekran boş", systemImage: "rectangle.stack")
                        } actions: {
                            Button("Bölüm ekle") { editingLayout = true }
                        }
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle(greeting)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editingLayout = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Bölümleri düzenle")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: DailyRoute.notifications) {
                        Image(systemName: "bell")
                    }
                    .accessibilityLabel("Bildirimler")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: DailyRoute.about) {
                        Image("Logo")
                            .renderingMode(.original)
                            .resizable()
                            .frame(width: 34, height: 34)
                            .clipShape(.rect(cornerRadius: 9))
                    }
                    .accessibilityLabel("Hakkında")
                }
            }
            .navigationDestination(for: WPPost.self) { PostDetailView(post: $0) }
            .navigationDestination(for: PharmacyRoute.self) { PharmacyView(initialSelection: $0.selected, pharmacies: $0.pharmacies) }
            .navigationDestination(for: OutageRoute.self) { OutagesView(initialSelection: $0.selected) }
            .dailyDestinations()
            .refreshable { await load() }
            // Runs on every appearance; only fetches what is still missing
            // (a tab switch cancels in-flight requests).
            .task { await load(onlyMissing: true) }
            // A card that was just added may have no data yet.
            .sheet(isPresented: $editingLayout, onDismiss: { Task { await load(onlyMissing: true) } }) {
                TodayLayoutEditor()
            }
        }
    }

    @ViewBuilder
    private func card(for section: TodaySection) -> some View {
        switch section {
        case .weather:
            if let weather {
                WeatherCard(weather: weather)
            } else if failed {
                ContentUnavailableView("Hava durumu alınamadı", systemImage: "wifi.slash",
                                       description: Text("Aşağı çekip yenile."))
            } else {
                // Quiet placeholders instead of a spinner while the forecast loads.
                RoundedRectangle(cornerRadius: 24)
                    .fill(Theme.sky(isDay: true))
                    .frame(height: 236)
            }
        case .pharmacy: PharmacyCard(pharmacies: pharmacies, failed: pharmacyFailed)
        case .outages: OutageCard(outages: outages, failed: outageFailed)
        case .local: TodayLocalCard()
        case .prayer: PrayerCard(days: prayerDays)
        case .rain:
            if let weather {
                RainCard(weather: weather)
            } else if !failed {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Theme.card)
                    .frame(height: 140)
            }
        case .hourly: if let weather { HourlyStrip(weather: weather) }
        case .sea: if let sea { SeaCard(sea: sea) }
        case .rates: RatesCard(rates: rates, failed: ratesFailed)
        case .hazelnut: HazelnutCard(bulletin: hazelnut, failed: hazelnutFailed)
        case .announcements: if !announcements.isEmpty { announcementsCard }
        }
    }

    private var announcementsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Belediyeden son duyurular")
            ForEach(announcements.prefix(4)) { post in
                NavigationLink(value: post) {
                    PostRow(post: post, showsImage: false)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                if post != announcements.prefix(4).last { WaveDivider() }
            }
        }
        .card()
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        switch h {
        case 5..<12: return "Günaydın Ünye"
        case 12..<18: return "İyi günler Ünye"
        default: return "İyi akşamlar Ünye"
        }
    }

    /// Each card fills in as soon as its own source answers; a slow source never holds up the rest.
    private func load(onlyMissing: Bool = false) async {
        // Removed cards don't fetch. Outages and prayer times always load: notifications use them.
        let shown = Set(layout.visible)
        let needsW = !shown.isDisjoint(with: [.weather, .rain, .hourly]) && !(onlyMissing && weather != nil)
        let needsP = shown.contains(.pharmacy) && !(onlyMissing && pharmacies != nil)
        let needsS = shown.contains(.sea) && !(onlyMissing && sea != nil)
        let needsA = shown.contains(.announcements) && !(onlyMissing && !announcements.isEmpty)
        let needsH = shown.contains(.hazelnut)
        let needsR = shown.contains(.rates)
        async let w: Void = needsW ? loadWeather() : ()
        async let p: Void = needsP ? loadPharmacies() : ()
        async let s: Void = needsS ? loadSea() : ()
        async let a: Void = needsA ? loadAnnouncements() : ()
        // Outages: cheap from the cache, so refresh the card on every appearance
        // (the neighbourhood may have changed on the Kesintiler screen).
        async let o: Void = loadOutages(force: !onlyMissing)
        async let n: Void = loadPrayer()
        async let h: Void = needsH ? loadHazelnut(force: !onlyMissing) : ()
        async let r: Void = needsR ? loadRates(force: !onlyMissing) : ()
        _ = await (w, p, s, a, o, n, h, r)
        // Top up queued ezan / sea notifications while the app is open.
        DailyNotifier.refreshInBackground()
    }

    private func loadPrayer() async {
        if prayerDays == nil, !PrayerService.cached.isEmpty { prayerDays = PrayerService.cached.filter { $0.date >= Calendar.istanbul.startOfDay(for: .now) } }
        let d = await PrayerService.days()
        guard !Task.isCancelled else { return }
        prayerDays = d.isEmpty ? (prayerDays ?? []) : d
    }

    private func loadHazelnut(force: Bool) async {
        if hazelnut == nil { hazelnut = HazelnutService.cached }
        let b = await HazelnutService.bulletin(force: force)
        guard !Task.isCancelled else { return }
        hazelnut = b ?? hazelnut
        hazelnutFailed = hazelnut == nil
    }

    private func loadRates(force: Bool) async {
        if rates == nil { rates = RatesService.cached }
        let r = await RatesService.rates(force: force)
        guard !Task.isCancelled else { return }
        rates = r ?? rates
        ratesFailed = rates == nil
    }

    private func loadOutages(force: Bool) async {
        if outages == nil, let c = OutageStore.cached { outages = c.outages }
        let list = await OutageStore.load(maxAge: force ? 0 : 30 * 60)
        guard !Task.isCancelled else { return }
        outages = list ?? outages
        outageFailed = list == nil && outages == nil
        if let list { await OutageNotifier.sync(list, announceNew: false) }
    }

    private func loadWeather() async {
        let w = try? await WeatherService.weather()
        guard !Task.isCancelled else { return }
        weather = w ?? weather
        failed = w == nil && weather == nil
    }

    private func loadPharmacies() async {
        let p = try? await PharmacyService.onDuty()
        guard !Task.isCancelled else { return }
        pharmacies = p ?? pharmacies
        pharmacyFailed = p == nil && pharmacies == nil
    }

    private func loadSea() async {
        if let s = try? await WeatherService.sea() { sea = s }
    }

    private func loadAnnouncements() async {
        if let a = try? await BelediyeService.posts(.duyurular, perPage: 4) {
            announcements = a
            return
        }
        // Site unreachable and nothing on screen: show the last saved response.
        guard !Task.isCancelled, announcements.isEmpty else { return }
        if let saved = try? await BelediyeService.posts(.duyurular, perPage: 4, fresh: false) { announcements = saved }
    }
}

// MARK: - Cards

private struct WeatherCard: View {
    let weather: Weather

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(Int(weather.temperature.rounded()))°")
                    .font(.system(size: 64, weight: .semibold, design: .rounded))
                Text(WeatherCode.text(weather.code)).font(.title3.weight(.medium))
                Text("Hissedilen \(Int(weather.feelsLike.rounded()))° · En yüksek \(Int(weather.todayMax.rounded()))° · En düşük \(Int(weather.todayMin.rounded()))°")
                    .font(.footnote).foregroundStyle(.white.opacity(0.85))
                HStack(spacing: 12) {
                    Label("\(Int(weather.windSpeed.rounded())) km/s", systemImage: "wind")
                    if let sunset = weather.sunset {
                        Label(sunset.formatted(date: .omitted, time: .shortened), systemImage: "sunset.fill")
                    }
                }
                .font(.footnote.weight(.medium))
                .padding(.top, 4)
            }
            Spacer()
            Image(systemName: WeatherCode.symbol(weather.code, isDay: weather.isDay))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 64))
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(
            ZStack(alignment: .bottom) {
                Theme.sky(isDay: weather.isDay)
                SeaWaves()
            }
            .clipShape(.rect(cornerRadius: 24))
        )
        .accessibilityElement(children: .combine)
    }
}

private struct RainCard: View {
    let weather: Weather
    static let hm: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "Europe/Istanbul")
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(weather.rainHeadline, systemImage: "umbrella.fill")
                .font(.headline)
            let maxMM = max(weather.rainSteps.map(\.mm).max() ?? 0, 1)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(weather.rainSteps.enumerated()), id: \.offset) { _, step in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(step.mm >= 0.1 ? Theme.shallow : Theme.sand.opacity(0.18))
                            .frame(height: max(4, 50 * step.mm / maxMM))
                        Text(Self.hm.string(from: step.time))
                            .font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 70, alignment: .bottom)
            .accessibilityHidden(true)
        }
        .card()
    }
}

private struct HourlyStrip: View {
    let weather: Weather

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(Array(weather.hourly.prefix(24).enumerated()), id: \.offset) { i, h in
                    VStack(spacing: 6) {
                        Text(i == 0 ? "Şimdi" : h.time.formatted(.dateTime.hour(.twoDigits(amPM: .omitted))))
                            .font(.caption).foregroundStyle(.secondary)
                        Image(systemName: WeatherCode.symbol(h.code))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(WeatherCode.tint(h.code))
                            .font(.title3)
                            .frame(height: 24)
                        Text("\(Int(h.temp.rounded()))°").font(.subheadline.weight(.semibold))
                        Text(h.rainChance >= 20 ? "%\(h.rainChance)" : " ")
                            .font(.caption2).foregroundStyle(Theme.shallow)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .card()
    }
}

private struct SeaCard: View {
    let sea: Sea

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "water.waves")
                .font(.largeTitle).foregroundStyle(Theme.shallow)
            VStack(alignment: .leading, spacing: 2) {
                Text("Karadeniz").font(.caption).foregroundStyle(.secondary)
                Text(sea.seaState).font(.headline)
                Text("Dalga \(sea.waveHeight, format: .number.precision(.fractionLength(1))) m")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if let t = sea.waterTemperature {
                VStack(spacing: 0) {
                    Text("\(Int(t.rounded()))°").font(.system(size: 34, weight: .semibold, design: .rounded))
                    Text("su").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// Two soft wave bands along the bottom of the weather card.
private struct SeaWaves: View {
    var body: some View {
        Canvas { ctx, size in
            func band(_ yBase: CGFloat, _ amp: CGFloat, _ len: CGFloat, _ phase: CGFloat, _ opacity: Double) {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: size.height))
                p.addLine(to: CGPoint(x: 0, y: yBase))
                var x: CGFloat = -phase
                while x < size.width {
                    p.addQuadCurve(to: CGPoint(x: x + len, y: yBase), control: CGPoint(x: x + len / 2, y: yBase - amp))
                    p.addQuadCurve(to: CGPoint(x: x + len * 2, y: yBase), control: CGPoint(x: x + len * 1.5, y: yBase + amp))
                    x += len * 2
                }
                p.addLine(to: CGPoint(x: size.width, y: size.height))
                p.closeSubpath()
                ctx.fill(p, with: .color(.white.opacity(opacity)))
            }
            band(size.height - 34, 6, 38, 0, 0.08)
            band(size.height - 18, 5, 30, 20, 0.10)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Shared

struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title).font(.headline).foregroundStyle(Theme.hazel).padding(.bottom, 4)
    }
}

extension View {
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}
