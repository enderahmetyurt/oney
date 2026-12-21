import SwiftUI
import UIKit
import UserNotifications

/// Shows outage alerts while the app is open and turns a tap into an oney:// link.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions { [.banner, .sound] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = response.notification.request.content.userInfo["link"] as? String,
              let url = URL(string: link) else { return }
        await MainActor.run { UIApplication.shared.open(url) }
    }
}

@main
struct OneyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    init() {
        // Large titles in hazelnut, inline titles in sea teal.
        let large = UIColor(Theme.hazel)
        let inline = UIColor(Theme.sea)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.largeTitleTextAttributes = [.foregroundColor: large,
            .font: UIFont.systemFont(ofSize: 34, weight: .bold).rounded]
        appearance.titleTextAttributes = [.foregroundColor: inline,
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold).rounded]
        let scrolled = UINavigationBarAppearance()
        scrolled.configureWithDefaultBackground()
        scrolled.largeTitleTextAttributes = appearance.largeTitleTextAttributes
        scrolled.titleTextAttributes = appearance.titleTextAttributes
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().standardAppearance = scrolled
        // Deep teal behind the white label in both modes (the light-on-dark teal is too pale for white text).
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0x1F / 255, green: 0x6F / 255, blue: 0x7B / 255, alpha: 1)
                : UIColor(Color(hex: 0x0B4F5E))
        }
        UISegmentedControl.appearance().setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.sea)
                .fontDesign(.rounded)
                .environment(\.locale, Locale(identifier: "tr_TR"))
        }
        .onChange(of: phase) { _, p in if p == .background { OutageNotifier.scheduleRefresh() } }
        // iOS wakes the app a few times a day; it decides when.
        .backgroundTask(.appRefresh(OutageNotifier.refreshTask)) { await OutageNotifier.backgroundCheck() }
    }
}

enum AppTab: Hashable { case today, city, map, explore }

struct RootView: View {
    @State private var tab: AppTab = .today
    @State private var todayPath = NavigationPath()

    var body: some View {
        TabView(selection: $tab) {
            Tab("Bugün", systemImage: "sun.horizon.fill", value: .today) { TodayView(path: $todayPath) }
            Tab("Şehir", systemImage: "newspaper.fill", value: .city) { CityFeedView() }
            Tab("Harita", systemImage: "map.fill", value: .map) { PlacesMapView() }
            Tab("Keşfet", systemImage: "binoculars.fill", value: .explore) { ExploreView() }
        }
        .onOpenURL(perform: open)
    }

    /// Links from widgets and notifications: oney://bugun, oney://eczane?id=…, oney://kesinti?id=…
    private func open(_ url: URL) {
        guard url.scheme == "oney" else { return }
        tab = .today
        todayPath = NavigationPath()
        let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "id" }?.value
        switch url.host {
        case "eczane": todayPath.append(PharmacyRoute(selected: id))
        case "kesinti": todayPath.append(OutageRoute(selected: id))
        case "namaz": todayPath.append(DailyRoute.prayer)
        default: break
        }
    }
}

extension UIFont {
    var rounded: UIFont {
        guard let d = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: d, size: pointSize)
    }
}
