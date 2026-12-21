import BackgroundTasks
import Foundation
import UserNotifications

/// The user's own neighbourhood and alert switch, kept on the phone only.
enum OutagePrefs {
    static let neighbourhoodKey = "outages.neighbourhood"
    static let alertsKey = "outages.alerts"

    static var neighbourhood: String? {
        let v = UserDefaults.standard.string(forKey: neighbourhoodKey)
        return v?.isEmpty == false ? v : nil
    }
    static var alertsOn: Bool { UserDefaults.standard.bool(forKey: alertsKey) }
}

/// Local notifications for cuts in the user's neighbourhood. No server:
/// - a "new cut announced" alert when a background refresh finds one it has not seen,
/// - a reminder one hour before each cut, scheduled on the phone.
enum OutageNotifier {
    static let refreshTask = "com.example.oney.app.outages"
    private static let seenKey = "outages.seen"
    private static let reminderPrefix = "outage-reminder/"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Asks iOS to wake the app again in a few hours. iOS picks the actual time.
    static func scheduleRefresh() {
        guard DailyNotifier.anyOn else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: refreshTask)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: refreshTask)
        request.earliestBeginDate = .now.addingTimeInterval(3 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Background refresh: alert about new cuts, then top up ezan and sea notifications.
    static func backgroundCheck() async {
        scheduleRefresh()
        if OutagePrefs.alertsOn, OutagePrefs.neighbourhood != nil,
           let list = await OutageStore.load(maxAge: 60 * 60) {
            await sync(list, announceNew: true)
        }
        await DailyNotifier.refresh()
    }

    /// Brings reminders in line with the list. With `announceNew` false (app in front, the user sees the card)
    /// new cuts are only marked as seen.
    static func sync(_ outages: [Outage], announceNew: Bool) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(reminderPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)

        guard OutagePrefs.alertsOn, let home = OutagePrefs.neighbourhood else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let mine = outages.filter { $0.affects(home) && !$0.isOver }
        var seen = Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? [])

        for o in mine {
            if announceNew && !seen.contains(o.id) {
                let content = UNMutableNotificationContent()
                content.title = o.kind == .power ? "\(home): elektrik kesintisi" : "\(home): su kesintisi"
                content.body = "\(o.whenText) · \(o.reason)"
                content.sound = .default
                content.userInfo = ["link": "oney://kesinti?id=\(o.id)"]
                try? await center.add(UNNotificationRequest(identifier: "outage-new/\(o.id)", content: content, trigger: nil))
            }
            seen.insert(o.id)

            if let start = o.start, start.timeIntervalSinceNow > 3600 {
                let content = UNMutableNotificationContent()
                content.title = o.kind == .power ? "1 saat sonra elektrik kesilecek" : "1 saat sonra su kesilecek"
                content.body = "\(home) · \(o.whenText)"
                content.sound = .default
                content.userInfo = ["link": "oney://kesinti?id=\(o.id)"]
                let at = Calendar.istanbul.dateComponents(in: .istanbul, from: start.addingTimeInterval(-3600))
                let trigger = UNCalendarNotificationTrigger(dateMatching: at, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: reminderPrefix + o.id, content: content, trigger: trigger))
            }
        }
        // Forget ids that are no longer listed so the set does not grow forever.
        let live = Set(outages.map(\.id))
        UserDefaults.standard.set(Array(seen.intersection(live)), forKey: seenKey)
    }
}
