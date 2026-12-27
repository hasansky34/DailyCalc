import SwiftUI

struct HistoryView: View {
    private struct MonthGroup {
        var month: Month
        var days: [DaySummary]
    }

    @Environment(AppModel.self) private var model
    let ledger: Ledger
    @State private var search = ""

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    ForEach(months, id: \.month) { group in
                        Section {
                            ForEach(group.days, id: \.day) { day in
                                NavigationLink(value: day.day) { row(day) }
                            }
                        } header: {
                            AmountRow {
                                Text(group.month.nameWithYear)
                            } trailing: {
                                Text(total(group.month)).fontWeight(.regular)
                            }
                        }
                    }
                } else {
                    ForEach(matches) { purchase in
                        Button {
                            model.open(.purchase(purchase.id))
                        } label: {
                            LabeledContent {
                                Text(currency.string(purchase.amount)).monospacedDigit()
                            } label: {
                                Text(purchase.displayName)
                                Text(purchase.day.name(today: model.today))
                            }
                            .foregroundStyle(Color.primary)
                        }
                    }
                }
            }
            .overlay {
                if !search.isEmpty && matches.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("History")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(for: Day.self) { DayView(ledger: ledger, day: $0) }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Shops")
        }
    }

    private func row(_ day: DaySummary) -> some View {
        LabeledContent {
            Text(day.day == model.today && day.left >= 0
                 ? "\(currency.string(day.left)) left"
                 : currency.string(day.left, signed: true))
                .monospacedDigit()
                .foregroundStyle(day.left < 0 ? Color.overLimit : Color.secondary)
        } label: {
            Text(day.day.name(today: model.today))
            Text(subtitle(day))
        }
    }

    private func subtitle(_ day: DaySummary) -> String {
        let added = ledger.moneyAdded(on: day.day).reduce(0) { $0 + $1.amount }
        let spent = "\(currency.string(day.spent)) spent"
        return added > 0 ? "\(spent), \(currency.string(added)) added" : spent
    }

    private var months: [MonthGroup] {
        let days = ledger.days(through: model.today)
        return Dictionary(grouping: days) { $0.day.month }
            .map { MonthGroup(month: $0.key, days: Array($0.value.reversed())) }
            .sorted { $0.month > $1.month }
    }

    private func total(_ month: Month) -> String {
        let summary = ledger.summary(of: month, today: model.today)
        return "\(currency.string(summary.spent)) of \(currency.string(summary.limit))"
    }

    private var matches: [Purchase] {
        ledger.purchases
            .filter { $0.shop.localizedStandardContains(search) }
            .sorted { ($0.day, $0.addedAt) > ($1.day, $1.addedAt) }
    }

    private var currency: Currency { ledger.currency }
}

/// How one day's number came about.
struct DayView: View {
    @Environment(AppModel.self) private var model
    let ledger: Ledger
    let day: Day

    var body: some View {
        let summary = ledger.summary(of: day)
        let parts = ledger.parts(on: day)

        List {
            Section {
                amountRow("Limit", summary.limit)
                if summary.carriedIn != 0 { amountRow("From the day before", summary.carriedIn, signed: true) }
                if summary.spreadIn > 0 { amountRow("Spread from earlier", summary.spreadIn, signed: true) }
                if summary.returned > 0 { amountRow("Back from goals", summary.returned, signed: true) }
                if summary.fromExtra > 0 { amountRow("From extra money", summary.fromExtra, signed: true) }
                amountRow("Spent", -summary.spent)
                amountRow("Left", summary.left).fontWeight(.semibold)
            }
            if !parts.isEmpty {
                Section("Purchases") {
                    ForEach(parts) { PartRow(part: $0, currency: ledger.currency) }
                }
            }
            AddedMoneySection(day: day, ledger: ledger)
            if day < model.today && summary.left != 0 {
                Section("What happened to it") {
                    Text(outcome(summary))
                    if summary.left > 0 && ledger.canChangeDecision(for: day) {
                        Button("Change") { model.open(.leftover(day)) }
                    }
                }
            }
        }
        .navigationTitle(day.name(today: model.today))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func amountRow(_ title: String, _ amount: Int, signed: Bool = false) -> some View {
        LabeledContent(title) {
            Text(ledger.currency.string(amount, signed: signed)).monospacedDigit()
        }
    }

    private func outcome(_ summary: DaySummary) -> String {
        let currency = ledger.currency
        guard summary.left > 0 else { return "The minus carried over to the next day." }
        guard let decision = ledger.decision(for: day) else { return "It was added to the next day." }
        switch decision.choice {
        case .keep:
            return "It was added to the next day."
        case .spread(let days):
            return "\(currency.string(decision.amount)) was spread over \(dayCount(days))."
        case .extra:
            return "\(currency.string(decision.amount)) went to your extra money."
        case .goal(let id):
            let name = ledger.goals.first { $0.id == id }?.name ?? "a deleted goal"
            return "\(currency.string(decision.amount)) went to \(name)."
        }
    }
}
