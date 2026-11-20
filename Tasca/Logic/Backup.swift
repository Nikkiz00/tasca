import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Documento generico usato per esportare backup JSON e CSV.
struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Formato del backup

struct BackupFile: Codable {
    var version: Int
    var exportedAt: Date
    var currency: String
    var monthStartDay: Int
    var accounts: [AccountDTO]
    var categories: [CategoryDTO]
    var tags: [TagDTO]
    var entries: [EntryDTO]
    var recurrings: [RecurringDTO]
    var quickExpenses: [QuickDTO]
    var budgets: [BudgetDTO]
}

struct AccountDTO: Codable {
    var id: UUID
    var name: String
    var icon: String
    var colorHex: String
    var initialBalanceCents: Int
    var isDefault: Bool
    var isArchived: Bool
    var sortOrder: Int
    var createdAt: Date
}

struct CategoryDTO: Codable {
    var id: UUID
    var name: String
    var icon: String
    var colorHex: String
    var kind: String
    var sortOrder: Int
    var isArchived: Bool
}

struct TagDTO: Codable {
    var id: UUID
    var name: String
    var createdAt: Date
}

struct EntryDTO: Codable {
    var id: UUID
    var kind: String
    var amountCents: Int
    var date: Date
    var note: String
    var createdAt: Date
    var accountID: UUID?
    var toAccountID: UUID?
    var categoryID: UUID?
    var tagIDs: [UUID]
    var recurringID: UUID?
}

struct RecurringDTO: Codable {
    var id: UUID
    var name: String
    var kind: String
    var amountCents: Int
    var note: String
    var frequency: String
    var interval: Int
    var startDate: Date
    var endDate: Date?
    var maxOccurrences: Int
    var recordedCount: Int
    var nextIndex: Int
    var autoRecord: Bool
    var isSubscription: Bool
    var isActive: Bool
    var createdAt: Date
    var accountID: UUID?
    var toAccountID: UUID?
    var categoryID: UUID?
    var tagIDs: [UUID]
}

struct QuickDTO: Codable {
    var id: UUID
    var name: String
    var icon: String
    var kind: String
    var amountCents: Int
    var isFixedAmount: Bool
    var sortOrder: Int
    var accountID: UUID?
    var categoryID: UUID?
    var tagIDs: [UUID]
}

struct BudgetDTO: Codable {
    var id: UUID
    var limitCents: Int
    var categoryID: UUID?
}

// MARK: - Esportazione e importazione

