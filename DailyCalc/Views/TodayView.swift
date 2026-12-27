import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path: [Day] = []
    @State private var heroHeight: CGFloat = 330
    let ledger: Ledger

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    var body: some View {
        let today = model.today
        let summary = ledger.summary(of: today)
        let month = ledger.summary(of: today.month, today: today)
        let parts = ledger.parts(on: today)

        NavigationStack(path: $path) {
            List {
                Section {
                    hero(summary, month: month)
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
                        summary: month,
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

    // MARK: The rings

    /// The slim outer ring is the month and the wide inner one is today. Both show what's left.
    private func hero(_ summary: DaySummary, month: MonthSummary) -> some View {
        VStack(spacing: 10) {
            if typeSize.isAccessibilitySize {
                // Very large text doesn't fit in a ring.
                VStack(spacing: 10) {
                    amounts(summary, month: month)
                    MoneyBar(fraction: share(summary.left, of: summary.available), color: .white)
                }
            } else {
                amounts(summary, month: month)
                    .padding(48)
                    .frame(width: 276, height: 276)
                    .background {
                        MoneyRing(
                            fraction: share(month.left, of: month.limit), lineWidth: 7,
                            color: .white, track: .white.opacity(0.28))
                        MoneyRing(
                            fraction: share(summary.left, of: summary.available), lineWidth: 18,
                            color: .white, track: .white.opacity(0.28))
                            .padding(14)
                    }
            }
            Text(note(summary))
                .font(.subheadline)
                .multilineTextAlignment(.center)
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

    private func amounts(_ summary: DaySummary, month: MonthSummary) -> some View {
        VStack(spacing: 2) {
            if summary.left < 0 {
                Label("Over today’s limit", systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.semibold))
            } else {
                Text("Left today")
                    .font(.subheadline.weight(.semibold))
            }
            Text(currency.string(summary.left))
                .font(.system(size: 44, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.default, value: summary.left)
            Capsule()
                .fill(Color.white.opacity(0.4))
                .frame(width: 56, height: 1.5)
                .padding(.vertical, 8)
                .accessibilityHidden(true)
            Text(currency.string(month.left))
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.default, value: month.left)
            Text(month.left < 0 ? "Over this month’s limit" : "Left this month")
                .font(.subheadline.weight(.semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }

    /// What you spent, or where today's amount comes from when it is more than the normal limit.
    private func note(_ summary: DaySummary) -> String {
        let spent = "\(currency.string(summary.spent)) spent"
        guard summary.available != summary.limit else {
            return summary.limit > 0 ? "\(spent) of \(currency.string(summary.limit))" : "\(spent) today"
        }
        var pieces = [spent, "\(currency.string(summary.limit)) limit"]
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
        VStack(alignment: .leading, spacing: 4) {
            AmountRow {
                Text(summary.month.name).font(.headline)
            } trailing: {
                // What's left is in the ring, so this gives the rest of the story.
                Text("\(currency.string(summary.spent)) spent of \(currency.string(summary.limit))")
                    .monospacedDigit()
            }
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
