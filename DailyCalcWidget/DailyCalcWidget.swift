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

/// The round widget. The top half ring and the upper amount are the month,
/// the bottom half ring and the bold amount are today. Both rings empty from right to left.
private struct RingView: View {
    /// Nil until the limit is set in the app.
    let numbers: BudgetEntry.Numbers?

    /// Where the half rings start on the left and how far they reach, as parts of a full circle.
    private static let topStart = 0.533
    private static let bottomStart = 0.467
    private static let reach = 0.434

    var body: some View {
        GeometryReader { area in
            let size = min(area.size.width, area.size.height)
            let line = size * 0.085

            ZStack {
                arc(from: Self.topStart, to: Self.topStart + Self.reach, line: line).opacity(0.3)
                arc(from: Self.bottomStart - Self.reach, to: Self.bottomStart, line: line).opacity(0.3)
                if let numbers {
                    if numbers.monthRing > 0 {
                        arc(from: Self.topStart, to: Self.topStart + Self.reach * numbers.monthRing, line: line)
                    }
                    if numbers.todayRing > 0 {
                        arc(from: Self.bottomStart - Self.reach * numbers.todayRing, to: Self.bottomStart, line: line)
                    }
                    VStack(spacing: -size * 0.07) {
                        Text(numbers.monthWhole)
                            .font(.system(size: size * 0.25, weight: .medium))
                            .frame(width: size * 0.54)
                        Text(numbers.todayWhole)
                            .font(.system(size: size * 0.38, weight: .heavy))
                            .frame(width: size * 0.64)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .offset(y: size * 0.015)
                    .privacySensitive()
                } else {
                    Image(systemName: "plus").font(.title2)
                }
            }
            .frame(width: size, height: size)
            .frame(width: area.size.width, height: area.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func arc(from start: Double, to end: Double, line: Double) -> some View {
        Circle()
            .inset(by: line / 2)
            .trim(from: start, to: end)
            .stroke(style: StrokeStyle(lineWidth: line, lineCap: .round))
    }

    private var label: String {
        guard let numbers else { return "Open Daily Calc to set your limit" }
        return "This month \(numbers.month) \(numbers.monthLabel), today \(numbers.today) \(numbers.todayLabel)"
    }
}
