import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var path: [Day] = []
    @State private var shown: Month?
    @State private var isSearching = false
    let ledger: Ledger

    init(ledger: Ledger) {
        self.ledger = ledger
        _shown = State(initialValue: AppModel.shared.today.month)
    }

    var body: some View {
        let days = Dictionary(grouping: ledger.knownDays(through: model.today)) { $0.day.month }

        NavigationStack(path: $path) {
            List {
                Section {
                    PageHeader("History") {
                        Button("Search", systemImage: "magnifyingglass") { isSearching = true }
                            .labelStyle(.iconOnly)
                            .buttonBorderShape(.circle)
                    }
                    graph(days)
                        .glassRows()
                }

                Section {
                    ForEach((days[month] ?? []).reversed(), id: \.day) { day in
                        NavigationLink(value: day.day) { row(day) }
                    }
                }
                .glassRows()
            }
            .listStyle(.insetGrouped)
            .contentMargins(.top, 0, for: .scrollContent)
            .glassPage("History")
            .navigationDestination(for: Day.self) { DayView(ledger: ledger, day: $0) }
            .navigationDestination(isPresented: $isSearching) { SearchView(ledger: ledger) }
        }
    }

    // MARK: The month

    private func graph(_ days: [Month: [DaySummary]]) -> some View {
        let summary = ledger.summary(of: month, today: model.today)
        let months = days.keys.sorted()

        return VStack(spacing: 12) {
            HStack {
                step("Earlier month", "chevron.left", to: months.last { $0 < month })
                Spacer()
                Text(month.nameWithYear).font(.headline)
                Spacer()
                step("Later month", "chevron.right", to: months.first { $0 > month })
            }
            VStack(spacing: 2) {
                Text(currency.string(summary.spent))
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(summary.left < 0 ? Color.alert : Color.primary)
                Text(details(summary))
                    .font(.subheadline)
                    .foregroundStyle(Color.soft)
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)

            // Swipe for the other months.
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(months, id: \.self) { month in
                        DayChart(
                            days: days[month] ?? [], places: month.firstDay...month.lastDay, today: model.today,
                            currency: currency, style: .month, expected: expected(in: month)
                        ) { path.append($0) }
                            .padding(.top, 6)
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $shown)
            .defaultScrollAnchor(.trailing)
            .frame(height: 190)

            AmountRow {
                Text("Tap a day to open it")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.soft)
            } trailing: {
                ChartKey(showsOver: (days[month] ?? []).contains { $0.left < 0 })
            }
        }
        .padding(.vertical, 6)
    }

    private func step(_ title: LocalizedStringKey, _ image: String, to target: Month?) -> some View {
        Button {
            withAnimation { shown = target ?? shown }
        } label: {
            Label(title, systemImage: image)
                .labelStyle(.iconOnly)
                .fontWeight(.semibold)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(target == nil)
        // White text doesn't dim by itself when the button is off.
        .opacity(target == nil ? 0.3 : 1)
    }

    private func details(_ summary: MonthSummary) -> String {
        let spent = "spent of \(currency.string(summary.limit))"
        return summary.saved > 0 ? "\(spent), \(currency.string(summary.saved)) saved for goals" : spent
    }

    private func expected(in month: Month) -> Int? {
        let today = model.today
        return month == today.month && today < month.lastDay ? ledger.summary(of: today + 1).limit : nil
    }

    // MARK: The days

    private func row(_ day: DaySummary) -> some View {
        LabeledContent {
            Text(day.day == model.today && day.left >= 0
                 ? "\(currency.string(day.left)) left"
                 : currency.string(day.left, signed: true))
                .monospacedDigit()
                .fontWeight(day.left < 0 ? .semibold : .regular)
                .foregroundStyle(day.left < 0 ? Color.alert : Color.soft)
        } label: {
            Text(day.day.name(today: model.today))
            Text(subtitle(day))
                .foregroundStyle(Color.soft)
        }
    }

    private func subtitle(_ day: DaySummary) -> String {
        let added = ledger.moneyAdded(on: day.day).reduce(0) { $0 + $1.amount }
        let spent = "\(currency.string(day.spent)) spent"
        return added > 0 ? "\(spent), \(currency.string(added)) added" : spent
    }

    private var month: Month { shown ?? model.today.month }
    private var currency: Currency { ledger.currency }
}

