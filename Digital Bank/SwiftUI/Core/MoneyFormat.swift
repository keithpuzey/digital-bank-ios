//
//  MoneyFormat.swift
//  Digital Bank
//
//  Money in the user's display currency. API amounts are always USD: format them with `format`; convert user
//  input (typed in the display currency) back to USD with `parseInput` / `toUsd` before sending.
//  Screens that show amounts hold `@ObservedObject private var money = MoneyFormat.shared` so they re-render when
//  the currency changes.
//

import Foundation

extension Decimal {
    /// Rounds half-up (away from zero on .5) to `scale` decimal places.
    func rounded(scale: Int) -> Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }

    var isPositive: Bool { self > 0 }
    var isNegativeValue: Bool { self < 0 }
    var doubleValue: Double { NSDecimalNumber(decimal: self).doubleValue }
    var intValue: Int { NSDecimalNumber(decimal: self).intValue }
}

/// A display currency from GET api/v1/currencies. `unitsPerUsd` converts USD -> this currency.
struct DisplayCurrency: Equatable, Identifiable {
    let code: String
    let symbol: String
    let label: String
    let flag: String?
    let decimals: Int
    let unitsPerUsd: Decimal

    var id: String { code }

    static let usd = DisplayCurrency(code: "USD", symbol: "$", label: "US Dollar", flag: "us", decimals: 2, unitsPerUsd: 1)

    /// Flag emoji for a 2-letter `flag` code ("eu" -> flag), or nil.
    var flagEmoji: String? {
        guard let letters = flag?.trimmingCharacters(in: .whitespaces).uppercased(),
              letters.count == 2,
              letters.unicodeScalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) else { return nil }
        var result = ""
        for scalar in letters.unicodeScalars {
            if let flagScalar = UnicodeScalar(0x1F1E6 + scalar.value - 65) {
                result.unicodeScalars.append(flagScalar)
            }
        }
        return result
    }

    /// Nil when the API item is unusable (no code or a non-positive rate).
    static func from(_ api: Currency) -> DisplayCurrency? {
        guard let code = api.code?.trimmingCharacters(in: .whitespaces).uppercased(), !code.isEmpty,
              let rate = api.unitsPerUsd, rate > 0 else { return nil }
        let symbol = (api.symbol?.isEmpty == false) ? api.symbol! : code
        return DisplayCurrency(code: code, symbol: symbol, label: api.label ?? code, flag: api.flag,
                               decimals: min(max(api.decimals ?? 2, 0), 4), unitsPerUsd: rate)
    }
}

final class MoneyFormat: ObservableObject {

    static let shared = MoneyFormat()

    @Published private(set) var current: DisplayCurrency = .usd
    private var rates: [DisplayCurrency] = [.usd]
    private(set) var isLoaded = false

    private static let usdScale = 2

    var available: [DisplayCurrency] { rates }

    // MARK: Loading

    /// Loads the currency rates (once, or again when `force`). Returns true when rates are available.
    @discardableResult
    func refresh(force: Bool = false) async -> Bool {
        if isLoaded && !force { return true }
        switch await Bank.currencies() {
        case .success(let list):
            let parsed = list.compactMap { DisplayCurrency.from($0) }
            guard !parsed.isEmpty else { return false }
            await MainActor.run { setRates(parsed) }
            return true
        case .failure:
            return false
        }
    }

    func setRates(_ parsed: [DisplayCurrency]) {
        guard !parsed.isEmpty else { return }
        rates = parsed
        isLoaded = true
        current = parsed.first(where: { $0.code == current.code })
            ?? parsed.first(where: { $0.code == "USD" })
            ?? parsed[0]
    }

    /// Selects `code` if its rate is known; returns false otherwise (selection unchanged).
    @discardableResult
    func select(_ code: String?) -> Bool {
        guard let code = code?.trimmingCharacters(in: .whitespaces).uppercased(),
              let currency = rates.first(where: { $0.code == code }) else { return false }
        current = currency
        return true
    }

    /// Persists the selection on the server, then applies it locally.
    func saveSelection(_ code: String) async -> ApiResult<Void> {
        switch await Bank.setUserCurrency(code) {
        case .success(let saved):
            await MainActor.run { _ = select(saved.code ?? code) }
            return .success(())
        case .failure(let error):
            return .failure(error)
        }
    }

    /// Back to USD and no cached rates (sign-out).
    func reset() {
        rates = [.usd]
        isLoaded = false
        current = .usd
    }

