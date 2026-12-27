import SwiftUI

/// The money added on one day. Tapping an entry opens it.
struct AddedMoneySection: View {
    @Environment(AppModel.self) private var model
    let day: Day
    let ledger: Ledger

    var body: some View {
        let entries = ledger.moneyAdded(on: day)
        if !entries.isEmpty {
            Section {
                ForEach(entries) { money in
                    Button {
                        model.open(.addedMoney(money.id))
                    } label: {
                        AmountRow {
                            Text(money.note.isEmpty ? "Extra money" : money.note)
                        } trailing: {
                            Text(ledger.currency.string(money.amount, signed: true))
                                .monospacedDigit()
                                .lineLimit(1)
                                .layoutPriority(1)
                        }
                        .foregroundStyle(Color.primary)
                        .contentShape(Rectangle())
                    }
                }
            } header: {
                GlassHeader("Money added")
            }
            .glassRows()
        }
    }
}

/// Changes or deletes money that was added before.
struct AddedMoneyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ledger: Ledger
    let original: AddedMoney
    @State private var draft: AddedMoney
    @State private var asksToDelete = false

    init(ledger: Ledger, original: AddedMoney) {
        self.ledger = ledger
        self.original = original
        _draft = State(initialValue: original)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MoneyField(title: "Amount", amount: $draft.amount, currency: ledger.currency)
                    TextField("Note, like Gift", text: $draft.note)
                        .submitLabel(.done)
                    DatePicker("Date", selection: date, in: ledger.startDay.start...model.today.date, displayedComponents: .date)
                } footer: {
                    if draft.amount == 0 { Text("Enter an amount to save.") }
                }
                Section {
                    Button("Delete", role: .destructive) { asksToDelete = true }
                        .confirmationDialog("Delete this money?", isPresented: $asksToDelete, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) {
                                dismiss()
                                model.change { ledger, _ in ledger.deleteMoney(original.id) }
                            }
                        } message: {
                            Text("If you’ve already used some of it, those days go over their limit.")
                        }
                }
            }
            .navigationTitle("Added money")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .interactiveDismissDisabled(draft != original)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save).disabled(draft.amount == 0)
                }
            }
        }
    }

    private var date: Binding<Date> {
        Binding(get: { draft.day.date }, set: { draft.day = max(Day($0), ledger.startDay) })
    }

    private func save() {
        var money = draft
        money.note = money.note.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
        model.change { ledger, _ in ledger.save(money) }
    }
}
