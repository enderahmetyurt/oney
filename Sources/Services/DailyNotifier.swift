import Foundation
import UserNotifications

/// Ezan and morning sea notifications, all scheduled on the phone (no server).
/// iOS keeps at most 64 pending notifications per app, so only the next few days are queued;
/// opening the app or a background refresh tops them up.
enum DailyNotifier {
    static let ezanKey = "notify.ezan"          // comma-separated Prayer raw values
    static let seaKey = "notify.sea"
    static let seaHourKey = "notify.sea.hour"   // 0–23, default 8
    private static let ezanPrefix = "ezan/"
    private static let seaPrefix = "sea/"

    static var ezanPrayers: Set<Prayer> {
        Set((UserDefaults.standard.string(forKey: ezanKey) ?? "").split(separator: ",").compactMap { Prayer(rawValue: String($0)) })
    }
    static var seaOn: Bool { UserDefaults.standard.bool(forKey: seaKey) }
    static var seaHour: Int { UserDefaults.standard.object(forKey: seaHourKey) as? Int ?? 8 }

    static var anyOn: Bool { !ezanPrayers.isEmpty || seaOn || (OutagePrefs.alertsOn && OutagePrefs.neighbourhood != nil) }

    /// Fire-and-forget refresh that outlives the screen that asked for it
    /// (a view's task is cancelled when the user navigates away).
    static func refreshInBackground() {
        Task.detached(priority: .utility) { await refresh() }
    }

    /// Re-queues everything from fresh data. Safe to call often.
    static func refresh() async {
        async let e: Void = scheduleEzan()
        async let s: Void = scheduleSea()
        _ = await (e, s)
    }

    static func scheduleEzan() async {
        let center = UNUserNotificationCenter.current()
        let chosen = ezanPrayers
        guard !chosen.isEmpty, await allowed() else { await remove(prefix: ezanPrefix); return }
        // Fetch first; only replace the queue when there is something to put in it.
        let days = await PrayerService.days()
        guard !days.isEmpty else { return }
        await remove(prefix: ezanPrefix)
        // Keep well under the 64 limit, leaving room for outage and sea alerts.
        let dayCount = max(1, min(7, 45 / chosen.count))
        for d in days.prefix(dayCount + 1) {
            for p in Prayer.allCases where chosen.contains(p) {
                guard let t = d.time(p), t > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = p.hasEzan ? "\(p.title) ezanı" : "Güneş doğuyor"
                content.body = "Ünye · \(Outage.hm.string(from: t))"
                content.sound = .default
                content.userInfo = ["link": "oney://namaz"]
                let at = Calendar.istanbul.dateComponents(in: .istanbul, from: t)
                try? await center.add(UNNotificationRequest(
                    identifier: ezanPrefix + "\(p.rawValue)/\(Int(t.timeIntervalSince1970))",
                    content: content, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: false)))
            }
        }
    }

    static func scheduleSea() async {
        let center = UNUserNotificationCenter.current()
        guard seaOn, await allowed() else { await remove(prefix: seaPrefix); return }
        // A failed or cancelled fetch keeps the notifications already queued.
        guard let days = try? await WeatherService.seaForecast(), !days.isEmpty else { return }
        await remove(prefix: seaPrefix)
        for d in days {
            guard let at = Calendar.istanbul.date(byAdding: .hour, value: seaHour, to: d.date), at > .now else { continue }
            let content = UNMutableNotificationContent()
            content.title = d.seaState
            var body = "Dalga en çok \(d.maxWave.formatted(.number.precision(.fractionLength(1)))) m"
            if let w = d.waterTemperature { body += " · su \(Int(w.rounded()))°" }
            content.body = body
            content.sound = .default
            content.userInfo = ["link": "oney://bugun"]
            let comps = Calendar.istanbul.dateComponents(in: .istanbul, from: at)
            try? await center.add(UNNotificationRequest(
                identifier: seaPrefix + "\(Int(d.date.timeIntervalSince1970))",
                content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }

    static func allowed() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        return s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
    }

    private static func remove(prefix: String) async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}
