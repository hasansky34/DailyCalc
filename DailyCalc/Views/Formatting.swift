import SwiftUI

extension Color {
    /// The one shade for "over the limit". Its light and dark versions are readable as small text.
    static let overLimit = Color("OverLimit")
}

extension Day {
    /// "Today", "Yesterday", "Tomorrow" or "Mon 7 Dec".
    func name(today: Day) -> String {
        switch self - today {
        case 0: "Today"
        case -1: "Yesterday"
        case 1: "Tomorrow"
        default: date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }
}

extension Day {
    /// The same names for the middle of a sentence: "yesterday", but "Mon 7 Dec".
    func nameInSentence(today: Day) -> String {
        let name = name(today: today)
        return abs(self - today) <= 1 ? name.lowercased() : "on \(name)"
    }
}

extension Month {
    var name: String { firstDay.date.formatted(.dateTime.month(.wide)) }
    var nameWithYear: String { firstDay.date.formatted(.dateTime.month(.wide).year()) }
}

extension Purchase {
    var displayName: String { shop.isEmpty ? "Purchase" : shop }
}

func dayCount(_ count: Int) -> String {
    count == 1 ? "1 day" : "\(count) days"
}

extension Currency {
    /// "Euro", for VoiceOver.
    var name: String { Locale.current.localizedString(forCurrencyCode: code) ?? code }
}

/// Text on the left and an amount on the right. At the largest text sizes the amount moves below.
struct AmountRow<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let leading: Leading
    let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack {
                leading
                Spacer()
                trailing
            }
        }
    }
}

/// A row with a label and an amount you can type.
struct MoneyField: View {
    let title: String
    @Binding var amount: Int
    let currency: Currency
    @State private var text = ""
    @FocusState private var isTyping: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, amount: Binding<Int>, currency: Currency) {
        self.title = title
        _amount = amount
        self.currency = currency
    }

    var body: some View {
        AmountRow {
            Text(title)
                .accessibilityHidden(true)
        } trailing: {
            HStack {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    .monospacedDigit()
                    .focused($isTyping)
                    .accessibilityLabel("\(title), \(currency.name)")
                Text(currency.symbol)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .toolbar {
            // The number keypad has no return key.
            if isTyping {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isTyping = false }
                }
            }
        }
        .onAppear { show(amount) }
        .onChange(of: text) { _, new in amount = currency.parse(new) ?? 0 }
        .onChange(of: amount) { _, new in
            if (currency.parse(text) ?? 0) != new { show(new) }
        }
    }

    private func show(_ value: Int) {
        text = value == 0 ? "" : currency.plain(value)
    }
}

/// A purchase, or one day's part of it. Tapping opens the purchase.
struct PartRow: View {
    @Environment(AppModel.self) private var model
    @State private var asksToDelete = false
    let part: Part
    let currency: Currency

    init(part: Part, currency: Currency) {
        self.part = part
        self.currency = currency
    }

    var body: some View {
        Button {
            model.open(.purchase(part.purchase.id))
        } label: {
            AmountRow {
                VStack(alignment: .leading, spacing: 2) {
                    Text(part.purchase.displayName)
                        .foregroundStyle(Color.primary)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(Color.soft)
                    }
                }
            } trailing: {
                Text(currency.string(part.amount))
                    .monospacedDigit()
                    .lineLimit(1)
                    .layoutPriority(1)
                    .foregroundStyle(Color.primary)
            }
            .contentShape(Rectangle())
        }
        .swipeActions(allowsFullSwipe: false) {
            Button("Delete") { asksToDelete = true }
                .tint(Color.overLimit)
        }
        .deletePurchaseDialog(part.purchase, currency: currency, isPresented: $asksToDelete) {
            model.deletePurchase(part.purchase.id)
        }
    }

    private var detail: String {
        let purchase = part.purchase
        var pieces: [String] = []
        if purchase.splitDays > 1 {
            pieces.append("Part \(part.number) of \(purchase.splitDays), \(currency.string(purchase.charged)) in total")
        }
        if purchase.paidFromGoal > 0 {
            pieces.append("\(currency.string(purchase.paidFromGoal)) paid from a goal")
        }
        if pieces.isEmpty && purchase.source == .applePay { pieces.append("Apple Pay") }
        return pieces.joined(separator: "\n")
    }
}

extension View {
    /// Asks before deleting, and says so when a split purchase goes from every day at once.
    func deletePurchaseDialog(
        _ purchase: Purchase, currency: Currency, isPresented: Binding<Bool>, delete: @escaping () -> Void
    ) -> some View {
        confirmationDialog("Delete \(purchase.displayName)?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Delete purchase", role: .destructive, action: delete)
        } message: {
            if purchase.splitDays > 1 {
                Text("This deletes all \(purchase.splitDays) parts, \(currency.string(purchase.amount)) in total.")
            }
        }
    }
}
