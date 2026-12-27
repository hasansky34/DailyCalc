import AppIntents

/// The action that a Wallet automation in the Shortcuts app runs after each Apple Pay tap.
struct LogPurchaseIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Purchase"
    static let description = IntentDescription("Adds a purchase to today. Use it in a Wallet automation to log Apple Pay taps.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // Text, because Wallet passes the amount with its currency symbol. Optional, because it is sometimes empty.
    @Parameter(title: "Amount")
    var amount: String?

    @Parameter(title: "Merchant")
    var merchant: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$amount) at \(\.$merchant)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let shop = (merchant ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        try await AppModel.shared.logApplePay(amountText: amount ?? "", shop: shop)
        return .result()
    }
}

enum LogPurchaseError: Error, CustomLocalizedStringResourceConvertible {
    case notReady
    case notSaved

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notReady: "Open Daily Calc and set your limits first."
        case .notSaved: "The purchase couldn’t be saved. Add it in Daily Calc."
        }
    }
}
