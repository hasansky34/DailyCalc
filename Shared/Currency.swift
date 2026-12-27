import Foundation

/// Amounts are whole numbers of the smallest unit (cents, fils), so nothing is lost to rounding.
struct Currency: Codable, Hashable, Sendable {
    var code: String

    static let euro = Currency(code: "EUR")

    var fractionDigits: Int {
        switch code {
        case "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "VND", "VUV", "XAF", "XOF", "XPF":
            return 0
        case "BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND":
            return 3
        default:
            return 2
        }
    }

    var unit: Int {
        var result = 1
        for _ in 0..<fractionDigits { result *= 10 }
        return result
    }

    var symbol: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        return formatter.currencySymbol ?? code
    }

    /// "$12.50", or "$12" for a whole amount.
    func string(_ amount: Int, signed: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        let digits = amount % unit == 0 ? 0 : fractionDigits
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        let value = Decimal(amount) / Decimal(unit)
        let text = formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
        return signed && amount > 0 ? "+" + text : text
    }

    /// "1,200" in whole euros with no symbol. It rounds down, so it never shows more than you have.
    func whole(_ amount: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        let value = Int((Double(amount) / Double(unit)).rounded(.down))
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// "12.50" with no symbol, for a text field.
    func plain(_ amount: Int, locale: Locale = .current) -> String {
        let whole = amount / unit
        let rest = amount % unit
        guard rest != 0 else { return String(whole) }
        let digits = String(rest)
        let padding = String(repeating: "0", count: fractionDigits - digits.count)
        return "\(whole)\(locale.decimalSeparator ?? ".")\(padding)\(digits)"
    }

    /// Reads "12.5", "$1,234.56", "1.234,56 €", "AED 12.50" or "١٢٫٥٠".
    /// Returns nil when there is no usable number.
    func parse(_ text: String, locale: Locale = .current) -> Int? {
        let points: Set<Character> = [".", ",", "٫", "٬"]
        let characters = Array(text)
        guard !characters.contains("-"), !characters.contains("−") else { return nil }

        // Keep digits, and only those separators that sit between two digits.
        // That drops the dots in "Rs." and "د.إ.".
        var kept: [Character] = []
        for (index, character) in characters.enumerated() {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                kept.append(Character(String(digit)))
            } else if points.contains(character) {
                let before = index > 0 && characters[index - 1].wholeNumberValue != nil
                let after = index + 1 < characters.count && characters[index + 1].wholeNumberValue != nil
                if after && (before || kept.isEmpty && index == 0) { kept.append(character) }
            }
        }

        let separators = kept.filter { points.contains($0) }
        var decimalIndex: Int?
        if let last = kept.lastIndex(where: { points.contains($0) }) {
            let digitsAfter = kept.count - last - 1
            let separator = kept[last]
            if separator == "٬" {
                decimalIndex = nil
            } else if separator == "٫" || Set(separators).count > 1 {
                decimalIndex = last
            } else if separators.count > 1 {
                decimalIndex = nil
            } else if digitsAfter == 3 {
                // "1,234" is a thousand, unless this currency has three decimals and the phone writes them this way.
                decimalIndex = fractionDigits == 3 && String(separator) == locale.decimalSeparator ? last : nil
            } else {
                decimalIndex = last
            }
        }

        let wholeEnd = decimalIndex ?? kept.count
        let whole = kept[..<wholeEnd].filter { !points.contains($0) }
        let fraction = decimalIndex.map { Array(kept[($0 + 1)...]) } ?? []
        guard !whole.isEmpty || !fraction.isEmpty, whole.count <= 12 else { return nil }

        var amount = (Int(String(whole)) ?? 0) * unit
        var scale = unit
        for character in fraction.prefix(fractionDigits) {
            scale /= 10
            amount += (character.wholeNumberValue ?? 0) * scale
        }
        if fraction.count > fractionDigits, let next = fraction[fractionDigits].wholeNumberValue, next >= 5 {
            amount += 1
        }
        return amount
    }
}
