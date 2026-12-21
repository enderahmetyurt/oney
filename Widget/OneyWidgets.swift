import SwiftUI
import WidgetKit

@main
struct OneyWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        PharmacyWidget()
    }
}

// MARK: - Bugün: weather (+ duty pharmacies on medium)

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OneyToday", provider: OneyProvider()) { entry in
            TodayWidgetView(entry: entry)
                .fontDesign(.rounded)
        }
        .configurationDisplayName("Ünye bugün")
        .description("Hava, deniz ve nöbetçi eczane.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OneyEntry

    private var snap: Snapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let w = snap.weather {
                Label("\(deg(w.temperature)) \(WeatherCode.text(w.code))",
                      systemImage: WeatherCode.symbol(w.code, isDay: w.isDay))
            } else {
                Text("Ünye")
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                if let w = snap.weather {
                    VStack(spacing: 0) {
                        Image(systemName: WeatherCode.symbol(w.code, isDay: w.isDay)).font(.title3)
                        Text(deg(w.temperature)).font(.headline)
                    }
                } else {
                    Image(systemName: "cloud.sun")
                }
            }
            .containerBackground(.clear, for: .widget)
            .widgetURL(DeepLink.today)
        case .systemMedium:
            HStack(spacing: 12) {
                WeatherBlock(snap: snap)
                PharmacyList(pharmacies: snap.freshPharmacies, limit: 2, compact: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Theme.card, in: .rect(cornerRadius: 16))
            }
            .containerBackground(for: .widget) { SkyBackground(isDay: snap.weather?.isDay ?? true) }
            .widgetURL(DeepLink.today)
        default:
            WeatherBlock(snap: snap)
                .containerBackground(for: .widget) { SkyBackground(isDay: snap.weather?.isDay ?? true) }
                .widgetURL(DeepLink.today)
        }
    }
}

private struct WeatherBlock: View {
    let snap: Snapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Text("Ünye").font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                if let w = snap.weather {
                    Image(systemName: WeatherCode.symbol(w.code, isDay: w.isDay))
                        .symbolRenderingMode(.multicolor)
                        .font(.title2)
                }
            }
            Spacer(minLength: 0)
            if let w = snap.weather {
                Text(deg(w.temperature))
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.7)
                Text(WeatherCode.text(w.code)).font(.footnote.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    Text("↑\(deg(w.max)) ↓\(deg(w.min))")
                    if let water = snap.waterTemperature {
                        Label(deg(water), systemImage: "water.waves").labelStyle(TightLabel())
                    }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
            } else {
                Text("Hava durumu alınamadı").font(.footnote)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct SkyBackground: View {
    let isDay: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.sky(isDay: isDay)
            Waves().fill(.white.opacity(0.10)).frame(height: 26)
        }
    }
}

/// Two gentle sea waves along the bottom edge.
private struct Waves: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step: CGFloat = 22
        p.move(to: CGPoint(x: 0, y: rect.height * 0.4))
        var x: CGFloat = 0
        while x < rect.width {
            p.addQuadCurve(to: CGPoint(x: x + step, y: rect.height * 0.4),
                           control: CGPoint(x: x + step / 2, y: 0))
            x += step
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}

// MARK: - Nöbetçi eczane

struct PharmacyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OneyPharmacy", provider: OneyProvider()) { entry in
            PharmacyWidgetView(entry: entry)
                .fontDesign(.rounded)
        }
        .configurationDisplayName("Nöbetçi eczane")
        .description("Ünye'de bugün nöbetçi olan eczaneler.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct PharmacyWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: OneyEntry

    var body: some View {
        let list = entry.snapshot.freshPharmacies
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("Nöbetçi eczane", systemImage: "cross.case.fill")
                    .font(.caption.weight(.bold))
                    .widgetAccentable()
                if let list, !list.isEmpty {
                    ForEach(list.prefix(2)) { Text($0.name).font(.caption).lineLimit(1) }
                } else {
                    Text("Liste alınamadı").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(.clear, for: .widget)
            .widgetURL(DeepLink.pharmacies)
        default:
            PharmacyList(pharmacies: list, limit: 3, compact: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .containerBackground(Theme.card, for: .widget)
                .widgetURL(DeepLink.pharmacies)
        }
    }
}

private struct PharmacyList: View {
    let pharmacies: [Snapshot.Pharmacy]?
    let limit: Int
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 7) {
            Label("Nöbetçi", systemImage: "cross.case.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(pharmacyRed)
            if let pharmacies, !pharmacies.isEmpty {
                ForEach(pharmacies.prefix(limit)) { p in
                    Link(destination: DeepLink.pharmacy(p.id)) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name.replacingOccurrences(of: " Eczanesi", with: ""))
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(p.hint)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(compact ? 1 : 2)
                        }
                    }
                }
            } else {
                Text("Nöbet listesine ulaşılamadı.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) { configuration.icon; configuration.title }
    }
}

private func deg(_ value: Double) -> String { "\(Int(value.rounded()))°" }

#Preview("Small", as: .systemSmall) { TodayWidget() } timeline: { OneyEntry(date: .now, snapshot: .preview) }
#Preview("Medium", as: .systemMedium) { TodayWidget() } timeline: { OneyEntry(date: .now, snapshot: .preview) }
#Preview("Eczane", as: .systemSmall) { PharmacyWidget() } timeline: { OneyEntry(date: .now, snapshot: .preview) }
