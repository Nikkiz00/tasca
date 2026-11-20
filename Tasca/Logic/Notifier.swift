import Foundation
import SwiftData
import UserNotifications

enum Notifier {
    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func notifyNow(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    /// Ricrea tutte le notifiche programmate (promemoria ricorrenti e riepilogo settimanale).
    @MainActor
    static func reschedule(context: ModelContext) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let defaults = UserDefaults.standard
        let hour = defaults.integer(forKey: SettingsKeys.notificationHour)
        let cal = Calendar.current
        let now = Date()
        let recurrings = (try? context.fetch(FetchDescriptor<Recurring>())) ?? []

        if defaults.bool(forKey: SettingsKeys.recurringReminders) {
            var count = 0
            let horizon = cal.date(byAdding: .day, value: 60, to: now) ?? now
            for r in recurrings where !r.autoRecord {
                for date in r.upcomingDates(until: horizon, limitCount: 3) {
                    guard count < 50,
                          let fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: date),
                          fire > now else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "Da confermare: \(r.name)"
                    content.body = "Scade oggi (\(Money.format(r.amountCents))). Apri Tasca per registrarlo."
                    content.sound = .default
                    let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    let id = "rec-\(r.id.uuidString)-\(Int(fire.timeIntervalSince1970))"
                    center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger), withCompletionHandler: nil)
                    count += 1
                }
            }
        }

        if defaults.bool(forKey: SettingsKeys.weeklySummary),
           let monday = cal.nextDate(after: now, matching: DateComponents(hour: hour, minute: 0, weekday: 2), matchingPolicy: .nextTime),
           let weekEnd = cal.date(byAdding: .day, value: 7, to: monday) {
            let weekStart = cal.startOfDay(for: monday)
            var total = 0
            var count = 0
            for r in recurrings where r.kind == .expense {
                for d in r.upcomingDates(until: weekEnd, limitCount: 10) where d >= weekStart {
                    total += r.amountCents
                    count += 1
                }
            }
            let content = UNMutableNotificationContent()
            content.title = "La tua settimana"
            content.body = count == 0
                ? "Nessun pagamento ricorrente in arrivo questa settimana."
                : "\(count) pagament\(count == 1 ? "o" : "i") in arrivo questa settimana, per \(Money.format(total))."
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: monday)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: "weekly-summary", content: content, trigger: trigger), withCompletionHandler: nil)
        }
    }
}
