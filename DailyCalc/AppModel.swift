import Foundation
import Observation
import WidgetKit

/// The screens that open on top of the tabs.
enum Sheet: Identifiable, Equatable {
    case newPurchase(shop: String)
    case purchase(UUID)
    case addedMoney(UUID)
    case leftover(Day)
    case newGoal
    case editGoal(UUID)
    case boughtGoal(UUID)
    case settings
    case applePayGuide

    var id: String {
        switch self {
        case .newPurchase: "newPurchase"
        case .purchase(let id): "purchase-\(id)"
        case .addedMoney(let id): "addedMoney-\(id)"
        case .leftover(let day): "leftover-\(day)"
        case .newGoal: "newGoal"
        case .editGoal(let id): "editGoal-\(id)"
        case .boughtGoal(let id): "boughtGoal-\(id)"
        case .settings: "settings"
        case .applePayGuide: "applePayGuide"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var ledger: Ledger?
    private(set) var today = Day.today
    private(set) var loadError: String?
    var sheet: Sheet?
    var saveError: String?

    private init() {
        load()
    }

    /// Called when the app comes to the front and at midnight.
    func refresh() {
        if loadError != nil { load() }
        updateToday()
        if let ledger { Notifier.scheduleMornings(ledger, today: today) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    func open(_ sheet: Sheet) {
        guard let ledger else { return }
        if case .purchase(let id) = sheet, !ledger.purchases.contains(where: { $0.id == id }) { return }
        self.sheet = sheet
    }

    func start(with ledger: Ledger) {
        store(ledger)
    }

    func change(_ edit: (inout Ledger, Day) -> Void) {
        guard var copy = ledger else { return }
        updateToday()
        edit(&copy, today)
        store(copy)
    }

    func savePurchase(_ purchase: Purchase) {
        change { $0.save(purchase, today: $1) }
        if let ledger, purchase.splitDays > 1 || ledger.summary(of: today).left >= 0 {
            Notifier.removeOverLimit(purchase.id)
        }
        Task { await sendDueWarning() }
    }

    func deletePurchase(_ id: UUID) {
        change { $0.deletePurchase(id, today: $1) }
        Notifier.removeOverLimit(id)
    }

    func eraseEverything() {
        do {
            try LedgerStore.delete()
            ledger = nil
            sheet = nil
            Notifier.removeAll()
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            saveError = error.localizedDescription
        }
    }

    /// Called by the Shortcuts automation after an Apple Pay tap. The app is usually closed at this point.
    func logApplePay(amountText: String, shop: String) async throws {
        if loadError != nil { load() }
        guard let ledger else { throw LogPurchaseError.notReady }
        updateToday()

        // Shortcuts sometimes passes an empty or zero amount, so ask instead of losing the purchase.
        guard let amount = ledger.currency.parse(amountText), amount > 0 else {
            await Notifier.sendMissingAmount(shop: shop)
            return
        }

        let purchase = Purchase(day: today, amount: amount, shop: shop, source: .applePay)
        saveError = nil
        change { $0.save(purchase, today: $1) }
        if saveError != nil { throw LogPurchaseError.notSaved }

        if let updated = self.ledger {
            let left = updated.summary(of: today).left
            if left < 0 { await Notifier.sendOverLimit(purchase, left: left, currency: updated.currency) }
        }
        await sendDueWarning()
    }

    private func sendDueWarning() async {
        guard let ledger, let kind = ledger.dueWarning(today: today) else { return }
        let month = ledger.summary(of: today.month, today: today)
        change { $0.sentWarnings.append(SentWarning(kind: kind, day: $1, limit: month.limit)) }
        await Notifier.sendWarning(kind, month: month, today: today, currency: ledger.currency)
    }

    private func load() {
        do {
            ledger = try LedgerStore.load()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
        updateToday()
    }

    private func updateToday() {
        let now = max(Day.today, ledger?.startDay ?? Day.today)
        if now != today { today = now }
    }

    private func store(_ new: Ledger) {
        do {
            try LedgerStore.save(new)
            ledger = new
            updateToday()
            Notifier.scheduleMornings(new, today: today)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
