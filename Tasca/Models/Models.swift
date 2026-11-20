import Foundation
import SwiftData

// MARK: - Enum di supporto

enum EntryKind: String, Codable, CaseIterable, Identifiable {
    case expense, income, transfer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .expense: "Spesa"
        case .income: "Entrata"
        case .transfer: "Trasferimento"
        }
    }
}

enum CategoryKind: String, Codable, CaseIterable, Identifiable {
    case expense, income

    var id: String { rawValue }

    var title: String {
        switch self {
        case .expense: "Spese"
        case .income: "Entrate"
        }
    }
}

enum Frequency: String, Codable, CaseIterable, Identifiable {
    case day, week, month, year

    var id: String { rawValue }

    func label(_ n: Int) -> String {
        switch self {
        case .day: n == 1 ? "giorno" : "giorni"
        case .week: n == 1 ? "settimana" : "settimane"
        case .month: n == 1 ? "mese" : "mesi"
        case .year: n == 1 ? "anno" : "anni"
        }
    }

    var title: String {
        switch self {
        case .day: "Giornaliera"
        case .week: "Settimanale"
        case .month: "Mensile"
        case .year: "Annuale"
        }
    }

    /// Quante volte all'incirca ricorre in un mese (con intervallo 1).
    var monthlyFactor: Double {
        switch self {
        case .day: 30.4375
        case .week: 4.348
        case .month: 1
        case .year: 1.0 / 12.0
        }
    }
}

// MARK: - Modelli SwiftData
// Tutte le proprietà hanno un valore di default e le relazioni sono opzionali:
// così il database è già compatibile con una futura sincronizzazione iCloud (CloudKit).

@Model
final class Account {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "creditcard.fill"
    var colorHex: String = "#0A84FF"
    var initialBalanceCents: Int = 0
    var isDefault: Bool = false
    var isArchived: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \Movement.account)
    var entries: [Movement]? = []

    @Relationship(deleteRule: .nullify, inverse: \Movement.toAccount)
    var incomingEntries: [Movement]? = []

    @Relationship(deleteRule: .cascade, inverse: \Recurring.account)
    var recurrings: [Recurring]? = []

    @Relationship(deleteRule: .nullify, inverse: \Recurring.toAccount)
    var incomingRecurrings: [Recurring]? = []

    @Relationship(deleteRule: .nullify, inverse: \QuickExpense.account)
    var quickExpenses: [QuickExpense]? = []

    init(name: String, icon: String = "creditcard.fill", colorHex: String = "#0A84FF",
         initialBalanceCents: Int = 0, isDefault: Bool = false, sortOrder: Int = 0) {
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.initialBalanceCents = initialBalanceCents
        self.isDefault = isDefault
        self.sortOrder = sortOrder
    }
}

@Model
final class Category {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "tag.fill"
    var colorHex: String = "#8E8E93"
    var kindRaw: String = "expense"
    var sortOrder: Int = 0
    var isArchived: Bool = false

    @Relationship(deleteRule: .nullify, inverse: \Movement.category)
    var entries: [Movement]? = []

    @Relationship(deleteRule: .nullify, inverse: \Recurring.category)
    var recurrings: [Recurring]? = []

    @Relationship(deleteRule: .nullify, inverse: \QuickExpense.category)
    var quickExpenses: [QuickExpense]? = []

    @Relationship(deleteRule: .cascade, inverse: \Budget.category)
    var budgets: [Budget]? = []

    init(name: String, icon: String, colorHex: String, kind: CategoryKind, sortOrder: Int = 0) {
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.kindRaw = kind.rawValue
        self.sortOrder = sortOrder
    }

    var kind: CategoryKind {
        get { CategoryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }
}

@Model
final class Tag {
    var id: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \Movement.tags)
    var entries: [Movement]? = []

    @Relationship(deleteRule: .nullify, inverse: \Recurring.tags)
    var recurrings: [Recurring]? = []

    @Relationship(deleteRule: .nullify, inverse: \QuickExpense.tags)
    var quickExpenses: [QuickExpense]? = []

    init(name: String) {
        self.name = name
    }
}

/// Un movimento: spesa, entrata o trasferimento. L'importo è sempre positivo, in centesimi.
@Model
final class Movement {
    var id: UUID = UUID()
    var kindRaw: String = "expense"
    var amountCents: Int = 0
    var date: Date = Date()
    var note: String = ""
    var createdAt: Date = Date()

    var account: Account?
    var toAccount: Account?
    var category: Category?
    var tags: [Tag]? = []
    var recurring: Recurring?

    init(kind: EntryKind, amountCents: Int, date: Date = Date(), note: String = "") {
        self.kindRaw = kind.rawValue
        self.amountCents = amountCents
        self.date = date
        self.note = note
    }

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }
}

/// Pagamento o entrata ricorrente (anche abbonamenti).
@Model
final class Recurring {
    var id: UUID = UUID()
    var name: String = ""
    var kindRaw: String = "expense"
    var amountCents: Int = 0
    var note: String = ""
    var frequencyRaw: String = "month"
    var interval: Int = 1
    /// Data della scadenza con indice 0.
    var startDate: Date = Date()
    var endDate: Date? = nil
    /// 0 = nessun limite.
    var maxOccurrences: Int = 0
    /// Scadenze registrate o saltate in totale.
    var recordedCount: Int = 0
    /// Indice della prossima scadenza rispetto a startDate.
    var nextIndex: Int = 0
    var autoRecord: Bool = true
    var isSubscription: Bool = false
    var isActive: Bool = true
    var createdAt: Date = Date()

    var account: Account?
    var toAccount: Account?
    var category: Category?
    var tags: [Tag]? = []

    @Relationship(deleteRule: .nullify, inverse: \Movement.recurring)
    var entries: [Movement]? = []

    init(name: String) {
        self.name = name
    }

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    var frequency: Frequency {
        get { Frequency(rawValue: frequencyRaw) ?? .month }
        set { frequencyRaw = newValue.rawValue }
    }
}

/// Spesa abituale: un pulsante in Home che registra un movimento con un tocco.
@Model
final class QuickExpense {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "bolt.fill"
    var kindRaw: String = "expense"
    var amountCents: Int = 0
    var isFixedAmount: Bool = true
    var sortOrder: Int = 0
    var createdAt: Date = Date()

    /// nil = usa il conto predefinito.
    var account: Account?
    var category: Category?
    var tags: [Tag]? = []

    init(name: String) {
        self.name = name
    }

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }
}

/// Budget mensile per una categoria di spesa.
@Model
final class Budget {
    var id: UUID = UUID()
    var limitCents: Int = 0
    var createdAt: Date = Date()
    var category: Category?

    init(limitCents: Int) {
        self.limitCents = limitCents
    }
}
