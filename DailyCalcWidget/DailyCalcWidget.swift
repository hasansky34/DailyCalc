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
        .description("What you can still spend this month and today. Tap it to add a purchase.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular])
    }
}

struct BudgetEntry: TimelineEntry {
    struct Numbers {
        var today: String
        var todayLabel: String
        var month: String
        var monthLabel: String
        var monthSpent: Double
        /// For the round widget: whole amounts, and how much of each is left, from 0 to 1.
        var todayWhole: String
        var monthWhole: String
        var todayRing: Double
        var monthRing: Double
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
        let summary = ledger.summary(of: day)
        let left = summary.left
        numbers = Numbers(
            today: ledger.currency.string(abs(left)),
            todayLabel: left < 0 ? "over" : "left",
            month: ledger.currency.string(abs(month.left)),
            monthLabel: month.left < 0 ? "over" : "left",
            monthSpent: min(max(month.fraction, 0), 1),
            todayWhole: ledger.currency.whole(left),
            monthWhole: ledger.currency.whole(month.left),
            todayRing: share(left, of: summary.available),
            monthRing: share(month.left, of: month.limit))
    }

    static let example = BudgetEntry(
        date: Date(),
        numbers: Numbers(
            today: Currency.euro.string(32_00),
            todayLabel: "left",
            month: Currency.euro.string(640_00),
            monthLabel: "left", monthSpent: 0.45,
            todayWhole: "32", monthWhole: "640", todayRing: 0.6, monthRing: 0.55))
}

private func share(_ left: Int, of total: Int) -> Double {
    total > 0 ? min(max(Double(left) / Double(total), 0), 1) : 0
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
    @Environment(\.widgetFamily) private var family
    let entry: BudgetEntry

    var body: some View {
        if family == .accessoryCircular {
            RingView(numbers: entry.numbers)
        } else {
            wide
        }
    }

    @ViewBuilder
    private var wide: some View {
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
            Text("Open Daily Calc to set your limit")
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

/// The round widget. The month is the outer ring and the top amount, today is the inner ring and the bold amount below.
private struct RingView: View {
    /// Nil until the limit is set in the app.
    let numbers: BudgetEntry.Numbers?

    var body: some View {
        GeometryReader { area in
            let size = min(area.size.width, area.size.height)
            let line = size * 0.06

            ZStack {
                AccessoryWidgetBackground()
                ring(numbers?.monthRing ?? 0, line: line)
                    .padding(size * 0.04)
                ring(numbers?.todayRing ?? 0, line: line)
                    .padding(size * 0.125)
                if let numbers {
                    VStack(spacing: 0) {
                        Text(numbers.monthWhole)
                            .font(.system(size: size * 0.18, weight: .medium))
                        Text(numbers.todayWhole)
                            .font(.system(size: size * 0.27, weight: .heavy))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: size * 0.58)
                    .privacySensitive()
                } else {
                    Image(systemName: "plus")
                }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func ring(_ share: Double, line: Double) -> some View {
        ZStack {
            Circle().strokeBorder(lineWidth: line).opacity(0.3)
            Circle()
                .inset(by: line / 2)
                .trim(from: 0, to: share)
                .stroke(style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }

    private var label: String {
        guard let numbers else { return "Open Daily Calc to set your limit" }
        return "This month \(numbers.month) \(numbers.monthLabel), today \(numbers.today) \(numbers.todayLabel)"
    }
}
