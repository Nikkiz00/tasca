import Foundation

enum PeriodKind: String, CaseIterable, Identifiable {
    case month, year, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: "Mese"
        case .year: "Anno"
        case .custom: "Periodo"
        }
    }
}

extension DateInterval {
    /// Inizio incluso, fine esclusa.
    func containsHalfOpen(_ date: Date) -> Bool {
        date >= start && date < end
    }
}

enum Periods {
    /// Giorno in cui inizia il "mese" per budget e statistiche (1–28).
    static var startDay: Int {
        let value = UserDefaults.standard.integer(forKey: SettingsKeys.monthStartDay)
        return (1...28).contains(value) ? value : 1
    }

    static func month(containing date: Date) -> DateInterval {
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: date)
        var start = cal.date(from: DateComponents(year: c.year, month: c.month, day: startDay)) ?? date
        if (c.day ?? 1) < startDay {
            start = cal.date(byAdding: .month, value: -1, to: start) ?? start
        }
        let end = cal.date(byAdding: .month, value: 1, to: start) ?? start.addingTimeInterval(86400 * 30)
        return DateInterval(start: start, end: end)
    }

    static func year(containing date: Date) -> DateInterval {
        let cal = Calendar.current
        let y = cal.component(.year, from: date)
        let start = cal.date(from: DateComponents(year: y, month: 1, day: 1)) ?? date
        let end = cal.date(byAdding: .year, value: 1, to: start) ?? start.addingTimeInterval(86400 * 365)
        return DateInterval(start: start, end: end)
    }

    static func previous(_ interval: DateInterval, kind: PeriodKind) -> DateInterval {
        let dayBefore = interval.start.addingTimeInterval(-3600)
        switch kind {
        case .month: return month(containing: dayBefore)
        case .year: return year(containing: dayBefore)
        case .custom:
            return DateInterval(start: interval.start.addingTimeInterval(-interval.duration), end: interval.start)
        }
    }

    static func title(_ interval: DateInterval, kind: PeriodKind) -> String {
        let last = interval.end.addingTimeInterval(-1)
        switch kind {
        case .month:
            if startDay == 1 {
                return Formatters.format(interval.start, template: "MMMMy").capitalizedFirst
            }
            return "\(Formatters.format(interval.start, template: "dMMM")) – \(Formatters.format(last, template: "dMMM"))"
        case .year:
            return Formatters.format(interval.start, template: "y")
        case .custom:
            return "\(Formatters.format(interval.start, template: "dMMMy")) – \(Formatters.format(last, template: "dMMMy"))"
        }
    }

    /// Etichetta breve del mese di un periodo (usa il centro del periodo).
    static func shortMonthLabel(_ interval: DateInterval) -> String {
        let mid = interval.start.addingTimeInterval(interval.duration / 2)
        return Formatters.format(mid, template: "MMM").capitalizedFirst
    }
}

enum Formatters {
    static let locale = Locale(identifier: "it_IT")
    private static var cache: [String: DateFormatter] = [:]

    static func format(_ date: Date, template: String) -> String {
        let formatter: DateFormatter
        if let cached = cache[template] {
            formatter = cached
        } else {
            formatter = DateFormatter()
            formatter.locale = locale
            formatter.setLocalizedDateFormatFromTemplate(template)
            cache[template] = formatter
        }
        return formatter.string(from: date)
    }

    static func dayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Oggi" }
        if cal.isDateInYesterday(date) { return "Ieri" }
        let sameYear = cal.component(.year, from: date) == cal.component(.year, from: Date())
        return format(date, template: sameYear ? "EEEEdMMMM" : "EEEEdMMMMy").capitalizedFirst
    }

    static func shortDate(_ date: Date) -> String {
        format(date, template: "dMMM")
    }

    static func relativeDay(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Oggi" }
        if cal.isDateInTomorrow(date) { return "Domani" }
        if cal.isDateInYesterday(date) { return "Ieri" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
        if days > 1 && days < 7 { return "Tra \(days) giorni" }
        return shortDate(date)
    }
}