    // MARK: Conversion

    /// USD -> display currency, rounded half-up to the currency's decimals.
    func toDisplay(_ usd: Decimal, in currency: DisplayCurrency? = nil) -> Decimal {
        let c = currency ?? current
        return (usd * c.unitsPerUsd).rounded(scale: c.decimals)
    }

    /// Display currency -> USD, rounded half-up to cents (what the API expects).
    func toUsd(_ amount: Decimal, in currency: DisplayCurrency? = nil) -> Decimal {
        let c = currency ?? current
        return (amount / c.unitsPerUsd).rounded(scale: MoneyFormat.usdScale)
    }

    // MARK: Formatting

    /// Formats a USD API amount in the display currency, e.g. "EUR 1,234.50" / "-$5.00". "" for nil.
    func format(_ usd: Decimal?) -> String {
        guard let usd = usd else { return "" }
        return formatDisplayAmount(toDisplay(usd))
    }

    /// Like `format` with an explicit "+" for positive amounts (credits).
    func formatSigned(_ usd: Decimal?) -> String {
        guard let usd = usd else { return "" }
        let text = format(usd)
        return toDisplay(usd) > 0 ? "+" + text : text
    }

    /// Formats an amount that is already in the display currency (e.g. an input preview).
    func formatDisplayAmount(_ amount: Decimal, in currency: DisplayCurrency? = nil) -> String {
        let c = currency ?? current
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = c.decimals
        formatter.maximumFractionDigits = c.decimals
        formatter.roundingMode = .halfUp
        let absolute = amount < 0 ? -amount : amount
        let number = formatter.string(from: NSDecimalNumber(decimal: absolute)) ?? "\(absolute)"
        let symbol = c.symbol
        let letters = symbol.count > 1 && symbol.allSatisfy { $0.isLetter }
        let body = letters ? "\(symbol) \(number)" : symbol + number
        return amount < 0 ? "-" + body : body
    }

    // MARK: Input

    /// Validates text typed in the display currency. Returns a user-facing message, or nil when valid
    /// (positive, at most `decimals` places, and at least one US cent after conversion).
    func validateInput(_ text: String?, in currency: DisplayCurrency? = nil) -> String? {
        let c = currency ?? current
        guard let (value, fraction) = parseNumber(text, c) else { return "Please enter a valid amount" }
        if fraction > c.decimals {
            return c.decimals == 0 ? "\(c.code) amounts can't have decimals"
                                   : "Amount can have at most \(c.decimals) decimal places"
        }
        if value <= 0 { return "Amount must be greater than zero" }
        if toUsd(value, in: c) <= 0 { return "Amount is too small" }
        return nil
    }

    /// Parses display-currency input and converts it to USD (2 decimals); nil if `validateInput` fails.
    func parseInput(_ text: String?, in currency: DisplayCurrency? = nil) -> Decimal? {
        let c = currency ?? current
        guard validateInput(text, in: c) == nil, let (value, _) = parseNumber(text, c) else { return nil }
        return toUsd(value, in: c)
    }

    /// USD amount -> plain number for prefilling an input in the display currency (e.g. "1234.5").
    func toInputText(_ usd: Decimal) -> String {
        let value = toDisplay(usd)
        var text = "\(value)"
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }

    /// Parses a non-negative display-currency amount (e.g. monthly debts, where 0 is valid) to USD.
    /// Returns nil when the text isn't a valid amount.
    func parseNonNegative(_ text: String?) -> Decimal? {
        let trimmed = text?.trimmingCharacters(in: .whitespaces) ?? ""
        if trimmed.isEmpty { return nil }
        guard let (value, _) = parseNumber(trimmed, current) else { return nil }
        if value == 0 { return 0 }
        return parseInput(trimmed)
    }

    /// Returns the value and the number of significant fraction digits (trailing zeros ignored).
    private func parseNumber(_ text: String?, _ currency: DisplayCurrency) -> (Decimal, Int)? {
        var cleaned = text?.trimmingCharacters(in: .whitespaces) ?? ""
        cleaned = cleaned.replacingOccurrences(of: currency.symbol, with: "")
            .replacingOccurrences(of: currency.code, with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        if cleaned.isEmpty { return nil }
        guard cleaned.range(of: "^(\\d+(\\.\\d*)?|\\.\\d+)$", options: .regularExpression) != nil else { return nil }
        guard let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        var fraction = 0
        if let dot = cleaned.firstIndex(of: ".") {
            var digits = String(cleaned[cleaned.index(after: dot)...])
            while digits.hasSuffix("0") { digits.removeLast() }
            fraction = digits.count
        }
        return (value, fraction)
    }
}

// MARK: - Dates

enum Dates {

