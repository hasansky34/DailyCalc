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
    @State private var screen = Screen.today
    let ledger: Ledger

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    var body: some View {
        TabView(selection: $screen) {
            Tab("Today", systemImage: "sun.max", value: Screen.today) { TodayView(ledger: ledger) }
            Tab("History", systemImage: "calendar", value: Screen.history) { HistoryView(ledger: ledger) }
            Tab("Goals", systemImage: "target", value: Screen.goals) { GoalsView(ledger: ledger) }
            Tab(value: Screen.add, role: addRole) {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            } label: {
                Label {
                    Text("Add")
                } icon: {
                    Image(uiImage: MainTabs.addSymbol)
                }
            }
        }
        .onChange(of: screen) { old, new in
            // The + is a button, not a place: stay on the same screen and open the sheet.
            guard new == .add else { return }
            screen = old
            model.open(.newPurchase(shop: ""))
        }
    }

    /// A white disc with the + cut out, so that the most used button stands out from the bar. It is drawn
    /// as a picture because the bar gives symbols colors of its own.
    private static let addSymbol: UIImage = {
        let size = CGSize(width: 40, height: 40)
        let disc = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(origin: .zero, size: size)).fill()
            context.cgContext.setBlendMode(.clear)
            UIBezierPath(roundedRect: CGRect(x: 10, y: 18, width: 20, height: 4), cornerRadius: 2).fill()
            UIBezierPath(roundedRect: CGRect(x: 18, y: 10, width: 4, height: 20), cornerRadius: 2).fill()
        }
        return disc.withRenderingMode(.alwaysOriginal)
    }()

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
        case .addedMoney(let id):
            if let money = ledger.addedMoney.first(where: { $0.id == id }) {
                AddedMoneyView(ledger: ledger, original: money)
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
