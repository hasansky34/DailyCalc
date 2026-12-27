import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 60.0
    let ledger: Ledger

    var body: some View {
        let today = model.today
        let summary = ledger.summary(of: today)
        let parts = ledger.parts(on: today)

        NavigationStack {
            List {
                Section {
                    balance(summary)
                }

                if let biggest = ledger.purchaseToSplit(today: today) {
                    Section {
                        Button("Split \(biggest.displayName), \(currency.string(biggest.charged))") {
                            model.open(.purchase(biggest.id))
                        }
                        .lineLimit(1)
                    } footer: {
                        Text("Otherwise it lowers all the days left this month.")
                    }
                }

                MonthSection(
                    summary: ledger.summary(of: today.month, today: today),
                    nextLimit: today == today.month.lastDay ? nil : ledger.summary(of: today + 1).limit,
                    currency: currency)

                Section("Purchases") {
                    if parts.isEmpty {
                        Text("Nothing yet today")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(parts) { PartRow(part: $0, currency: currency) }
                }

                AddedMoneySection(day: today, ledger: ledger)

                let coming = comingDays(after: today)
                if !coming.isEmpty {
                    Section {
                        ForEach(coming, id: \.day) { day in
                            LabeledContent {
                                Text(currency.string(day.left))
                                    .monospacedDigit()
                            } label: {
                                Text(day.day.name(today: today))
                                Text("\(currency.string(day.spent)) taken by split purchases")
                            }
                        }
                    } header: {
                        Text("Coming days")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Today")
            .toolbarTitleDisplayMode(.inlineLarge)
            .contentMargins(.top, 12, for: .scrollContent)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { model.open(.settings) }
                }
            }
        }
    }

    private var currency: Currency { ledger.currency }

    private func balance(_ summary: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Left today")
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.bottom, -8)
            Text(currency.string(summary.left))
                .font(.system(size: numberSize, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .foregroundStyle(summary.left < 0 ? Color.overLimit : Color.primary)
                .contentTransition(.numericText())
                .animation(.default, value: summary.left)
            if summary.extraLeft > 0 {
                Text("+ \(currency.string(summary.extraLeft)) extra")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Color.accentColor)
            }
            if summary.left < 0 {
                // Not a Label, because lists put a wide gap after its icon.
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    Text("Over today’s limit")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.overLimit)
            }
            ProgressView(value: progress(summary))
                .tint(summary.left < 0 ? Color.overLimit : Color.accentColor)
                .accessibilityHidden(true)
            Text(summary.available > 0
                 ? "\(currency.string(summary.spent)) spent of \(currency.string(summary.available))"
                 : "\(currency.string(summary.spent)) spent today")
                .foregroundStyle(.secondary)
            if summary.available != summary.limit {
                Text(explanation(summary))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func progress(_ summary: DaySummary) -> Double {
        guard summary.available > 0 else { return 1 }
        return min(Double(summary.spent) / Double(summary.available), 1)
    }

    private func explanation(_ summary: DaySummary) -> String {
        var pieces = ["\(currency.string(summary.limit)) limit"]
        if summary.returned > 0 { pieces.append("\(currency.string(summary.returned, signed: true)) back from goals") }
        if summary.fromExtra > 0 { pieces.append("\(currency.string(summary.fromExtra, signed: true)) from extra money") }
        return pieces.joined(separator: ", ")
    }

    private func comingDays(after today: Day) -> [DaySummary] {
        let days = ledger.days(through: today + 60).filter { $0.day > today && $0.spent > 0 }
        return Array(days.prefix(7))
    }
}

struct MonthSection: View {
    let summary: MonthSummary
    /// What each day gets from tomorrow, or nil on the last day of the month.
    let nextLimit: Int?
    let currency: Currency

    var body: some View {
        Section(summary.month.name) {
            VStack(alignment: .leading, spacing: 8) {
                AmountRow {
                    Text(summary.left >= 0 ? "Left this month" : "Over this month")
                } trailing: {
                    Text(currency.string(abs(summary.left)))
                        .monospacedDigit()
                        .foregroundStyle(summary.left < 0 ? Color.overLimit : Color.primary)
                }
                ProgressView(value: min(max(summary.fraction, 0), 1))
                    .tint(summary.left < 0 ? Color.overLimit : Color.accentColor)
                    .accessibilityHidden(true)
                Text(details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let nextLimit {
                    Text("From tomorrow: \(currency.string(nextLimit)) a day")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var details: String {
        let spent = "\(currency.string(summary.spent)) spent of \(currency.string(summary.limit))"
        return summary.saved > 0 ? "\(spent), \(currency.string(summary.saved)) saved for goals" : spent
    }
}
