import Foundation
import UserNotifications

/// Every notification that the app sends.
enum Notifier {
    private static var center: UNUserNotificationCenter { .current() }
    private static let morningIDs = (0...7).map { "morning-\($0)" }

    static func askPermission() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    static func isDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    // MARK: Sent right away

    static func sendOverLimit(_ purchase: Purchase, left: Int, currency: Currency) async {
        let shop = purchase.shop.isEmpty ? "Your last purchase" : purchase.shop
        await send(
            id: "over-\(purchase.id)",
            title: "\(currency.string(-left)) over today",
            body: "\(shop) was \(currency.string(purchase.amount)). Tap to split it over a few days.",
            info: ["open": "purchase", "id": purchase.id.uuidString])
    }

    static func sendMissingAmount(shop: String) async {
        await send(
            id: "missing-\(UUID())",
            title: "How much did you pay?",
            body: shop.isEmpty
                ? "An Apple Pay purchase came in without an amount. Tap to add it."
                : "Your purchase at \(shop) came in without an amount. Tap to add it.",
            info: ["open": "add", "shop": shop])
    }

    static func sendWarning(_ kind: SentWarning.Kind, month: MonthSummary, today: Day, currency: Currency) async {
        let name = month.month.name
        switch kind {
        case .aheadOfPace:
            let spent = Int((Double(month.spentToDate) / Double(month.limit) * 100).rounded())
            let passed = Int((Double(today.components.day) / Double(month.month.dayCount) * 100).rounded())
            await send(
                id: "month-pace",
                title: "\(spent)% of \(name)’s limit is spent",
                body: "\(passed)% of the month has passed. You have \(currency.string(month.left)) left.",
                info: [:])
        case .limitReached:
            await send(
                id: "month-limit",
                title: "You’ve reached \(name)’s limit",
                body: "\(currency.string(month.spent)) of \(currency.string(month.limit)) is spent, counting split purchases.",
                info: [:])
        }
    }

    private static func send(id: String, title: String, body: String, info: [String: String]) async {
        try? await center.add(UNNotificationRequest(
            identifier: id, content: content(title: title, body: body, info: info), trigger: nil))
    }

    // MARK: Morning question

    /// Plans the next mornings again after every change. Each amount assumes that nothing more is bought,
    /// and any purchase plans them again, so the amount is right when the notification arrives.
    static func scheduleMornings(_ ledger: Ledger, today: Day) {
        center.removePendingNotificationRequests(withIdentifiers: morningIDs)
        if ledger.openQuestion(today: today) == nil {
            center.removeDeliveredNotifications(withIdentifiers: morningIDs)
        }
        guard ledger.asksEachMorning else { return }

        for (offset, id) in morningIDs.enumerated() {
            let morning = today + offset
            let time = morning.date(hour: ledger.morningHour, minute: ledger.morningMinute)
            guard time > Date(), let question = ledger.openQuestion(today: morning) else { continue }
            let parts = morning.components
            let when = DateComponents(
                year: parts.year, month: parts.month, day: parts.day,
                hour: ledger.morningHour, minute: ledger.morningMinute)
            center.add(UNNotificationRequest(
                identifier: id,
                content: content(
                    title: "\(ledger.currency.string(question.left)) left from yesterday",
                    body: "It’s added to today. Tap to spread it or put it into a goal instead.",
                    info: ["open": "leftover", "day": question.day.description]),
                trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }

    // MARK: Cleaning up

    static func removeOverLimit(_ id: UUID) {
        center.removeDeliveredNotifications(withIdentifiers: ["over-\(id)"])
    }

    static func removeAll() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    // MARK: Tapping

    static func sheet(from info: [AnyHashable: Any]) -> Sheet? {
        switch info["open"] as? String {
        case "purchase":
            return (info["id"] as? String).flatMap { UUID(uuidString: $0) }.map { .purchase($0) }
        case "leftover":
            return (info["day"] as? String).flatMap { Day($0) }.map { .leftover($0) }
        case "add":
            return .newPurchase(shop: info["shop"] as? String ?? "")
        default:
            return nil
        }
    }

    private static func content(title: String, body: String, info: [String: String]) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = info
        return content
    }
}
