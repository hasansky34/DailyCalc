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
                    PageHeader("Set your limit") { EmptyView() }
                }
                Section {
                    MoneyField(title: "Per month", amount: $monthly, currency: currency)
                } footer: {
                    Text("What you want to spend each month, without fixed bills like rent. Each day gets an equal share of what’s left.")
                        .foregroundStyle(Color.soft)
                }
                .glassRows()
                Section {
                    MoneyField(title: "Spent so far", amount: $spentBefore, currency: currency)
                } header: {
                    GlassHeader(LocalizedStringKey(Day.today.month.name))
                } footer: {
                    Text(monthly > 0
                         ? "That leaves \(currency.string(perDay)) a day for the rest of the month."
                         : "What you’ve already spent this month. A rough number is fine.")
                        .foregroundStyle(Color.soft)
                }
                .glassRows()
                Section {
                    CurrencyPicker(currency: $currency, isMenu: true)
                } footer: {
                    Text("Next, your iPhone asks about notifications. Daily Calc uses them to tell you when a purchase puts you over, and when 70% of the month is spent.")
                        .foregroundStyle(Color.soft)
                }
                .glassRows()
            }
            .contentMargins(.top, 0, for: .scrollContent)
            .glassPage("Set your limit")
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: 8) {
                    if monthly == 0 {
                        Text("Enter a monthly limit to start.")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Color.white)
                    }
                    Button(action: start) {
                        Text("Start")
                            .fontWeight(.semibold)
                            .foregroundStyle(monthly == 0 ? Color.soft : Color.deepTeal)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Color.white)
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
    /// A menu that opens in place. Otherwise the list gets a page of its own.
    var isMenu = false

    var body: some View {
        if isMenu {
            Picker("Currency", selection: $currency) {
                Section { options(frequent) }
                Section { options(codes.filter { !frequent.contains($0) }) }
            }
            .pickerStyle(.menu)
        } else {
            Picker("Currency", selection: $currency) { options(codes) }
                .pickerStyle(.navigationLink)
        }
    }

    private func options(_ codes: [String]) -> some View {
        ForEach(codes, id: \.self) { code in
            Text("\(Locale.current.localizedString(forCurrencyCode: code) ?? code) (\(code))")
                .tag(Currency(code: code))
        }
    }

    /// Your country's currency and the big ones come first, so the long menu rarely needs scrolling.
    private var frequent: [String] {
        let big = ["EUR", "USD", "GBP", "CHF", "JPY"]
        guard let own = Locale.current.currency?.identifier, !big.contains(own), codes.contains(own) else { return big }
        return [own] + big
    }

    private var codes: [String] {
        let common = Locale.commonISOCurrencyCodes
        return common.contains(currency.code) ? common : [currency.code] + common
    }
}
