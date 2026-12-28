import UserNotifications

/// 每日练习提醒（本地通知，不需要服务器）。
enum ReminderScheduler {
    static let id = "tuno.daily-reminder"

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func schedule(minutes: Int, goal: Int) {
        let content = UNMutableNotificationContent()
        content.title = "音芽 · 今天练了吗"
        content.body = "每天 5 分钟，把音准练回来。今天的 \(goal) 关还在等你。"
        content.sound = .default
        var when = DateComponents()
        when.hour = minutes / 60
        when.minute = minutes % 60
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.add(request, withCompletionHandler: nil)
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
