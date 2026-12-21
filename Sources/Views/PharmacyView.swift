import MapKit
import SwiftUI

/// Compact card on Bugün: tonight's pharmacies with a call button each.
struct PharmacyCard: View {
    let pharmacies: [DutyPharmacy]?
    let failed: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Nöbetçi eczane", systemImage: "cross.case.fill")
                    .font(.headline)
                    .foregroundStyle(pharmacyRed)
                Spacer()
                if pharmacies?.isEmpty == false {
                    NavigationLink(value: PharmacyRoute(pharmacies: pharmacies ?? [])) {
                        Text("Tümü").font(.subheadline.weight(.medium))
                    }
                }
            }
            if let pharmacies, !pharmacies.isEmpty {
                ForEach(pharmacies) { p in
                    HStack(alignment: .center, spacing: 12) {
                        NavigationLink(value: PharmacyRoute(pharmacies: pharmacies, selected: p.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.subheadline.weight(.semibold))
                                Text(p.note ?? p.address)
                                    .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        CallButton(pharmacy: p)
                    }
                    if p != pharmacies.last { WaveDivider() }
                }
            } else if failed || pharmacies?.isEmpty == true {
                Text("Nöbet listesine şu an ulaşılamıyor.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text(" \n ").font(.subheadline).redacted(reason: .placeholder)
            }
        }
        .card()
    }
}

struct PharmacyRoute: Hashable {
    /// Already-loaded list, so the detail screen opens instantly (the source is slow).
    var pharmacies: [DutyPharmacy] = []
    var selected: String?
}

private struct CallButton: View {
    let pharmacy: DutyPharmacy

    var body: some View {
        if let url = pharmacy.phoneURL {
            Link(destination: url) {
                Image(systemName: "phone.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(pharmacyFill, in: .circle)
            }
            .accessibilityLabel("\(pharmacy.name) eczanesini ara")
        }
    }
}

/// Full screen: map with all on-duty pharmacies and a card for each.
struct PharmacyView: View {
    var initialSelection: String?
    @State var pharmacies: [DutyPharmacy] = []
    @State private var loadedAt: Date?
    @State private var failed = false
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Map(position: $position) {
                    UserAnnotation()
                    ForEach(pharmacies) { p in
                        if let c = p.coordinate {
                            Marker(p.name, systemImage: "cross.case.fill", coordinate: c)
                                .tint(pharmacyFill)
                        }
                    }
                }
                .frame(height: 260)
                .clipShape(.rect(cornerRadius: 20))

                if failed && pharmacies.isEmpty {
                    ContentUnavailableView("Nöbet listesi alınamadı", systemImage: "wifi.slash",
                                           description: Text("Aşağı çekip tekrar dene."))
                }

                ForEach(pharmacies) { p in
                    PharmacyDetailCard(pharmacy: p, highlighted: p.id == initialSelection)
                        .onTapGesture { focus(on: p) }
                }

                VStack(spacing: 4) {
                    Text("Kaynak: \(PharmacyService.sourceName)")
                    if let loadedAt {
                        Text("Güncellendi \(loadedAt.formatted(date: .omitted, time: .shortened))")
                    }
                    Text("Gitmeden önce telefonla teyit etmeni öneririz.")
                }
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Nöbetçi Eczaneler")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        // Re-runs when a widget link picks another pharmacy while this screen is already open.
        .task(id: initialSelection) {
            if pharmacies.isEmpty {
                await load()
            } else if let id = initialSelection, let p = pharmacies.first(where: { $0.id == id }) {
                focus(on: p)
            } else {
                withAnimation { position = .automatic }
            }
        }
    }

    private func load() async {
        do {
            pharmacies = try await PharmacyService.onDuty()
            loadedAt = .now
            failed = false
            if let id = initialSelection, let p = pharmacies.first(where: { $0.id == id }) { focus(on: p) }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func focus(on p: DutyPharmacy) {
        guard let c = p.coordinate else { return }
        withAnimation {
            position = .region(MKCoordinateRegion(center: c, latitudinalMeters: 800, longitudinalMeters: 800))
        }
    }
}

private struct PharmacyDetailCard: View {
    let pharmacy: DutyPharmacy
    let highlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(pharmacy.name).font(.title3.bold())
                Spacer()
                if let shift = pharmacy.shift {
                    Text(shift)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(pharmacyRed.opacity(0.12), in: .capsule)
                        .foregroundStyle(pharmacyRed)
                }
            }
            Text(pharmacy.address).font(.subheadline)
            Text(pharmacy.phone).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            if let note = pharmacy.note {
                Label(note, systemImage: "signpost.right.fill")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                if let url = pharmacy.phoneURL {
                    Link(destination: url) {
                        Label("Ara", systemImage: "phone.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(pharmacyFill)
                }
                if pharmacy.coordinate != nil {
                    Button {
                        openDirections()
                    } label: {
                        Label("Yol tarifi", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .font(.subheadline.weight(.semibold))
        }
        .card()
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: 20).strokeBorder(pharmacyRed, lineWidth: 2)
            }
        }
    }

    private func openDirections() {
        guard let c = pharmacy.coordinate else { return }
        let item: MKMapItem
        if #available(iOS 26, *) {
            item = MKMapItem(location: CLLocation(latitude: c.latitude, longitude: c.longitude), address: nil)
        } else {
            item = MKMapItem(placemark: MKPlacemark(coordinate: c))
        }
        item.name = pharmacy.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}
