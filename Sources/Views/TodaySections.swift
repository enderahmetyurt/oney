import SwiftUI

/// The cards on Bugün, in their default order.
enum TodaySection: String, CaseIterable, Identifiable, Sendable {
    case weather, pharmacy, outages, local, prayer, rain, hourly, sea, rates, hazelnut, announcements

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weather: "Hava durumu"
        case .pharmacy: "Nöbetçi eczane"
        case .outages: "Kesintiler"
        case .local: "Pazar ve dolmuş"
        case .prayer: "Namaz vakitleri"
        case .rain: "Yağış"
        case .hourly: "Saatlik tahmin"
        case .sea: "Deniz durumu"
        case .rates: "Döviz ve altın"
        case .hazelnut: "Fındık fiyatı"
        case .announcements: "Belediye duyuruları"
        }
    }

    var symbol: String {
        switch self {
        case .weather: "cloud.sun.fill"
        case .pharmacy: "cross.case.fill"
        case .outages: "bolt.slash.fill"
        case .local: "basket.fill"
        case .prayer: "moon.stars.fill"
        case .rain: "umbrella.fill"
        case .hourly: "clock.fill"
        case .sea: "water.waves"
        case .rates: "turkishlirasign.circle.fill"
        case .hazelnut: "leaf.fill"
        case .announcements: "megaphone.fill"
        }
    }
}

/// Which cards Bugün shows and in what order. Saved as "weather,sea|rain,hourly" (visible|hidden).
struct TodayLayout: RawRepresentable, Equatable {
    static let key = "today.layout"

    var visible: [TodaySection]
    var hidden: [TodaySection]

    init() {
        visible = TodaySection.allCases
        hidden = []
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        var seen = Set<TodaySection>()
        func sections(_ s: Substring) -> [TodaySection] {
            s.split(separator: ",").compactMap { TodaySection(rawValue: String($0)) }.filter { seen.insert($0).inserted }
        }
        visible = sections(parts[0])
        hidden = sections(parts[1])
        // Cards added in a later version go after the card they follow by default.
        let all = TodaySection.allCases
        for (i, s) in all.enumerated() where !seen.contains(s) {
            let before = all[..<i].last { visible.contains($0) }
            visible.insert(s, at: before.flatMap { visible.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
        }
    }

    var rawValue: String {
        [visible, hidden].map { $0.map(\.rawValue).joined(separator: ",") }.joined(separator: "|")
    }

    mutating func hide(_ s: TodaySection) {
        visible.removeAll { $0 == s }
        hidden.append(s)
    }

    mutating func show(_ s: TodaySection) {
        hidden.removeAll { $0 == s }
        visible.append(s)
    }
}

/// Reorder, remove and add the cards on Bugün.
struct TodayLayoutEditor: View {
    @AppStorage(TodayLayout.key) private var layout = TodayLayout()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(layout.visible) { s in
                        row(s, symbol: "minus.circle.fill", color: .red, label: "\(s.title) bölümünü çıkar") { $0.hide(s) }
                    }
                    .onMove { layout.visible.move(fromOffsets: $0, toOffset: $1) }
                } header: { Text("Ekranda") } footer: {
                    Text("Sıralamak için sağdaki tutamaçtan sürükle. Bazı bölümler yalnızca gösterecek bilgi olunca görünür.")
                }

                if !layout.hidden.isEmpty {
                    Section("Eklenebilir") {
                        ForEach(layout.hidden) { s in
                            row(s, symbol: "plus.circle.fill", color: .green, label: "\(s.title) bölümünü ekle") { $0.show(s) }
                        }
                    }
                }

                if layout != TodayLayout() {
                    Section {
                        Button { withAnimation { layout = TodayLayout() } } label: {
                            Label("Varsayılana dön", systemImage: "arrow.counterclockwise")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .listRowBackground(Color.clear)
                        .listRowInsets(.init())
                    }
                }
            }
            .environment(\.editMode, .constant(.active)) // always show the drag handles
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Bölümleri düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Bitti") { dismiss() } }
            }
        }
    }

    private func row(_ s: TodaySection, symbol: String, color: Color, label: String,
                     action: @escaping (inout TodayLayout) -> Void) -> some View {
        HStack(spacing: 14) {
            Button { withAnimation { action(&layout) } } label: {
                Image(systemName: symbol).font(.title3).foregroundStyle(.white, color)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(label)
            Label(s.title, systemImage: s.symbol)
        }
        .listRowBackground(Theme.card)
    }
}
