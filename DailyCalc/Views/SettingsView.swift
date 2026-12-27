import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var notificationsDenied = false
    @State private var asksToErase = false
    let ledger: Ledger

    init(ledger: Ledger) {
        self.ledger = ledger
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink("Monthly limit") { LimitView(ledger: ledger) }
                    CurrencyPicker(currency: currency)
                } footer: {
                    Text("Changing the currency changes the symbol. It doesn’t convert amounts.")
                }

                if notificationsDenied {
                    Section {
                        Button("Turn on notifications in Settings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                    } footer: {
                        Text("Notifications are off, so the app can’t tell you when a purchase puts you over or when 70% of the month is spent.")
                    }
                }

                Section("On your iPhone") {
                    NavigationLink("Log Apple Pay taps") { ApplePayGuide() }
                    NavigationLink("Add the Lock Screen widget") { WidgetGuide() }
                }

                Section {
                    Button("Erase everything", role: .destructive) { asksToErase = true }
                        .confirmationDialog("Erase everything?", isPresented: $asksToErase, titleVisibility: .visible) {
                            Button("Erase", role: .destructive) { model.eraseEverything() }
                        } message: {
                            Text("This deletes all purchases, goals and limits from this iPhone. It can’t be undone.")
                        }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .task { notificationsDenied = await Notifier.isDenied() }
        }
    }

    private var currency: Binding<Currency> {
        Binding(get: { ledger.currency }, set: { new in model.change { ledger, _ in ledger.changeCurrency(to: new) } })
    }
}

private struct LimitView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ledger: Ledger
    @State private var monthly: Int

    init(ledger: Ledger) {
        self.ledger = ledger
        _monthly = State(initialValue: ledger.limits[ledger.limits.count - 1].monthly)
    }

    var body: some View {
        Form {
            Section {
                MoneyField(title: "Per month", amount: $monthly, currency: ledger.currency)
            } footer: {
                if monthly == 0 {
                    Text("Enter a monthly limit to save.")
                } else {
                    Text("Today becomes \(ledger.currency.string(today)). Past days keep the limits they had.")
                }
            }
        }
        .navigationTitle("Monthly limit")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) {
                    model.change { $0.setLimit(monthly: monthly, from: $1) }
                    dismiss()
                }
                .disabled(monthly == 0)
            }
        }
    }

    /// Today's limit with the amount you're typing.
    private var today: Int {
        var copy = ledger
        copy.setLimit(monthly: monthly, from: model.today)
        return copy.summary(of: model.today).limit
    }
}

/// Numbered steps in one section.
private struct StepSection: View {
    let steps: [String]
    var note = ""

    var body: some View {
        Section {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)")
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Text(step)
                }
                .accessibilityElement(children: .combine)
            }
        } footer: {
            if !note.isEmpty { Text(note) }
        }
    }
}

struct ApplePayGuide: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            StepSection(
                steps: [
                    "In Shortcuts, open Automation, tap + and choose Wallet. It may be called Transaction.",
                    "Select the cards you pay with.",
                    "Choose Run Immediately and turn off Notify When Run. Tap Next.",
                    "Create a new shortcut and add the Daily Calc action Log Purchase.",
                    "Tap Amount and choose Shortcut Input. Tap Shortcut Input again and choose Amount.",
                    "Do the same for Merchant, and choose Merchant. Tap Done.",
                    "Pay for something small. If iOS asks for permission, choose Always Allow."
                ],
                note: "You set this up once. It works when you hold your iPhone or Apple Watch to a card reader. Add online and physical card purchases yourself.")
            Section {
                Button("Open Shortcuts") {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                }
            } footer: {
                Text("If taps don’t show up, open Settings, Apps, Wallet and turn on Mobile Data.")
            }
            Section {
                NavigationLink("Add the Lock Screen widget") { WidgetGuide() }
            }
        }
        .navigationTitle("Log Apple Pay taps")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WidgetGuide: View {
    var body: some View {
        List {
            if LedgerStore.sharedFolder == nil {
                Section {
                    Label(
                        "The widget can’t read your numbers, because this copy was signed without an App Group. Sign it again with your own developer account and App Groups turned on.",
                        systemImage: "exclamationmark.triangle.fill")
                }
            }
            StepSection(
                steps: [
                    "Lock your iPhone, wake it and hold your finger on the Lock Screen.",
                    "Tap Customize and choose the Lock Screen.",
                    "Tap the area below the clock.",
                    "Choose Daily Calc, swipe to the wide or the round widget and tap it.",
                    "Close the list and tap Done."
                ],
                note: "The wide widget takes two of the four spaces and the round one takes one. In the round one, the month is on top and today is below in bold. Tap either to add a purchase.")
        }
        .navigationTitle("Lock Screen widget")
        .navigationBarTitleDisplayMode(.inline)
    }
}
