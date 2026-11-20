import Foundation
import SwiftData

// MARK: - Conti

extension Account {
    /// Saldo considerando i movimenti precedenti a `date` (o tutti se nil).
    func balance(before date: Date? = nil) -> Int {
        var total = initialBalanceCents
        for e in entries ?? [] {
            if let date, e.date >= date { continue }
            switch e.kind {
            case .income: total += e.amountCents
            case .expense, .transfer: total -= e.amountCents
            }
        }
        for e in incomingEntries ?? [] where e.kind == .transfer {
            if let date, e.date >= date { continue }
            total += e.amountCents
        }
        return total
    }

    var balanceCents: Int { balance() }
}

extension Array where Element == Account {
    var defaultAccount: Account? {
        first { $0.isDefault && !$0.isArchived } ?? first { !$0.isArchived }
    }
}

@MainActor
enum AccountService {
    static func allAccounts(_ context: ModelContext) -> [Account] {
        (try? context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
    }

    static func makeDefault(_ account: Account, context: ModelContext) {
        for a in allAccounts(context) {
            a.isDefault = (a.id == account.id)
        }
    }

    /// Garantisce che esista esattamente un conto predefinito tra quelli attivi.
    static func ensureDefault(context: ModelContext) {
        let all = allAccounts(context)
        for a in all where a.isArchived && a.isDefault {
            a.isDefault = false
        }
        let active = all.filter { !$0.isArchived }
        let defaults = active.filter { $0.isDefault }
        if defaults.count > 1 {
            for a in defaults.dropFirst() { a.isDefault = false }
        }
        if defaults.isEmpty, let first = active.first {
            first.isDefault = true
        }
    }
}

// MARK: - Categorie

extension Category {
    func spentCents(in interval: DateInterval) -> Int {
        (entries ?? [])
            .filter { $0.kind == .expense && interval.containsHalfOpen($0.date) }
            .reduce(0) { $0 + $1.amountCents }
    }
}

// MARK: - Ricorrenti

extension Recurring {
    func date(at index: Int) -> Date? {
        let cal = Calendar.current
        let n = index * max(interval, 1)
        switch frequency {
        case .day: return cal.date(byAdding: .day, value: n, to: startDate)
        case .week: return cal.date(byAdding: .day, value: 7 * n, to: startDate)
        case .month: return cal.date(byAdding: .month, value: n, to: startDate)
        case .year: return cal.date(byAdding: .year, value: n, to: startDate)
        }
    }

    private func isPastEnd(_ date: Date) -> Bool {
        guard let endDate else { return false }
        let cal = Calendar.current
        return cal.startOfDay(for: date) > cal.startOfDay(for: endDate)
    }

    var isFinished: Bool {
        if maxOccurrences > 0 && recordedCount >= maxOccurrences { return true }
        if let next = date(at: nextIndex), isPastEnd(next) { return true }
        return false
    }

    var nextDate: Date? {
        guard isActive, !isFinished else { return nil }
        return date(at: nextIndex)
    }

    var isDue: Bool {
        guard let next = nextDate else { return false }
        return next <= Date()
    }

    /// Prossime scadenze (a partire da quella attuale) fino a `limit`.
    func upcomingDates(until limit: Date, limitCount: Int = 12) -> [Date] {
        guard isActive else { return [] }
        var result: [Date] = []
        var index = nextIndex
        var count = recordedCount
        while result.count < limitCount {
            if maxOccurrences > 0 && count >= maxOccurrences { break }
            guard let d = date(at: index), d <= limit, !isPastEnd(d) else { break }
            result.append(d)
            index += 1
            count += 1
        }
        return result
    }

    /// Costo medio mensile in centesimi.
    var monthlyCents: Double {
        Double(amountCents) * frequency.monthlyFactor / Double(max(interval, 1))
    }

    var frequencyDescription: String {
        let n = max(interval, 1)
        return n == 1 ? "Ogni \(frequency.label(1))" : "Ogni \(n) \(frequency.label(n))"
    }

    func advance() {
        nextIndex += 1
        recordedCount += 1
    }

    @discardableResult
    func record(on date: Date, amountCents: Int, context: ModelContext) -> Movement {
        let entry = Movement(kind: kind, amountCents: amountCents, date: date, note: name)
        context.insert(entry)
        entry.account = account
        entry.toAccount = kind == .transfer ? toAccount : nil
        entry.category = kind == .transfer ? nil : category
        entry.tags = tags ?? []
        entry.recurring = self
        advance()
        return entry
    }
}

@MainActor
enum RecurringEngine {
    /// Registra in automatico le scadenze passate delle ricorrenze con registrazione automatica.
    static func process(context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Recurring>())) ?? []
        var changed = false
        for r in all where r.isActive && r.autoRecord && r.account != nil {
            var safety = 0
            while let next = r.nextDate, next <= Date(), safety < 1000 {
                r.record(on: next, amountCents: r.amountCents, context: context)
                safety += 1
                changed = true
            }
        }
        if changed { try? context.save() }
    }
}

// MARK: - Spese abituali

@MainActor
extension QuickExpense {
    @discardableResult
    func record(amountCents: Int, defaultAccount: Account?, context: ModelContext) -> Movement? {
        guard amountCents > 0, let target = account ?? defaultAccount else { return nil }
        let entryKind: EntryKind = kind == .income ? .income : .expense
        let entry = Movement(kind: entryKind, amountCents: amountCents, date: Date(), note: name)
        context.insert(entry)
        entry.account = target
        entry.category = category
        entry.tags = tags ?? []
        try? context.save()
        if entryKind == .expense {
            BudgetMonitor.check(category: category)
        }
        return entry
    }
}

// MARK: - Budget

@MainActor
enum BudgetMonitor {
    /// Invia una notifica la prima volta che la spesa del mese supera l'80% o il 100% del budget.
    static func check(category: Category?) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: SettingsKeys.budgetAlerts),
              let category,
              let budget = category.budgets?.first,
              budget.limitCents > 0 else { return }

        let period = Periods.month(containing: Date())
        let spent = category.spentCents(in: period)
        let percent = Double(spent) / Double(budget.limitCents) * 100
        let base = "budget.\(category.id.uuidString).\(Int(period.start.timeIntervalSince1970))"

        var threshold: Int?
        for t in [80, 100] where percent >= Double(t) {
            let key = "\(base).\(t)"
            if !defaults.bool(forKey: key) {
                defaults.set(true, forKey: key)
                threshold = t
            }
        }
        guard let threshold else { return }

        let title = threshold >= 100
            ? "Budget superato: \(category.name)"
            : "Budget quasi esaurito: \(category.name)"
        let body = "Hai speso \(Money.format(spent)) su \(Money.format(budget.limitCents)) in questo periodo."
        Notifier.notifyNow(id: key(base, threshold), title: title, body: body)
    }

    private static func key(_ base: String, _ t: Int) -> String { "\(base).\(t).notif" }
}
