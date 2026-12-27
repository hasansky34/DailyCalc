import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var currency = Currency.euro
    @State private var daily = Array(repeating: 0, count: 7)
    @State private var monthly = 0
    @State private var spentBefore = 0

    var body: some View {
        NavigationStack {
            Form {
                LimitFields(daily: $daily, monthly: $monthly, currency: currency)
                Section {
                    MoneyField(title: "Spent so far", amount: $spentBefore, currency: currency)
                } header: {
                    Text(Day.today.month.name)
                } footer: {
                    Text("What you’ve already spent this month, without fixed bills like rent. A rough number is fine.")
                }
                Section {
                    CurrencyPicker(currency: $currency)
                } footer: {
                    Text("Next, your iPhone asks about notifications. Daily Calc uses them to ask about leftover money and to tell you when you go over.")
                }
            }
            .navigationTitle("Set your limits")
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: 8) {
                    if let missing = missingLimit(daily: daily, monthly: monthly) {
                        Text("\(missing) to start.").font(.footnote)
                    }
                    Button(action: start) {
                        Text("Start").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(missingLimit(daily: daily, monthly: monthly) != nil)
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func start() {
        let today = Day.today
        var ledger = Ledger(
            currency: currency, startDay: today,
            limits: [Limits(from: today, daily: daily, monthly: monthly)])
        ledger.spentBeforeStart = spentBefore
        Task {
            await Notifier.askPermission()
            model.start(with: ledger)
            model.open(.applePayGuide)
        }
    }
}

/// What still has to be filled in, or nil when the limits are complete.
func missingLimit(daily: [Int], monthly: Int) -> String? {
    let noDaily = daily.allSatisfy { $0 == 0 }
    if noDaily && monthly == 0 { return "Enter a daily and a monthly limit" }
    if noDaily { return "Enter a daily limit" }
    return monthly == 0 ? "Enter a monthly limit" : nil
}

/// The daily and monthly limits, used at the start and in Settings.
struct LimitFields: View {
    @Binding var daily: [Int]
    @Binding var monthly: Int
    let currency: Currency
    @State private var sameEveryDay: Bool

    init(daily: Binding<[Int]>, monthly: Binding<Int>, currency: Currency) {
        _daily = daily
        _monthly = monthly
        self.currency = currency
        _sameEveryDay = State(initialValue: Set(daily.wrappedValue).count == 1)
    }

    var body: some View {
        Section("Daily limit") {
            Toggle("Same every day", isOn: $sameEveryDay)
                .onChange(of: sameEveryDay) { _, same in
                    if same { daily = Array(repeating: daily[1], count: 7) }
                }
            if sameEveryDay {
                MoneyField(title: "Every day", amount: everyDay, currency: currency)
            } else {
                ForEach(weekdayOrder, id: \.self) { index in
                    MoneyField(title: weekdayNames[index], amount: $daily[index], currency: currency)
                }
            }
        }
        Section {
            MoneyField(title: "Per month", amount: $monthly, currency: currency)
        } header: {
            Text("Monthly limit")
        } footer: {
            if total > 0 {
                Text("Your daily limits add up to \(currency.string(total)) this month. The monthly limit only warns you.")
            } else {
                Text("The monthly limit only warns you. It never changes what you can spend today.")
            }
        }
    }

    private var everyDay: Binding<Int> {
        Binding(get: { daily[1] }, set: { daily = Array(repeating: $0, count: 7) })
    }

    private var total: Int {
        let month = Day.today.month
        return (0..<month.dayCount).reduce(0) { $0 + daily[(month.firstDay + $1).weekday] }
    }

    private var weekdayOrder: [Int] {
        let first = Calendar.current.firstWeekday - 1
        return (0..<7).map { (first + $0) % 7 }
    }

    private var weekdayNames: [String] {
        Calendar(identifier: .gregorian).standaloneWeekdaySymbols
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
