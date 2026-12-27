import SwiftUI
import WidgetKit

@main
struct DailyCalcWidgets: WidgetBundle {
    var body: some Widget {
        BudgetWidget()
    }
}

struct BudgetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Budget", provider: BudgetProvider()) { entry in
            BudgetWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
                .widgetURL(LedgerStore.addURL)
        }
        .configurationDisplayName("Left to spend")
        .description("What you can still spend today and this month. Tap it to add a purchase.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct BudgetEntry: TimelineEntry {
    struct Numbers {
        var today: String
        var todayLabel: String
        var month: String
        var monthLabel: String
        var monthSpent: Double
    }

    var date: Date
    /// Nil until the limits are set in the app.
    var numbers: Numbers?

    init(date: Date, numbers: Numbers?) {
        self.date = date
        self.numbers = numbers
    }

    init(date: Date, ledger: Ledger?) {
        self.date = date
        guard let ledger else { return }
        let day = max(Day(date), ledger.startDay)
        let month = ledger.summary(of: day.month, today: day)
        let left = ledger.summary(of: day).left
        numbers = Numbers(
            today: ledger.currency.string(abs(left)),
            todayLabel: left < 0 ? "over" : "left",
            month: ledger.currency.string(abs(month.left)),
            monthLabel: month.left < 0 ? "over" : "left",
            monthSpent: min(max(month.fraction, 0), 1))
    }

    static let example = BudgetEntry(
        date: Date(),
        numbers: Numbers(
            today: Currency.euro.string(32_00),
            todayLabel: "left",
            month: Currency.euro.string(640_00),
            monthLabel: "left", monthSpent: 0.45))
}

struct BudgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudgetEntry { .example }

    func getSnapshot(in context: Context, completion: @escaping (BudgetEntry) -> Void) {
        completion(context.isPreview ? .example : BudgetEntry(date: Date(), ledger: ledger))
    }

    /// One entry for now and one for each of the next seven midnights, so a new day shows without opening the app.
    func getTimeline(in context: Context, completion: @escaping (Timeline<BudgetEntry>) -> Void) {
        let ledger = ledger
        let dates = [Date()] + (1...7).map { (Day.today + $0).start }
        completion(Timeline(entries: dates.map { BudgetEntry(date: $0, ledger: ledger) }, policy: .atEnd))
    }

    private var ledger: Ledger? {
        (try? LedgerStore.load()) ?? nil
    }
}

struct BudgetWidgetView: View {
    let entry: BudgetEntry

    var body: some View {
        if let numbers = entry.numbers {
            VStack(alignment: .leading, spacing: 2) {
                line("Today", "\(numbers.today) \(numbers.todayLabel)")
                    .font(.headline)
                    .widgetAccentable()
                line("Month", "\(numbers.month) \(numbers.monthLabel)")
                    .font(.subheadline)
                ProgressView(value: numbers.monthSpent)
                    .accessibilityHidden(true)
            }
        } else {
            Text("Open Daily Calc to set your limits")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func line(_ label: String, _ amount: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
            Spacer(minLength: 4)
            Text(amount)
                .monospacedDigit()
                .privacySensitive()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}
