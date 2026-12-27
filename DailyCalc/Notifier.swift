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

    static func sendSeventyPercent(_ month: MonthSummary, currency: Currency) async {
        let spent = Int((month.fraction * 100).rounded(.down))
        await send(
            id: "month-70",
            title: "\(spent)% of \(month.month.name)’s limit is spent",
            body: month.left >= 0
                ? "\(currency.string(month.spent)) of \(currency.string(month.limit)). You have \(currency.string(month.left)) left."
                : "\(currency.string(month.spent)) of \(currency.string(month.limit)). You’re \(currency.string(-month.left)) over.",
            info: [:])
    }

    private static func send(id: String, title: String, body: String, info: [String: String]) async {
        try? await center.add(UNNotificationRequest(
            identifier: id, content: content(title: title, body: body, info: info), trigger: nil))
    }

    // MARK: Cleaning up

    /// Version 1.1 asked about leftovers every morning. This takes back the questions it had planned.
    static func removeMorningQuestions() {
        center.removePendingNotificationRequests(withIdentifiers: morningIDs)
        center.removeDeliveredNotifications(withIdentifiers: morningIDs)
    }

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