    private static let posix = Locale(identifier: "en_US_POSIX")

    private static func formatter(_ pattern: String, utc: Bool = false) -> DateFormatter {
        let f = DateFormatter()
        f.locale = posix
        f.dateFormat = pattern
        if utc { f.timeZone = TimeZone(identifier: "UTC") }
        return f
    }

    /// "2026-12-07" or a timestamp -> Date (device zone for timestamps); nil if unparseable.
    static func parseDate(_ value: String?) -> Date? {
        let text = value?.trimmingCharacters(in: .whitespaces) ?? ""
        if text.isEmpty { return nil }
        if text.count == 10, let d = formatter("yyyy-MM-dd").date(from: text) { return d }
        if let instant = parseInstant(text) { return instant }
        return formatter("yyyy-MM-dd").date(from: String(text.prefix(10)))
    }

    /// ISO-8601 timestamp with offset ("...+00:00", "...Z") or without (treated as UTC).
    static func parseInstant(_ value: String?) -> Date? {
        let text = value?.trimmingCharacters(in: .whitespaces) ?? ""
        if text.isEmpty { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: text) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: text) { return d }
        for pattern in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss"] {
            if let d = formatter(pattern, utc: true).date(from: text) { return d }
        }
        return nil
    }

    /// "Dec 7, 2026" (falls back to the raw value).
    static func formatDate(_ value: String?) -> String {
        guard let date = parseDate(value) else { return value ?? "" }
        return formatter("MMM d, yyyy").string(from: date)
    }

    /// "Dec 7" in the current year, otherwise "Dec 7, 2026".
    static func formatShortDate(_ value: String?) -> String {
        guard let date = parseDate(value) else { return value ?? "" }
        let cal = Calendar.current
        if cal.component(.year, from: date) == cal.component(.year, from: Date()) {
            return formatter("MMM d").string(from: date)
        }
        return formatter("MMM d, yyyy").string(from: date)
    }

    /// "2026-12" -> "Dec 2026" (`long` = "December 2026").
    static func formatMonth(_ value: String?, long: Bool = false) -> String {
        let text = value?.trimmingCharacters(in: .whitespaces) ?? ""
        guard let date = formatter("yyyy-MM").date(from: text) else { return text }
        return formatter(long ? "MMMM yyyy" : "MMM yyyy").string(from: date)
    }

    /// "2026-07" -> "Jul" (falls back to the first word of `label`).
    static func shortMonth(_ month: String?, label: String? = nil) -> String {
        let text = month?.trimmingCharacters(in: .whitespaces) ?? ""
        if let date = formatter("yyyy-MM").date(from: text) { return formatter("MMM").string(from: date) }
        return label?.components(separatedBy: " ").first ?? ""
    }

    /// Date -> API format "2026-12-07".
    static func toApi(_ date: Date) -> String {
        formatter("yyyy-MM-dd").string(from: date)
    }

    static func parseApiDate(_ text: String?) -> Date? {
        let value = text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard value.count == 10, value.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil else { return nil }
        return formatter("yyyy-MM-dd").date(from: value)
    }

    /// "Just now", "5m ago", "3h ago", "Yesterday 4:05 PM", "Dec 7" / "Dec 7, 2025".
    static func relative(_ timestamp: String?, now: Date = Date()) -> String {
        guard let instant = parseInstant(timestamp) else { return formatShortDate(timestamp) }
        let elapsed = now.timeIntervalSince(instant)
        let cal = Calendar.current
        if elapsed < 60 { return "Just now" }
        if elapsed < 3600 { return "\(Int(elapsed / 60))m ago" }
        if elapsed < 86400 && cal.isDate(instant, inSameDayAs: now) { return "\(Int(elapsed / 3600))h ago" }
        if cal.isDate(instant, inSameDayAs: cal.date(byAdding: .day, value: -1, to: now) ?? now) {
            return "Yesterday " + formatter("h:mm a").string(from: instant)
        }
        if cal.component(.year, from: instant) == cal.component(.year, from: now) {
            return formatter("MMM d").string(from: instant)
        }
        return formatter("MMM d, yyyy").string(from: instant)
    }
}