@MainActor
enum BackupService {
    private static func fetch<T: PersistentModel>(_ type: T.Type, _ context: ModelContext) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    static func makeBackup(context: ModelContext) throws -> Data {
        let file = BackupFile(
            version: 1,
            exportedAt: Date(),
            currency: Money.currencyCode,
            monthStartDay: Periods.startDay,
            accounts: fetch(Account.self, context).map {
                AccountDTO(id: $0.id, name: $0.name, icon: $0.icon, colorHex: $0.colorHex,
                           initialBalanceCents: $0.initialBalanceCents, isDefault: $0.isDefault,
                           isArchived: $0.isArchived, sortOrder: $0.sortOrder, createdAt: $0.createdAt)
            },
            categories: fetch(Category.self, context).map {
                CategoryDTO(id: $0.id, name: $0.name, icon: $0.icon, colorHex: $0.colorHex,
                            kind: $0.kindRaw, sortOrder: $0.sortOrder, isArchived: $0.isArchived)
            },
            tags: fetch(Tag.self, context).map {
                TagDTO(id: $0.id, name: $0.name, createdAt: $0.createdAt)
            },
            entries: fetch(Movement.self, context).map {
                EntryDTO(id: $0.id, kind: $0.kindRaw, amountCents: $0.amountCents, date: $0.date,
                         note: $0.note, createdAt: $0.createdAt, accountID: $0.account?.id,
                         toAccountID: $0.toAccount?.id, categoryID: $0.category?.id,
                         tagIDs: ($0.tags ?? []).map(\.id), recurringID: $0.recurring?.id)
            },
            recurrings: fetch(Recurring.self, context).map {
                RecurringDTO(id: $0.id, name: $0.name, kind: $0.kindRaw, amountCents: $0.amountCents,
                             note: $0.note, frequency: $0.frequencyRaw, interval: $0.interval,
                             startDate: $0.startDate, endDate: $0.endDate, maxOccurrences: $0.maxOccurrences,
                             recordedCount: $0.recordedCount, nextIndex: $0.nextIndex,
                             autoRecord: $0.autoRecord, isSubscription: $0.isSubscription,
                             isActive: $0.isActive, createdAt: $0.createdAt, accountID: $0.account?.id,
                             toAccountID: $0.toAccount?.id, categoryID: $0.category?.id,
                             tagIDs: ($0.tags ?? []).map(\.id))
            },
            quickExpenses: fetch(QuickExpense.self, context).map {
                QuickDTO(id: $0.id, name: $0.name, icon: $0.icon, kind: $0.kindRaw,
                         amountCents: $0.amountCents, isFixedAmount: $0.isFixedAmount,
                         sortOrder: $0.sortOrder, accountID: $0.account?.id,
                         categoryID: $0.category?.id, tagIDs: ($0.tags ?? []).map(\.id))
            },
            budgets: fetch(Budget.self, context).map {
                BudgetDTO(id: $0.id, limitCents: $0.limitCents, categoryID: $0.category?.id)
            }
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(file)
    }

    /// Sostituisce tutti i dati con quelli del backup.
    static func restore(_ data: Data, context: ModelContext) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(BackupFile.self, from: data)

        fetch(Movement.self, context).forEach { context.delete($0) }
        fetch(Recurring.self, context).forEach { context.delete($0) }
        fetch(QuickExpense.self, context).forEach { context.delete($0) }
        fetch(Budget.self, context).forEach { context.delete($0) }
        fetch(Tag.self, context).forEach { context.delete($0) }
        fetch(Category.self, context).forEach { context.delete($0) }
        fetch(Account.self, context).forEach { context.delete($0) }
        try context.save()

        var accounts: [UUID: Account] = [:]
        for dto in file.accounts {
            let a = Account(name: dto.name, icon: dto.icon, colorHex: dto.colorHex,
                            initialBalanceCents: dto.initialBalanceCents, isDefault: dto.isDefault,
                            sortOrder: dto.sortOrder)
            a.id = dto.id
            a.isArchived = dto.isArchived
            a.createdAt = dto.createdAt
            context.insert(a)
            accounts[dto.id] = a
        }

        var categories: [UUID: Category] = [:]
        for dto in file.categories {
            let c = Category(name: dto.name, icon: dto.icon, colorHex: dto.colorHex,
                             kind: CategoryKind(rawValue: dto.kind) ?? .expense, sortOrder: dto.sortOrder)
            c.id = dto.id
            c.isArchived = dto.isArchived
            context.insert(c)
            categories[dto.id] = c
        }

        var tags: [UUID: Tag] = [:]
        for dto in file.tags {
            let t = Tag(name: dto.name)
            t.id = dto.id
            t.createdAt = dto.createdAt
            context.insert(t)
            tags[dto.id] = t
        }

        func lookupTags(_ ids: [UUID]) -> [Tag] { ids.compactMap { tags[$0] } }
        func lookupAccount(_ id: UUID?) -> Account? { id.flatMap { accounts[$0] } }
        func lookupCategory(_ id: UUID?) -> Category? { id.flatMap { categories[$0] } }

        var recurrings: [UUID: Recurring] = [:]
        for dto in file.recurrings {
            let r = Recurring(name: dto.name)
            r.id = dto.id
            r.kindRaw = dto.kind
            r.amountCents = dto.amountCents
            r.note = dto.note
            r.frequencyRaw = dto.frequency
            r.interval = dto.interval
            r.startDate = dto.startDate
            r.endDate = dto.endDate
            r.maxOccurrences = dto.maxOccurrences
            r.recordedCount = dto.recordedCount
            r.nextIndex = dto.nextIndex
            r.autoRecord = dto.autoRecord
            r.isSubscription = dto.isSubscription
            r.isActive = dto.isActive
            r.createdAt = dto.createdAt
            context.insert(r)
            r.account = lookupAccount(dto.accountID)
            r.toAccount = lookupAccount(dto.toAccountID)
            r.category = lookupCategory(dto.categoryID)
            r.tags = lookupTags(dto.tagIDs)
            recurrings[dto.id] = r
        }

        for dto in file.entries {
            let e = Movement(kind: EntryKind(rawValue: dto.kind) ?? .expense, amountCents: dto.amountCents,
                          date: dto.date, note: dto.note)
            e.id = dto.id
            e.createdAt = dto.createdAt
            context.insert(e)
            e.account = lookupAccount(dto.accountID)
            e.toAccount = lookupAccount(dto.toAccountID)
            e.category = lookupCategory(dto.categoryID)
            e.tags = lookupTags(dto.tagIDs)
            e.recurring = dto.recurringID.flatMap { recurrings[$0] }
        }

        for dto in file.quickExpenses {
            let q = QuickExpense(name: dto.name)
            q.id = dto.id
            q.icon = dto.icon
            q.kindRaw = dto.kind
            q.amountCents = dto.amountCents
            q.isFixedAmount = dto.isFixedAmount
            q.sortOrder = dto.sortOrder
            context.insert(q)
            q.account = lookupAccount(dto.accountID)
            q.category = lookupCategory(dto.categoryID)
            q.tags = lookupTags(dto.tagIDs)
        }

        for dto in file.budgets {
            let b = Budget(limitCents: dto.limitCents)
            b.id = dto.id
            context.insert(b)
            b.category = lookupCategory(dto.categoryID)
        }

        UserDefaults.standard.set(file.currency, forKey: SettingsKeys.currency)
        UserDefaults.standard.set(file.monthStartDay, forKey: SettingsKeys.monthStartDay)
        try context.save()
    }

