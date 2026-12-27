import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var currency = Currency.euro
    @State private var monthly = 0
    @State private var spentBefore = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MoneyField(title: "Per month", amount: $monthly, currency: currency)
                } footer: {
                    Text("What you want to spend each month, without fixed bills like rent. Each day gets an equal share of what’s left.")
                }
                .listRowBackground(Color.card)
                Section {
                    MoneyField(title: "Spent so far", amount: $spentBefore, currency: currency)
                } header: {
                    Text(Day.today.month.name)
                } footer: {
                    if monthly > 0 {
                        Text("That leaves \(currency.string(perDay)) a day for the rest of the month.")
                    } else {
                        Text("What you’ve already spent this month. A rough number is fine.")
                    }
                }
                .listRowBackground(Color.card)
                Section {
                    CurrencyPicker(currency: $currency)
                } footer: {
                    Text("Next, your iPhone asks about notifications. Daily Calc uses them to tell you when a purchase puts you over, and when 70% of the month is spent.")
                }
                .listRowBackground(Color.card)
            }
            .softPage()
            .navigationTitle("Set your limit")
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: 8) {
                    if monthly == 0 {
                        Text("Enter a monthly limit to start.").font(.footnote)
                    }
                    Button(action: start) {
                        Text("Start").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(monthly == 0)
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var perDay: Int {
        let today = Day.today
        return max(monthly - spentBefore, 0) / (today.month.lastDay - today + 1)
    }

    private func start() {
        let today = Day.today
        var ledger = Ledger(
            currency: currency, startDay: today,
            limits: [Limits(from: today, monthly: monthly)])
        ledger.spentBeforeStart = spentBefore
        Task {
            await Notifier.askPermission()
            model.start(with: ledger)
            model.open(.applePayGuide)
        }
    }
}

struct CurrencyPicker: View {
    @Binding var currency: Currency

    var body: some View {
        Picker("Currency", selection: $currency) {
            ForEach(codes, id: \.self) { code in
                Text("\(Locale.current.localizedString(forCurrencyCode: code) ?? code) (\(code))")
                    .tag(Currency(code: code))
            }
        }
        .pickerStyle(.navigationLink)
    }

    private var codes: [String] {
        let common = Locale.commonISOCurrencyCodes
        return common.contains(currency.code) ? common : [currency.code] + common
    }
}
