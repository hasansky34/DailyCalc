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

                if let question = ledger.openQuestion(today: today) {
                    Section {
                        Button("Choose where it goes") { model.open(.leftover(question.day)) }
                    } header: {
                        Text("\(currency.string(question.left)) left from yesterday")
                    } footer: {
                        Text("Until you choose, it’s part of today.")
                    }
                }

                if let biggest = ledger.purchaseToSplit(today: today) {
                    Section {
                        Button("Split \(biggest.displayName), \(currency.string(biggest.charged))") {
                            model.open(.purchase(biggest.id))
                        }
                        .lineLimit(1)
                    } footer: {
                        Text("\(biggest.day == today ? "" : "You bought it \(biggest.day.nameInSentence(today: today)). ")If you don’t split it, \(currency.string(-summary.left)) comes off tomorrow’s limit.")
                    }
                }

                MonthSection(summary: ledger.summary(of: today.month, today: today), currency: currency)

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
                                Text(currency.string(day.limit + day.spreadIn - day.spent))
                                    .monospacedDigit()
                            } label: {
                                Text(day.day.name(today: today))
                                Text(changes(on: day))
                            }
                        }
                    } header: {
                        Text("Coming days")
                    } footer: {
                        Text("Before anything that carries over from today.")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Today")
            .toolbarTitleDisplayMode(.inlineLarge)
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
                Label(summary.available < 0 ? "Still over from earlier days" : "Over today’s limit", systemImage: "exclamationmark.triangle.fill")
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
        if summary.carriedIn != 0 { pieces.append("\(currency.string(summary.carriedIn, signed: true)) from yesterday") }
        if summary.spreadIn > 0 { pieces.append("\(currency.string(summary.spreadIn, signed: true)) spread from earlier") }
        if summary.returned > 0 { pieces.append("\(currency.string(summary.returned, signed: true)) back from goals") }
        if summary.fromExtra > 0 { pieces.append("\(currency.string(summary.fromExtra, signed: true)) from extra money") }
        return pieces.joined(separator: ", ")
    }

    private func comingDays(after today: Day) -> [DaySummary] {
        let days = ledger.days(through: today + 60).filter { $0.day > today && ($0.spent > 0 || $0.spreadIn > 0) }
        return Array(days.prefix(7))
    }

    private func changes(on day: DaySummary) -> String {
        var pieces: [String] = []
        if day.spent > 0 { pieces.append("\(currency.string(day.spent)) taken by split purchases") }
        if day.spreadIn > 0 { pieces.append("\(currency.string(day.spreadIn, signed: true)) from leftovers") }
        return pieces.joined(separator: ", ")
    }
}

struct MonthSection: View {
    let summary: MonthSummary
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
                Text("\(currency.string(summary.spent)) spent of \(currency.string(summary.limit))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
