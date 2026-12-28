import Charts
import SwiftUI

/// Bars for some days, each against its limit. Tapping a bar opens the day.
struct DayChart: View {
    let days: [DaySummary]
    /// Every day that gets a place in the graph, also the ones without a bar.
    let places: ClosedRange<Day>
    let today: Day
    let currency: Currency
    let style: Style
    /// For the days to come: what each one gets if you stay on track.
    var expected: Int? = nil
    let open: (Day) -> Void

    enum Style { case week, month }

    var body: some View {
        Chart {
            ForEach(days, id: \.day) { day in
                BarMark(
                    x: .value("Day", day.day.description),
                    y: .value("Spent", units(day.spent)),
                    width: .ratio(style == .week ? 0.58 : 0.66))
                    .cornerRadius(style == .week ? 7 : 3)
                    .foregroundStyle(color(day))
                    .accessibilityLabel(day.day.name(today: today))
                    .accessibilityValue(description(day))
                RectangleMark(
                    x: .value("Day", day.day.description),
                    y: .value("Limit", units(day.available)),
                    width: .ratio(style == .week ? 0.8 : 1),
                    height: .fixed(2))
                    .foregroundStyle(Color.primary.opacity(0.55))
                    .accessibilityHidden(true)
            }
            if let expected {
                ForEach(daysToCome, id: \.self) { day in
                    BarMark(
                        x: .value("Day", day.description),
                        y: .value("Expected", units(expected)),
                        width: .ratio(0.66))
                        .cornerRadius(3)
                        .foregroundStyle(Color.white.opacity(0.2))
                        .accessibilityHidden(true)
                }
            }
        }
        .chartXScale(domain: keys)
        .chartYScale(domain: 0...top)
        .chartXAxis {
            AxisMarks(values: labelled) { value in
                AxisValueLabel(collisionResolution: .disabled) {
                    if let key = value.as(String.self), let day = Day(key) { label(day) }
                }
            }
        }
        .chartYAxis {
            if style == .month {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(currency.string(Int((amount * Double(currency.unit)).rounded())))
                        }
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { point in
                        guard let plot = proxy.plotFrame else { return }
                        let x = point.x - geometry[plot].minX
                        if let key = proxy.value(atX: x, as: String.self), let day = days.first(where: { $0.day.description == key }) {
                            open(day.day)
                        }
                    }
                    .accessibilityHidden(true)
            }
        }
    }

    private func label(_ day: Day) -> some View {
        VStack(spacing: 2) {
            if style == .week {
                Text(day.date.formatted(.dateTime.weekday(.narrow)))
                    .fontWeight(day == today ? .bold : .regular)
                Text(currency.whole((days.first { $0.day == day }?.spent ?? 0) + currency.unit / 2))
                    .fontWeight(.semibold)
                    .monospacedDigit()
            } else {
                Text(String(day - day.month.firstDay + 1))
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(day == today ? Color.white : Color.soft)
    }

    private func color(_ day: DaySummary) -> Color {
        if day.left < 0 { return .alert }
        return style == .week && day.day != today ? .white.opacity(0.65) : .white
    }

    private func description(_ day: DaySummary) -> String {
        let text = "\(currency.string(day.spent)) spent of \(currency.string(day.available))"
        return day.left < 0 ? "\(text), over the limit" : text
    }

    private func units(_ amount: Int) -> Double { Double(amount) / Double(currency.unit) }

    private var keys: [String] {
        (places.lowerBound.ordinal...places.upperBound.ordinal).map { Day(ordinal: $0).description }
    }

    private var labelled: [String] {
        switch style {
        case .week: days.map(\.day.description)
        case .month: [0, 9, 19, 29].map { places.lowerBound + $0 }.filter { $0 <= places.upperBound }.map(\.description)
        }
    }

    private var daysToCome: [Day] {
        guard places.upperBound > today else { return [] }
        return ((today + 1).ordinal...places.upperBound.ordinal).map { Day(ordinal: $0) }
    }

    private var top: Double {
        let amounts = days.flatMap { [$0.spent, $0.available] } + [expected ?? 0]
        return max(units(amounts.max() ?? 0) * 1.08, 1)
    }
}

/// Says what the line and the second color mean.
struct ChartKey: View {
    let showsOver: Bool

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 5) {
                Capsule().fill(Color.primary.opacity(0.55)).frame(width: 16, height: 2)
                Text("limit")
            }
            if showsOver {
                HStack(spacing: 5) {
                    Capsule().fill(Color.alert).frame(width: 7, height: 13)
                    Text("over")
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(Color.soft)
        .accessibilityHidden(true)
    }
}
