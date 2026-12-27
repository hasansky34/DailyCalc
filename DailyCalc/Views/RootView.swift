import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if let error = model.loadError {
                ContentUnavailableView {
                    Label("Your data couldn’t be opened", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Nothing has been deleted. \(error)")
                } actions: {
                    Button("Try again") { model.refresh() }
                }
            } else if let ledger = model.ledger {
                MainTabs(ledger: ledger)
            } else {
                WelcomeView()
            }
        }
        .sheet(item: $model.sheet) { sheet in
            if let ledger = model.ledger { SheetContent(sheet: sheet, ledger: ledger) }
        }
        .alert(
            "Couldn’t save",
            isPresented: Binding(get: { model.saveError != nil }, set: { if !$0 { model.saveError = nil } })
        ) {
            Button("OK") {}
        } message: {
            Text(model.saveError ?? "")
        }
    }
}

/// The floating bar, with a separate round + button that opens the number pad.
private struct MainTabs: View {
    private enum Screen { case today, history, goals, add }

    @Environment(AppModel.self) private var model
    @State private var screen = ["history": Screen.history, "goals": .goals][ProcessInfo.processInfo.environment["TAB"] ?? ""] ?? .today
    let ledger: Ledger

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    var body: some View {
        TabView(selection: $screen) {
            Tab("Today", systemImage: "sun.max", value: Screen.today) { TodayView(ledger: ledger) }
            Tab("History", systemImage: "calendar", value: Screen.history) { HistoryView(ledger: ledger) }
            Tab("Goals", systemImage: "target", value: Screen.goals) { GoalsView(ledger: ledger) }
            Tab("Add purchase", systemImage: "plus", value: Screen.add, role: addRole) {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            }
        }
        .task {
            switch ProcessInfo.processInfo.environment["SHEET"] {
            case "add": model.open(.newPurchase(shop: ""))
            case "split": if let p = ledger.purchases.first(where: { $0.splitDays > 1 }) { model.open(.purchase(p.id)) }
            case "leftover": model.open(.leftover(model.today - 1))
            case "settings": model.open(.settings)
            case "guide": model.open(.applePayGuide)
            default: break
            }
        }
        .onChange(of: screen) { old, new in
            // The + is a button, not a place: stay on the same screen and open the sheet.
            guard new == .add else { return }
            screen = old
            model.open(.newPurchase(shop: ""))
        }
    }

    /// iOS 27 has a role for the separate round button. On iOS 26 the search role gives the same shape.
    private var addRole: TabRole {
        #if compiler(>=6.4)
        if #available(iOS 27, *) { return .prominent }
        #endif
        return .search
    }
}

private struct SheetContent: View {
    @Environment(\.dismiss) private var dismiss
    let sheet: Sheet
    let ledger: Ledger

    var body: some View {
        switch sheet {
        case .newPurchase(let shop):
            PurchaseView(ledger: ledger, original: nil, shop: shop)
        case .purchase(let id):
            if let purchase = ledger.purchases.first(where: { $0.id == id }) {
                PurchaseView(ledger: ledger, original: purchase, shop: purchase.shop)
            }
        case .leftover(let day):
            LeftoverView(ledger: ledger, day: day)
        case .newGoal:
            GoalForm(currency: ledger.currency, goal: nil)
        case .editGoal(let id):
            GoalForm(currency: ledger.currency, goal: ledger.goals.first { $0.id == id })
        case .boughtGoal(let id):
            if let goal = ledger.goals.first(where: { $0.id == id }) {
                BoughtGoalView(ledger: ledger, goal: goal)
            }
        case .settings:
            SettingsView(ledger: ledger)
        case .applePayGuide:
            NavigationStack {
                ApplePayGuide()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(role: .close) { dismiss() }
                        }
                    }
            }
        }
    }
}
