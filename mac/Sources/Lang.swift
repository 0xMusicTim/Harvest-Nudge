import Foundation

/// Languages. The English text is the key: L.tr("Clock in") returns the translation for the current language,
/// or the English text when there isn't one. Plurals carry every form a language needs ("{0} day|{0} days" →
/// Russian "{0} день|{0} дня|{0} дней", Slovenian four forms). Tables live in LangData.swift (shared with Windows).
enum L {
    static let codes = ["en", "ru", "sl", "es", "pt"]
    static private(set) var code = "en"
    static private(set) var locale = Locale(identifier: "en_US")
    private static var table: [String: String]?

    static func nativeName(_ code: String) -> String {
        switch code {
        case "ru": return "Русский"
        case "sl": return "Slovenščina"
        case "es": return "Español"
        case "pt": return "Português"
        default: return "English"
        }
    }

    /// The system language, when we have it; English otherwise.
    static func detect() -> String {
        for pref in Locale.preferredLanguages {
            let c = String(pref.prefix(2)).lowercased()
            if codes.contains(c) { return c }
            return "en"   // only the top preference counts
        }
        return "en"
    }

    private static func localeId(_ code: String) -> String {
        switch code {
        case "ru": return "ru_RU"
        case "sl": return "sl_SI"
        case "es": return "es_AR"
        case "pt": return "pt_BR"
        default: return "en_US"
        }
    }

    /// Switches language; nil/empty/unknown = follow the system.
    static func set(_ requested: String?) {
        var c = requested ?? ""
        if c.isEmpty || !codes.contains(c) { c = detect() }
        code = c
        locale = Locale(identifier: localeId(c))
        table = c == "en" ? nil : LangData.table(c)
        formatters.removeAll()
    }

    static func has(_ en: String) -> Bool { return table == nil || table![en] != nil }

    /// The tables are shared with Windows, so the shortcut is spelled the Mac way here.
    static func tr(_ en: String) -> String {
        let s = table?[en] ?? en
        return s.contains("Ctrl+Alt+H") ? s.replacingOccurrences(of: "Ctrl+Alt+H", with: "⌃⌥H") : s
    }

    /// Fills {0}, {1}… like .NET's string.Format (the tables are shared with the Windows app).
    static func fill(_ format: String, _ args: [Any]) -> String {
        var out = ""
        var i = format.startIndex
        while i < format.endIndex {
            let ch = format[i]
            if ch == "{", let close = format[i...].firstIndex(of: "}"), let n = Int(format[format.index(after: i)..<close]), n >= 0, n < args.count {
                out += String(describing: args[n])
                i = format.index(after: close)
            } else {
                out.append(ch)
                i = format.index(after: i)
            }
        }
        return out
    }

    static func f(_ en: String, _ args: Any...) -> String { return fill(tr(en), args) }

    /// p(3, "{0} day", "{0} days") → "3 days" / "3 дня" / "3 dnevi". Extra values fill {1}, {2}…
    static func p(_ n: Int, _ one: String, _ other: String, _ more: Any...) -> String {
        let forms = tr(one + "|" + other).components(separatedBy: "|")
        let i = pluralIndex(code, n)
        let form = forms[min(i, forms.count - 1)]
        return fill(form, [N(n)] + more)
    }

