import MapKit
import SwiftUI

struct PlacesMapView: View {
    @State private var places: [Place] = []
    /// Tonight's pharmacies, from the chamber's duty list (nil until loaded).
    @State private var duty: [Place]?
    @State private var enabled: Set<PlaceKind> = [.dutyPharmacy, .beach, .park, .playground, .toilets, .sight]
    @State private var selection: Place?
    /// Planned power cuts as shaded areas (nil until loaded).
    @State private var outages: [Outage]?
    @State private var showOutages = true
    @State private var outageSelection: Outage?
    @State private var failed = false
    @State private var position: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 41.128, longitude: 37.285),
        span: MKCoordinateSpan(latitudeDelta: 0.06, longitudeDelta: 0.08)))

    private var all: [Place] {
        let duty = duty ?? []
        // Drop the OSM copy of a pharmacy that is on duty tonight (within ~80 m).
        let osm = places.filter { p in
            p.kind != .pharmacy || !duty.contains { d in
                abs(d.latitude - p.latitude) < 0.0008 && abs(d.longitude - p.longitude) < 0.001
            }
        }
        return duty + osm
    }

    private var visible: [Place] { all.filter { enabled.contains($0.kind) } }

    var body: some View {
        NavigationStack {
            Map(position: $position, selection: $selection) {
                UserAnnotation()
                if showOutages {
                    ForEach((outages ?? []).filter { $0.polygon != nil }) { o in
                        MapPolygon(coordinates: o.polygon!.map(\.coordinate))
                            .foregroundStyle(o.kind.fill.opacity(o.isOngoing ? 0.45 : 0.22))
                            .stroke(o.kind.fill, lineWidth: 1.5)
                    }
                    // A tappable badge in the middle of each area (polygons themselves are not tappable).
                    ForEach((outages ?? []).filter { $0.center != nil }) { o in
                        Annotation("", coordinate: o.center!) {
                            Button { outageSelection = o } label: {
                                Image(systemName: "bolt.slash.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(o.kind.fill, in: .circle)
                                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Elektrik kesintisi, \(o.neighbourhoods.joined(separator: ", "))")
                        }
                        .annotationTitles(.hidden)
                    }
                }
                // Everything is an annotation so draw order is ours: ordinary places first,
                // tonight's pharmacies last, i.e. always on top.
                ForEach(visible.filter { $0.kind != .dutyPharmacy }) { place in
                    Annotation(place.displayName, coordinate: place.coordinate) {
                        PlacePin(symbol: place.kind.symbol, color: color(place.kind)) { selection = place }
                    }
                    .annotationTitles(place.name == nil ? .hidden : .automatic)
                }
                if enabled.contains(.dutyPharmacy) {
                    ForEach(duty ?? []) { place in
                        Annotation(place.displayName, coordinate: place.coordinate, anchor: .bottom) {
                            DutyPin { selection = place }
                        }
                        .annotationTitles(.visible)
                    }
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }
            .safeAreaInset(edge: .top) { filterBar }
            .overlay(alignment: .bottomTrailing) {
                Text("© OpenStreetMap katkıcıları")
                    .font(.caption2).padding(4)
                    .background(.ultraThinMaterial, in: .rect(cornerRadius: 4))
                    .padding(.trailing, 8).padding(.bottom, 4)
            }
            .overlay {
                if places.isEmpty {
                    if failed {
                        Button("Yerler yüklenemedi, tekrar dene") { Task { await load() } }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .sheet(item: $outageSelection) { o in
                VStack(alignment: .leading, spacing: 12) {
                    Label("Planlı \(o.kind.title.lowercased()) kesintisi", systemImage: o.kind.symbol)
                        .font(.subheadline).foregroundStyle(.secondary)
                    OutageRow(outage: o)
                    if !o.streets.isEmpty {
                        Text(o.streets.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                            .lineLimit(4)
                    }
                    Spacer()
                }
                .padding()
                .presentationDetents([.height(230)])
            }
            .sheet(item: $selection) { place in
                PlaceSheet(place: place)
                    .presentationDetents([.height(place.phone == nil ? 200 : 230)])
            }
            .navigationTitle("Harita")
            .navigationBarTitleDisplayMode(.inline)
            .task { if places.isEmpty { await load() } }
            .task { if duty == nil { await loadDuty() } }
            .task { outages = await OutageStore.load() ?? outages }
            .onAppear { CLLocationManager().requestWhenInUseAuthorization() }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { showOutages.toggle() } label: {
                    Label("Kesinti \(outages.map { "\($0.filter { $0.polygon != nil }.count)" } ?? "…")",
                          systemImage: "bolt.slash.fill")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(showOutages ? powerFill : Theme.card, in: .capsule)
                        .foregroundStyle(showOutages ? .white : .primary)
                }
                .accessibilityAddTraits(showOutages ? .isSelected : [])
                ForEach(PlaceKind.allCases) { kind in
                    let on = enabled.contains(kind)
                    let count = kind == .dutyPharmacy && duty == nil
                        ? "…" : "\(all.filter { $0.kind == kind }.count)"
                    Button {
                        if on { enabled.remove(kind) } else { enabled.insert(kind) }
                    } label: {
                        Label("\(kind.title) \(count)", systemImage: kind.symbol)
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(on ? color(kind) : Theme.card, in: .capsule)
                            .foregroundStyle(on ? .white : .primary)
                    }
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }

    /// Pins and active chips carry white glyphs, so they keep the deep palette in dark mode too.
    private func color(_ kind: PlaceKind) -> Color {
        switch kind {
        case .beach: Color(hex: 0x4B4A47)     // grey magnetic sand
        case .park: Color(hex: 0x3E7D4F)
        case .playground: Color(hex: 0xC4552A)
        case .toilets: Color(hex: 0x2E8C99)
        case .dutyPharmacy: pharmacyFill
        case .pharmacy: Color(hex: 0xA8616B)
        case .parking: Color(hex: 0x0B4F5E)
        case .fuel: Color(hex: 0x8C6E4E)
        case .sight: Color(hex: 0x8A5A2B)
        }
    }

    private func load() async {
        failed = false
        do { places = try await PlacesService.places() } catch { failed = true }
    }

    private func loadDuty() async {
        guard let list = try? await PharmacyService.onDuty(), !Task.isCancelled else { return }
        duty = list.compactMap { p in
            guard let lat = p.latitude, let lon = p.longitude else { return nil }
            return Place(id: "duty/\(p.id)", kind: .dutyPharmacy, name: p.name,
                         latitude: lat, longitude: lon,
                         detail: [p.shift.map { "\($0) nöbetçi" }, p.note ?? p.address]
                             .compactMap { $0 }.joined(separator: " · "),
                         phone: p.phone)
        }
    }
}

private struct PlaceSheet: View {
    let place: Place

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(place.kind.title, systemImage: place.kind.symbol)
                .font(.subheadline).foregroundStyle(.secondary)
            Text(place.displayName).font(.title2.bold())
            if let detail = place.detail { Text(detail).font(.subheadline) }
            HStack(spacing: 10) {
            if let phone = place.phone,
               let url = URL(string: "tel:" + phone.filter { $0.isNumber || $0 == "+" }) {
                Link(destination: url) {
                    Label("Ara", systemImage: "phone.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(pharmacyFill)
            }
            Button {
                let item: MKMapItem
                if #available(iOS 26, *) {
                    item = MKMapItem(location: CLLocation(latitude: place.latitude, longitude: place.longitude),
                                     address: nil)
                } else {
                    item = MKMapItem(placemark: MKPlacemark(coordinate: place.coordinate))
                }
                item.name = place.displayName
                item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
            } label: {
                Label("Yol tarifi", systemImage: "figure.walk")
                    .frame(maxWidth: place.phone == nil ? nil : .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(place.phone == nil ? Theme.sea : Theme.shallow)
            }
            .font(.subheadline.weight(.semibold))
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small round pin for ordinary places.
private struct PlacePin: View {
    let symbol: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color, in: .circle)
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
    }
}

/// Big red pin for tonight's pharmacies, with a soft halo.
private struct DutyPin: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(pharmacyFill.opacity(0.25)).frame(width: 58, height: 58)
                Circle().fill(pharmacyFill).frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                Image(systemName: "cross.case.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Nöbetçi eczane")
    }
}
