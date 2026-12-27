import SwiftUI

/// Adds a purchase, or changes one. This is also where a purchase gets split.
struct PurchaseView: View {
    private enum Field { case amount, shop }

    private struct PreviewRow {
        var day: Day
        var part: Int
        var left: Int
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 52.0
    @ScaledMetric(relativeTo: .body) private var dayButtonWidth = 88.0
    @FocusState private var focus: Field?

    let ledger: Ledger
    let original: Purchase?
    private let startShop: String
    @State private var draft: Purchase
    @State private var amountText: String
    @State private var asksToDelete = false
    @State private var asksToDiscard = false

    init(ledger: Ledger, original: Purchase?, shop: String) {
        self.ledger = ledger
        self.original = original
        startShop = shop
        _draft = State(initialValue: original ?? Purchase(day: max(Day.today, ledger.startDay), amount: 0, shop: shop))
        _amountText = State(initialValue: original.map { ledger.currency.plain($0.amount) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        TextField("0", text: $amountText)
                            .font(.system(size: numberSize, weight: .semibold))
                            .minimumScaleFactor(0.5)
                            .keyboardType(.decimalPad)
                            .focused($focus, equals: .amount)
                            .accessibilityLabel("Amount, \(currency.name)")
                        Text(currency.symbol)
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .onChange(of: amountText) { _, text in draft.amount = currency.parse(text) ?? 0 }
                    TextField("Shop", text: $draft.shop)
                        .focused($focus, equals: .shop)
                        .submitLabel(.done)
                    if draft.shop.isEmpty && !recentShops.isEmpty { shopSuggestions }
                    DatePicker("Date", selection: date, in: ledger.startDay.start...model.today.date, displayedComponents: .date)
                } footer: {
                    if draft.amount == 0 { Text("Enter an amount to save.") }
                }

                splitSection

                if let original {
                    Section {
                        Button("Delete purchase", role: .destructive) { asksToDelete = true }
                            .deletePurchaseDialog(original, currency: currency, isPresented: $asksToDelete) {
                                dismiss()
                                model.deletePurchase(original.id)
                            }
                    } footer: {
                        if original.paidFromGoal > 0 {
                            Text("\(currency.string(original.paidFromGoal)) was paid from a goal. If you delete the purchase, that money goes back.")
                        }
                    }
                }
            }
            .navigationTitle(original == nil ? "New purchase" : "Purchase")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        if hasChanges { asksToDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $asksToDiscard, titleVisibility: .visible) {
                        Button("Discard", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save).disabled(draft.amount == 0)
                }
                if focus == .amount {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { focus = nil }
                    }
                }
            }
            .interactiveDismissDisabled(hasChanges)
            .onAppear {
                if original == nil { focus = .amount }
            }
        }
    }

    // MARK: Splitting

    private var splitSection: some View {
        let over = draft.amount > 0 ? max(charged - leftWithoutThis, 0) : 0
        let fewest = over > 0 ? ledger.fewestDays(for: charged, on: draft.day, ignoring: draft.id) : nil

        return Section {
            Stepper(value: $draft.splitDays, in: 1...Ledger.longestSplit) {
                Text(draft.splitDays == 1 ? "Not split" : "Split over \(dayCount(draft.splitDays))")
                    .monospacedDigit()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dayButtonWidth))]) {
                ForEach([2, 3, 5, 7, 14, 30], id: \.self) { dayButton($0) }
            }
            if let fewest, fewest > 1, fewest != draft.splitDays {
                Button("Use \(dayCount(fewest)), the fewest that fit") { draft.splitDays = fewest }
            }
            if draft.splitDays > 1 && charged > 0 {
                ForEach(preview, id: \.day) { row in
                    LabeledContent {
                        Text("\(currency.string(row.left)) left")
                            .monospacedDigit()
                            .foregroundStyle(row.left < 0 ? Color.overLimit : Color.secondary)
                    } label: {
                        Text(row.day.name(today: model.today))
                        Text("\(currency.string(row.part)) of this purchase")
                    }
                }
                if draft.splitDays > PurchaseView.previewDays {
                    Text("And \(dayCount(draft.splitDays - PurchaseView.previewDays)) more")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Split over days")
        } footer: {
            if over > 0 && draft.splitDays == 1 {
                Text("This is \(currency.string(over)) more than you have left. Split it, or the minus carries over to the next day.")
            } else if draft.splitDays > 1 && charged > 0 {
                Text("What’s left assumes you buy nothing else.")
            }
        }
    }

    /// Filled when it's the number of days you chose.
    @ViewBuilder
    private func dayButton(_ count: Int) -> some View {
        let button = Button {
            draft.splitDays = count
        } label: {
            Text(dayCount(count)).lineLimit(1).frame(maxWidth: .infinity)
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)

        if draft.splitDays == count {
            button.buttonStyle(.borderedProminent).accessibilityAddTraits(.isSelected)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private var hasChanges: Bool {
        guard let original else { return !amountText.isEmpty || draft.shop != startShop || draft.splitDays > 1 }
        return draft != original
    }

    private var charged: Int { max(draft.amount - draft.paidFromGoal, 0) }

    private var leftWithoutThis: Int {
        var other = ledger
        other.purchases.removeAll { $0.id == draft.id }
        return other.summary(of: draft.day).left
    }

    private static let previewDays = 5

    /// The first days of the split.
    private var preview: [PreviewRow] {
        var other = ledger
        other.purchases.removeAll { $0.id == draft.id }
        other.purchases.append(draft)
        let parts = equalParts(charged, over: draft.splitDays).prefix(PurchaseView.previewDays)
        let days = other.days(through: draft.day + parts.count - 1).suffix(parts.count)
        return zip(days, parts).map { PreviewRow(day: $0.day, part: $1, left: $0.left) }
    }

    // MARK: Shop and date

    private var shopSuggestions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(recentShops, id: \.self) { shop in
                    Button(shop) { draft.shop = shop }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .lineLimit(1)
                }
            }
        }
    }

    private var recentShops: [String] {
        var shops: [String] = []
        for purchase in ledger.purchases.sorted(by: { $0.addedAt > $1.addedAt }).prefix(100)
        where !purchase.shop.isEmpty && !shops.contains(purchase.shop) {
            shops.append(purchase.shop)
            if shops.count == 6 { break }
        }
        return shops
    }

    private var date: Binding<Date> {
        Binding(get: { draft.day.date }, set: { draft.day = max(Day($0), ledger.startDay) })
    }

    private var currency: Currency { ledger.currency }

    private func save() {
        draft.shop = draft.shop.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
        model.savePurchase(draft)
    }
}
