import Foundation

/// Gli importi sono salvati come interi in centesimi per evitare errori di arrotondamento.
enum Money {
    static var currencyCode: String {
        UserDefaults.standard.string(forKey: SettingsKeys.currency) ?? "EUR"
    }

    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "it_IT")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()

    private static let compactFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "it_IT")
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 0
        return f
    }()

    static func format(_ cents: Int) -> String {
        formatter.currencyCode = currencyCode
        return formatter.string(from: NSNumber(value: Double(cents) / 100)) ?? "\(Double(cents) / 100)"
    }

    /// Senza decimali, per assi dei grafici e totali grandi.
    static func formatCompact(_ cents: Int) -> String {
        compactFormatter.currencyCode = currencyCode
        return compactFormatter.string(from: NSNumber(value: Double(cents) / 100)) ?? "\(cents / 100)"
    }

    static var symbol: String {
        formatter.currencyCode = currencyCode
        return formatter.currencySymbol ?? "€"
    }

    /// Converte il testo digitato ("12,50", "12.5", "3") in centesimi.
    static func parse(_ text: String) -> Int? {
        let cleaned = text.filter { $0.isNumber || $0 == "," || $0 == "." }
        guard !cleaned.isEmpty else { return nil }
        if let sep = cleaned.lastIndex(where: { $0 == "," || $0 == "." }) {
            let intDigits = String(cleaned[..<sep].filter(\.isNumber))
            let fracDigits = String(cleaned[cleaned.index(after: sep)...].filter(\.isNumber).prefix(2))
            let intPart = Int(intDigits.isEmpty ? "0" : intDigits) ?? 0
            let padded = fracDigits.padding(toLength: 2, withPad: "0", startingAt: 0)
            let fracPart = Int(padded) ?? 0
            return intPart * 100 + fracPart
        }
        guard let value = Int(cleaned) else { return nil }
        return value * 100
    }

    /// Testo da mettere in un campo di modifica (es. 1250 → "12,50").
    static func editString(_ cents: Int) -> String {
        guard cents != 0 else { return "" }
        let value = abs(cents)
        let frac = value % 100
        return frac == 0 ? "\(value / 100)" : String(format: "%d,%02d", value / 100, frac)
    }
}
