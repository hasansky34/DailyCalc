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
                    NavigationLink("Daily and monthly limits") { LimitsView(ledger: ledger) }
                    CurrencyPicker(currency: currency)
                } footer: {
                    Text("Changing the currency changes the symbol. It doesn’t convert amounts.")
                }

                Section {
                    Toggle("Ask about leftover money", isOn: asksEachMorning)
                    if ledger.asksEachMorning {
                        DatePicker("Time", selection: morningTime, displayedComponents: .hourAndMinute)
                    }
                    if notificationsDenied {
                        Button("Turn on notifications in Settings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                    }
                } header: {
                    Text("Every morning")
                } footer: {
                    if notificationsDenied {
                        Text("Notifications are off, so the app can’t ask in the morning or tell you to split a purchase.")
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

    private var asksEachMorning: Binding<Bool> {
        Binding(get: { ledger.asksEachMorning }, set: { new in model.change { ledger, _ in ledger.asksEachMorning = new } })
    }

    private var morningTime: Binding<Date> {
        Binding(
            get: { model.today.date(hour: ledger.morningHour, minute: ledger.morningMinute) },
            set: { new in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: new)
                model.change { ledger, _ in
                    ledger.morningHour = parts.hour ?? 9
                    ledger.morningMinute = parts.minute ?? 0
                }
            })
    }
}

private struct LimitsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ledger: Ledger
    @State private var daily: [Int]
    @State private var monthly: Int

    init(ledger: Ledger) {
        self.ledger = ledger
        let current = ledger.limits[ledger.limits.count - 1]
        _daily = State(initialValue: current.daily)
        _monthly = State(initialValue: current.monthly)
    }

    var body: some View {
        Form {
            LimitFields(daily: $daily, monthly: $monthly, currency: ledger.currency)
            Section {
                EmptyView()
            } footer: {
                if let missing = missingLimit(daily: daily, monthly: monthly) {
                    Text("\(missing) to save.")
                } else {
                    Text("New limits start today. Past days keep the limits they had.")
                }
            }
        }
        .navigationTitle("Limits")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) {
                    model.change { $0.setLimits(daily: daily, monthly: monthly, from: $1) }
                    dismiss()
                }
                .disabled(missingLimit(daily: daily, monthly: monthly) != nil)
            }
        }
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
                    "Choose Daily Calc and tap the widget to add it.",
                    "Close the list and tap Done."
                ],
                note: "The widget takes two of the four spaces. Tap it any time to add a purchase.")
        }
        .navigationTitle("Lock Screen widget")
        .navigationBarTitleDisplayMode(.inline)
    }
}