/// Finds purchases by the name of the shop.
private struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var isSearching = true
    let ledger: Ledger

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    var body: some View {
        List {
            Section {
                ForEach(matches) { purchase in
                    Button {
                        model.open(.purchase(purchase.id))
                    } label: {
                        LabeledContent {
                            Text(ledger.currency.string(purchase.amount))
                                .monospacedDigit()
                                .foregroundStyle(Color.white)
                        } label: {
                            Text(purchase.displayName)
                                .foregroundStyle(Color.white)
                            Text(purchase.day.name(today: model.today))
                                .foregroundStyle(Color.soft)
                        }
                    }
                }
            }
            .glassRows()
        }
        .overlay {
            if ledger.purchases.isEmpty {
                ContentUnavailableView(
                    "No purchases yet", systemImage: "cart", description: Text("Tap + to add one."))
            } else if matches.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .listStyle(.insetGrouped)
        .glassSubpage("Search")
        .searchable(
            text: $search, isPresented: $isSearching,
            placement: .navigationBarDrawer(displayMode: .always), prompt: "Shops")
    }

    /// Everything, newest first, until you type a name.
    private var matches: [Purchase] {
        ledger.purchases
            .filter { search.isEmpty || $0.shop.localizedStandardContains(search) }
            .sorted { ($0.day, $0.addedAt) > ($1.day, $1.addedAt) }
    }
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
                // One piece of glass for the whole sum.
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 16) {
                        MoneyRing(fraction: share(summary.left, of: summary.available), lineWidth: 9)
                            .frame(width: 72, height: 72)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(summary.left < 0 ? "Over the limit" : "Left")
                                .font(.subheadline)
                                .foregroundStyle(Color.soft)
                            Text(ledger.currency.string(abs(summary.left)))
                                .font(.title.weight(.semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .foregroundStyle(summary.left < 0 ? Color.alert : Color.primary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Divider()
                    amountRow("Limit", summary.limit)
                    if summary.returned > 0 { amountRow("Back from goals", summary.returned, signed: true) }
                    if summary.fromExtra > 0 { amountRow("From extra money", summary.fromExtra, signed: true) }
                    amountRow("Spent", -summary.spent)
                }
                .padding(.vertical, 6)
            }
            .glassRows()
            if !parts.isEmpty {
                Section {
                    ForEach(parts) { PartRow(part: $0, currency: ledger.currency) }
                } header: {
                    GlassHeader("Purchases")
                }
                .glassRows()
            }
            AddedMoneySection(day: day, ledger: ledger)
            if day < model.today && summary.left != 0 {
                Section {
                    Text(outcome(summary))
                    if summary.left > 0 && ledger.canChangeDecision(for: day) {
                        Button("Save it for a goal") { model.open(.leftover(day)) }
                    }
                } header: {
                    GlassHeader("Where it went")
                }
                .glassRows()
            }
        }
        .listStyle(.insetGrouped)
        .glassSubpage(day.name(today: model.today))
    }

    private func amountRow(_ title: String, _ amount: Int, signed: Bool = false) -> some View {
        LabeledContent(title) {
            Text(ledger.currency.string(amount, signed: signed))
                .monospacedDigit()
                .foregroundStyle(Color.soft)
        }
    }

    private func outcome(_ summary: DaySummary) -> String {
        let currency = ledger.currency
        if summary.left < 0 { return "The days left in the month got a little less." }
        if let decision = ledger.decision(for: day), case .goal(let id) = decision.choice {
            let name = ledger.goals.first { $0.id == id }?.name ?? "a deleted goal"
            return "\(currency.string(decision.amount)) went to \(name)."
        }
        return day == day.month.lastDay
            ? "It became extra money, with everything else left of the month."
            : "It stayed in the month, so the days after it got a little more."
    }
}