    /// Esporta i movimenti in CSV (separatore ";" per Excel in italiano).
    static func makeCSV(context: ModelContext) -> Data {
        func esc(_ s: String) -> String {
            let needsQuotes = s.contains(";") || s.contains("\"") || s.contains("\n")
            let escaped = s.replacingOccurrences(of: "\"", with: "\"\"")
            return needsQuotes ? "\"\(escaped)\"" : escaped
        }
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "it_IT")
        dateFormatter.dateFormat = "dd/MM/yyyy HH:mm"

        var lines = ["Data;Tipo;Importo;Conto;Conto destinazione;Categoria;Etichette;Nota"]
        let entries = (try? context.fetch(FetchDescriptor<Movement>(sortBy: [SortDescriptor(\.date)]))) ?? []
        for e in entries {
            let signed = e.kind == .income ? e.amountCents : -e.amountCents
            let amount = String(format: "%.2f", Double(signed) / 100).replacingOccurrences(of: ".", with: ",")
            let fields = [
                dateFormatter.string(from: e.date),
                e.kind.title,
                amount,
                e.account?.name ?? "",
                e.toAccount?.name ?? "",
                e.category?.name ?? "",
                (e.tags ?? []).map { "#\($0.name)" }.joined(separator: " "),
                e.note,
            ]
            lines.append(fields.map(esc).joined(separator: ";"))
        }
        // BOM UTF-8 così Excel legge correttamente gli accenti.
        return Data("\u{FEFF}".utf8) + Data(lines.joined(separator: "\n").utf8)
    }
}