    /// Which plural form to use (CLDR rules for integers).
    static func pluralIndex(_ code: String, _ n0: Int) -> Int {
        let n = abs(n0)
        switch code {
        case "ru":
            if n % 10 == 1 && n % 100 != 11 { return 0 }
            if n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14) { return 1 }
            return 2
        case "sl":
            if n % 100 == 1 { return 0 }
            if n % 100 == 2 { return 1 }
            if n % 100 == 3 || n % 100 == 4 { return 2 }
            return 3
        case "pt":
            return n <= 1 ? 0 : 1
        default:
            return n == 1 ? 0 : 1
        }
    }

    // MARK: dates & durations

    private static var formatters: [String: DateFormatter] = [:]
    private static func fmt(_ f: String, _ d: Date) -> String {
        let df: DateFormatter
        if let x = formatters[f] { df = x } else {
            df = DateFormatter()
            df.locale = locale
            df.calendar = Calendar(identifier: .gregorian)
            df.timeZone = TimeZone.current
            df.dateFormat = f
            formatters[f] = df
        }
        return df.string(from: d)
    }

    private static func cap(_ s: String) -> String {
        guard let first = s.first else { return s }
        return String(first).uppercased(with: locale) + s.dropFirst()
    }
    private static var en: Bool { return code == "en" }

    /// Mon · Пн · Pon.
    static func dow(_ d: Date) -> String { return cap(fmt("EEE", d)) }
    /// Monday · Понедельник
    static func dowLong(_ d: Date) -> String { return cap(fmt("EEEE", d)) }
    /// "16." in Slovenian, "16" elsewhere.
    private static func day(_ d: Date) -> String { return fmt("d", d) + (code == "sl" ? "." : "") }
    /// Nov 16 · 16 нояб. · 16. nov.
    static func dayMonth(_ d: Date) -> String { return en ? fmt("MMM d", d) : day(d) + " " + fmt("MMM", d) }
    /// Mon, Nov 16 · Пн, 16 нояб.
    static func dowDayMonth(_ d: Date) -> String { return dow(d) + ", " + dayMonth(d) }
    /// Monday, Nov 16 · Понедельник, 16 ноября · Lunes, 16 de noviembre
    static func longDate(_ d: Date) -> String {
        if en { return dowLong(d) + ", " + fmt("MMM d", d) }
        // the format-context month is genitive in Russian (ноября); es/pt say "16 de noviembre"
        return dowLong(d) + ", " + day(d) + (code == "es" || code == "pt" ? " de " : " ") + fmt("MMMM", d)
    }

    /// Nov 16 – 22, 2026 · 16–22 нояб. 2026
    static func weekRange(_ ws: Date) -> String {
        let we = T.addDays(ws, 6)
        let cal = T.cal
        let sameYear = cal.component(.year, from: ws) == cal.component(.year, from: we)
        let sameMonth = sameYear && cal.component(.month, from: ws) == cal.component(.month, from: we)
        if en {
            if !sameYear { return fmt("MMM d, yyyy", ws) + " – " + fmt("MMM d, yyyy", we) }
            if !sameMonth { return fmt("MMM d", ws) + " – " + fmt("MMM d, yyyy", we) }
            return fmt("MMM d", ws) + " – " + fmt("d, yyyy", we)
        }
        if !sameYear { return dayMonth(ws) + " " + fmt("yyyy", ws) + " – " + dayMonth(we) + " " + fmt("yyyy", we) }
        if !sameMonth { return dayMonth(ws) + " – " + dayMonth(we) + " " + fmt("yyyy", we) }
        return day(ws) + "–" + dayMonth(we) + " " + fmt("yyyy", we)
    }

    /// 5hr, 30min · 5 ч 30 мин
    static func long(_ min0: Int) -> String {
        let m0 = max(0, min0)
        let h = m0 / 60, m = m0 % 60
        if h == 0 { return f("{0}min", m) }
        if m == 0 { return f("{0}hr", h) }
        return f("{0}hr, {1}min", h, m)
    }

    /// today · yesterday · 3 days ago · last week · Nov 2
    static func ago(_ when: Date?, _ now: Date) -> String {
        guard let w = when else { return "" }
        let days = T.daysBetween(T.workDay(w), T.workDay(now))
        if days <= 0 { return tr("today") }
        if days == 1 { return tr("yesterday") }
        if days < 7 { return p(days, "{0} day ago", "{0} days ago") }
        if days < 14 { return tr("last week") }
        return dayMonth(w)
    }

    private static var numberFormatter: NumberFormatter?
    /// Thousands separators the local way: 8,987 · 8 987 · 8.987
    static func N(_ n: Int) -> String {
        let nf = NumberFormatter()
        nf.locale = locale
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 0
        return nf.string(from: NSNumber(value: n)) ?? String(n)
    }
    /// 12.5 · 12,5 (one decimal at most)
    static func N1(_ v: Double) -> String {
        let nf = NumberFormatter()
        nf.locale = locale
        nf.numberStyle = .decimal
        nf.minimumFractionDigits = 0
        nf.maximumFractionDigits = 1
        nf.usesGroupingSeparator = false
        return nf.string(from: NSNumber(value: v)) ?? String(v)
    }
}
