import SwiftUI

struct GoalsView: View {
    @Environment(AppModel.self) private var model
    let ledger: Ledger

    var body: some View {
        NavigationStack {
            List {
                if !open.isEmpty {
                    Section {
                        ForEach(open) { goal in
                            NavigationLink(value: goal.id) {
                                GoalProgress(goal: goal, saved: ledger.saved(in: goal.id), currency: ledger.currency)
                            }
                        }
                    }
                }
                if !finished.isEmpty {
                    Section("Bought") {
                        ForEach(finished) { goal in
                            LabeledContent(goal.name) {
                                Text(goal.finishedOn?.name(today: model.today) ?? "")
                            }
                            .swipeActions(allowsFullSwipe: false) {
                                Button("Delete", role: .destructive) { model.change { $0.deleteGoal(goal.id, today: $1) } }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if ledger.goals.isEmpty {
                    ContentUnavailableView {
                        Label("No goals yet", systemImage: "target")
                    } description: {
                        Text("Name something you want to buy. To save for it, open a finished day in History and tap Save it for a goal.")
                    } actions: {
                        Button("New goal") { model.open(.newGoal) }
                            .buttonStyle(.glassProminent)
                            .controlSize(.large)
                    }
                }
            }
            .navigationTitle("Goals")
            .toolbarTitleDisplayMode(.inlineLarge)
            .contentMargins(.top, 12, for: .scrollContent)
            .navigationDestination(for: UUID.self) { id in
                if let goal = ledger.goals.first(where: { $0.id == id }) { GoalView(ledger: ledger, goal: goal) }
            }
            .toolbar {
                // In words, because the round + below adds a purchase. The empty screen has its own button.
                if !ledger.goals.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("New goal") { model.open(.newGoal) }
                    }
                }
            }
        }
    }

    private var open: [Goal] { ledger.goals.filter { $0.finishedOn == nil } }
    private var finished: [Goal] { ledger.goals.filter { $0.finishedOn != nil } }
}

private struct GoalProgress: View {
    let goal: Goal
    let saved: Int
    let currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(goal.name)
            ProgressView(value: goal.price > 0 ? min(Double(max(saved, 0)) / Double(goal.price), 1) : 0)
                .accessibilityHidden(true)
            Text("\(currency.string(saved)) of \(currency.string(goal.price)) saved")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct GoalView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var asksToDelete = false
    let ledger: Ledger
    let goal: Goal

    init(ledger: Ledger, goal: Goal) {
        self.ledger = ledger
        self.goal = goal
    }

    var body: some View {
        List {
            Section {
                GoalProgress(goal: goal, saved: saved, currency: ledger.currency)
            }
            Section {
                Button("I bought it") { model.open(.boughtGoal(goal.id)) }
            }
            if !deposits.isEmpty {
                Section("Saved") {
                    ForEach(deposits, id: \.day) { deposit in
                        LabeledContent("Left from \(deposit.day.date.formatted(.dateTime.day().month(.abbreviated)))") {
                            Text(ledger.currency.string(deposit.amount, signed: true)).monospacedDigit()
                        }
                    }
                }
            }
            Section {
                Button("Delete goal", role: .destructive) { asksToDelete = true }
                    .confirmationDialog("Delete \(goal.name)?", isPresented: $asksToDelete, titleVisibility: .visible) {
                        Button("Delete goal", role: .destructive) {
                            dismiss()
                            model.change { $0.deleteGoal(goal.id, today: $1) }
                        }
                    } message: {
                        if saved > 0 { Text("The \(ledger.currency.string(saved)) you saved is added to today.") }
                    }
            }
        }
        .navigationTitle(goal.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { model.open(.editGoal(goal.id)) }
            }
        }
    }

    private var saved: Int { ledger.saved(in: goal.id) }
    private var deposits: [LeftoverDecision] {
        ledger.decisions.filter { $0.choice == .goal(goal.id) }.sorted { $0.day > $1.day }
    }
}

struct GoalForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let currency: Currency
    let goal: Goal?
    let onSave: (UUID) -> Void
    @State private var name: String
    @State private var price: Int

    init(currency: Currency, goal: Goal?, onSave: @escaping (UUID) -> Void = { _ in }) {
        self.currency = currency
        self.goal = goal
        self.onSave = onSave
        _name = State(initialValue: goal?.name ?? "")
        _price = State(initialValue: goal?.price ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What are you saving for?", text: $name)
                    MoneyField(title: "Price", amount: $price, currency: currency)
                } footer: {
                    if !canSave { Text("Enter a name and a price to save.") }
                }
            }
            .interactiveDismissDisabled(name != (goal?.name ?? "") || price != (goal?.price ?? 0))
            .navigationTitle(goal == nil ? "New goal" : "Edit goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save).disabled(!canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var canSave: Bool { !trimmedName.isEmpty && price > 0 }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        var saved = goal ?? Goal(name: "", price: 0)
        saved.name = trimmedName
        saved.price = price
        model.change { ledger, _ in
            if let index = ledger.goals.firstIndex(where: { $0.id == saved.id }) {
                ledger.goals[index] = saved
            } else {
                ledger.goals.append(saved)
            }
        }
        onSave(saved.id)
        dismiss()
    }
}

/// Finishes a goal. An Apple Pay tap may have logged the purchase already, so it can be picked from the list.
struct BoughtGoalView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ledger: Ledger
    let goal: Goal
    @State private var purchaseID: UUID? = nil
    @State private var price: Int

    init(ledger: Ledger, goal: Goal) {
        self.ledger = ledger
        self.goal = goal
        _price = State(initialValue: goal.price)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Purchase", selection: $purchaseID) {
                        Text("Not logged yet").tag(UUID?.none)
                        ForEach(recent) { purchase in
                            Text("\(purchase.displayName), \(currency.string(purchase.amount))").tag(Optional(purchase.id))
                        }
                    }
                    if purchaseID == nil {
                        MoneyField(title: "Price", amount: $price, currency: currency)
                    }
                } footer: {
                    Text(cost == 0
                         ? "Enter the price to finish the goal."
                         : "If Apple Pay already logged it, choose it here so it isn’t counted twice.")
                }
                Section {
                    amountRow("Paid from the goal", min(saved, cost))
                    if cost > saved { amountRow("Counts as today’s spending", cost - saved) }
                    if saved > cost { amountRow("Goes back to today", saved - cost) }
                }
            }
            .navigationTitle(goal.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: finish).disabled(cost == 0)
                }
            }
        }
    }

    private func amountRow(_ title: String, _ amount: Int) -> some View {
        LabeledContent(title) { Text(currency.string(amount)).monospacedDigit() }
    }

    private var currency: Currency { ledger.currency }
    private var saved: Int { max(ledger.saved(in: goal.id), 0) }
    private var cost: Int { recent.first { $0.id == purchaseID }?.amount ?? price }

    private var recent: [Purchase] {
        ledger.purchases
            .filter { $0.goalID == nil && model.today - $0.day <= 14 }
            .sorted { $0.addedAt > $1.addedAt }
    }

    private func finish() {
        var bought: Purchase?
        model.change { bought = $0.buy(goal.id, price: price, purchaseID: purchaseID, today: $1) }
        // When the savings didn't cover it and today is over the limit, offer to split the rest.
        if let bought, let ledger = model.ledger, bought.charged > 0, ledger.summary(of: model.today).left < 0 {
            model.open(.purchase(bought.id))
        } else {
            dismiss()
        }
    }
}
