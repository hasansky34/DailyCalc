import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path: [Day] = []
    @State private var heroHeight: CGFloat = 270
    let ledger: Ledger

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    var body: some View {
        let today = model.today
        let summary = ledger.summary(of: today)
        let parts = ledger.parts(on: today)

        NavigationStack(path: $path) {
            List {
                Section {
                    hero(summary)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heroHeight = $0 }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if let biggest = ledger.purchaseToSplit(today: today) {
                    Section {
                        Button {
                            model.open(.purchase(biggest.id))
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Split \(biggest.displayName), \(currency.string(biggest.charged))")
                                    .fontWeight(.semibold)
                                    .lineLimit(1)
                                Text("Otherwise it lowers all the days left this month.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listRowBackground(Color.card)
                }

                Section {
                    MonthRow(
                        summary: ledger.summary(of: today.month, today: today),
                        nextLimit: today == today.month.lastDay ? nil : ledger.summary(of: today + 1).limit,
                        currency: currency)
                }
                .listRowBackground(Color.card)

                // One bar on its own says nothing, so the graph starts on the second day.
                if today > ledger.startDay {
                    Section { week(today) }
                        .listRowBackground(Color.card)
                }

                Section("Purchases") {
                    if parts.isEmpty {
                        Text("Nothing yet today")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(parts) { PartRow(part: $0, currency: currency) }
                }
                .listRowBackground(Color.card)

                AddedMoneySection(day: today, ledger: ledger)

                let coming = comingDays(after: today)
                if !coming.isEmpty {
                    Section("Coming days") {
                        ForEach(coming, id: \.day) { day in
                            LabeledContent {
                                Text(currency.string(day.left))
                                    .monospacedDigit()
                            } label: {
                                Text(day.day.name(today: today))
                                Text("\(currency.string(day.spent)) taken by split purchases")
                            }
                        }
                    }
                    .listRowBackground(Color.card)
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(12)
            .contentMargins(.top, 0, for: .scrollContent)
            .heroPage("Today", height: heroHeight, isOver: summary.left < 0)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { model.open(.settings) }
                }
            }
            .navigationDestination(for: Day.self) { DayView(ledger: ledger, day: $0) }
        }
    }

    private var currency: Currency { ledger.currency }

    // MARK: The ring

    private func hero(_ summary: DaySummary) -> some View {
        VStack(spacing: 10) {
            if typeSize.isAccessibilitySize {
                // Very large text doesn't fit in a ring.
                VStack(spacing: 10) {
                    amount(summary)
                    MoneyBar(fraction: share(summary.left, of: summary.available), color: .white)
                }
            } else {
                amount(summary)
                    .padding(32)
                    .frame(width: 236, height: 236)
                    .background {
                        MoneyRing(
                            fraction: share(summary.left, of: summary.available), lineWidth: 17,
                            color: .white, track: .white.opacity(0.28))
                    }
            }
            if let note = note(summary) {
                Text(note)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            if summary.extraLeft > 0 {
                Text("+ \(currency.string(summary.extraLeft)) extra money")
                    .font(.headline)
            }
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .padding(.bottom, 22)
        .accessibilityElement(children: .combine)
    }

    private func amount(_ summary: DaySummary) -> some View {
        VStack(spacing: 5) {
            if summary.left < 0 {
                Label("Over today’s limit", systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.semibold))
            } else {
                Text("Left today")
                    .font(.subheadline.weight(.semibold))
            }
            Text(currency.string(summary.left))
                .font(.system(size: 50, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.default, value: summary.left)
            Text(summary.available > 0
                 ? "of \(currency.string(summary.available))"
                 : "\(currency.string(summary.spent)) spent")
                .font(.subheadline)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }

    /// Where today's amount comes from, when it is more than the normal limit.
    private func note(_ summary: DaySummary) -> String? {
        guard summary.available != summary.limit else { return nil }
        var pieces = ["\(currency.string(summary.limit)) limit"]
        if summary.returned > 0 { pieces.append("\(currency.string(summary.returned, signed: true)) back from goals") }
        if summary.fromExtra > 0 { pieces.append("\(currency.string(summary.fromExtra, signed: true)) from extra money") }
        return pieces.joined(separator: ", ")
    }

    // MARK: The week

    private func week(_ today: Day) -> some View {
        let days = ledger.days(through: today).suffix(7)
        return VStack(alignment: .leading, spacing: 14) {
            AmountRow {
                Text("Last 7 days").font(.headline)
            } trailing: {
                ChartKey(showsOver: days.contains { $0.left < 0 })
            }
            DayChart(
                days: Array(days), places: (today - 6)...today, today: today, currency: currency, style: .week
            ) { path.append($0) }
                .frame(height: 150)
        }
        .padding(.vertical, 6)
    }

    private func comingDays(after today: Day) -> [DaySummary] {
        let days = ledger.days(through: today + 60).filter { $0.day > today && $0.spent > 0 }
        return Array(days.prefix(7))
    }
}

private struct MonthRow: View {
    let summary: MonthSummary
    /// What each day gets from tomorrow, or nil on the last day of the month.
    let nextLimit: Int?
    let currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AmountRow {
                Text(summary.month.name).font(.headline)
            } trailing: {
                Text(summary.left >= 0 ? "\(currency.string(summary.left)) left" : "\(currency.string(-summary.left)) over")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(summary.left < 0 ? Color.overLimit : Color.primary)
            }
            MoneyBar(
                fraction: share(summary.left, of: summary.limit),
                color: summary.left < 0 ? .overLimit : .money)
            if let nextLimit {
                Text("From tomorrow: \(currency.string(nextLimit)) a day")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if summary.left > 0 {
                Text("The month ends today. What’s left becomes extra money.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}
