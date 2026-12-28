import SwiftUI

/// Adds a purchase or extra money, or changes a purchase. This is also where a purchase gets split.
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
    @State private var addsMoney = false
    @State private var pickedDate = false
    @State private var note = ""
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
                    if addsMoney {
                        TextField("Note, like Gift", text: $note)
                            .submitLabel(.done)
                    } else {
                        TextField("Shop", text: $draft.shop)
                            .focused($focus, equals: .shop)
                            .submitLabel(.done)
                        if draft.shop.isEmpty && !recentShops.isEmpty { shopSuggestions }
                    }
                    DatePicker("Date", selection: date, in: ledger.firstDay.start...model.today.date, displayedComponents: .date)
                } footer: {
                    if addsMoney {
                        Text("Extra money doesn’t change today’s limit. It pays when you go over, and what’s left passes to the next month.")
                    } else if draft.amount == 0 {
                        Text("Enter an amount to save.")
                    } else if original == nil && draft.day < ledger.startDay && ledger.unlistedBeforeStart > 0 {
                        Text("This comes out of the \(currency.string(ledger.unlistedBeforeStart)) you entered as already spent, so it isn’t counted twice.")
                    }
                }

                if !addsMoney { splitSection }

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
            .navigationTitle(addsMoney ? "Add money" : original == nil ? "New purchase" : "Purchase")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                if original == nil {
                    ToolbarItem(placement: .principal) {
                        Picker("What to add", selection: $addsMoney) {
                            Text("Purchase").tag(false)
                            Text("Add money").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                }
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
            // A new purchase is for today unless you chose a day, also when the app stayed open overnight.
            .onChange(of: model.today) { _, today in
                if original == nil && !pickedDate { draft.day = today }
            }
            .onAppear {
                if original == nil { focus = .amount }
            }
        }
    }

    // MARK: Splitting

    private var splitSection: some View {
        let day = unsplitDay
        let over = draft.amount > 0 ? max(-day.left, 0) : 0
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
                Text("This is \(currency.string(over)) more than you have left. Split it over some days, or it lowers all the days left this month.")
            } else if draft.splitDays == 1 && draft.amount > 0 && day.fromExtra > 0 {
                Text("\(currency.string(day.fromExtra)) of \(draft.day == model.today ? "today" : "that day")’s spending comes from your extra money.")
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
        guard let original else { return !amountText.isEmpty || draft.shop != startShop || !note.isEmpty || draft.splitDays > 1 }
        return draft != original
    }

    private var charged: Int { max(draft.amount - draft.paidFromGoal, 0) }

    /// The day's sums if this purchase isn't split.
    private var unsplitDay: DaySummary {
        var other = ledger
        var whole = draft
        whole.splitDays = 1
        other.purchases.removeAll { $0.id == draft.id }
        other.purchases.append(whole)
        return other.summary(of: draft.day)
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
        Binding(get: { draft.day.date }, set: {
            draft.day = max(Day($0), ledger.firstDay)
            pickedDate = true
        })
    }

    private var currency: Currency { ledger.currency }

    private func save() {
        if addsMoney {
            let money = AddedMoney(
                day: draft.day, amount: draft.amount, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
            dismiss()
            model.change { ledger, _ in ledger.save(money) }
            return
        }
        draft.shop = draft.shop.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
        model.savePurchase(draft)
    }
}
