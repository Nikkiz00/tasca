import SwiftUI
import SwiftData

struct RecurringListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Recurring.name) private var recurrings: [Recurring]
    @State private var editing: Recurring?
    @State private var creating = false

    private var active: [Recurring] {
        recurrings
            .filter { $0.nextDate != nil }
            .sorted { ($0.nextDate ?? .distantFuture) < ($1.nextDate ?? .distantFuture) }
    }
    private var inactive: [Recurring] { recurrings.filter { $0.nextDate == nil } }

    var body: some View {
        List {
            if !active.isEmpty {
                Section("Attive") {
                    ForEach(active) { r in
                        Button { editing = r } label: { RecurringRow(recurring: r) }
                            .buttonStyle(.plain)
                    }
                }
            }
            if !inactive.isEmpty {
                Section("In pausa o concluse") {
                    ForEach(inactive) { r in
                        Button { editing = r } label: { RecurringRow(recurring: r) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .overlay {
            if recurrings.isEmpty {
                ContentUnavailableView("Nessuna ricorrenza", systemImage: "arrow.triangle.2.circlepath",
                                       description: Text("Aggiungi affitto, stipendio, bollette o abbonamenti: Tasca li registrerà alla scadenza."))
            }
        }
        .navigationTitle("Ricorrenti")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing) { r in RecurringEditorView(recurring: r) }
        .sheet(isPresented: $creating) { RecurringEditorView(recurring: nil) }
    }
}

struct SubscriptionsView: View {
    @Query(sort: \Recurring.name) private var recurrings: [Recurring]
    @State private var editing: Recurring?
    @State private var creating = false

    private var subscriptions: [Recurring] {
        recurrings
            .filter { $0.isSubscription }
            .sorted { ($0.nextDate ?? .distantFuture) < ($1.nextDate ?? .distantFuture) }
    }

    private var activeSubs: [Recurring] { subscriptions.filter { $0.nextDate != nil && $0.kind == .expense } }
    private var monthly: Double { activeSubs.reduce(0) { $0 + $1.monthlyCents } }

    var body: some View {
        List {
            Section {
                HStack(spacing: 0) {
                    total("Al mese", Int(monthly.rounded()))
                    Divider().frame(height: 40)
                    total("All'anno", Int((monthly * 12).rounded()))
                }
                .padding(.vertical, 6)
            } footer: {
                Text("\(activeSubs.count) abbonament\(activeSubs.count == 1 ? "o" : "i") attiv\(activeSubs.count == 1 ? "o" : "i"). Gli importi annuali e settimanali sono convertiti in media mensile.")
            }

            Section("Prossimi addebiti") {
                ForEach(subscriptions) { r in
                    Button { editing = r } label: { RecurringRow(recurring: r) }
                        .buttonStyle(.plain)
                }
            }
        }
        .overlay {
            if subscriptions.isEmpty {
                ContentUnavailableView("Nessun abbonamento", systemImage: "repeat.circle",
                                       description: Text("Aggiungi Netflix, Spotify, palestra… per vedere quanto spendi ogni mese."))
            }
        }
        .navigationTitle("Abbonamenti")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing) { r in RecurringEditorView(recurring: r) }
        .sheet(isPresented: $creating) { RecurringEditorView(recurring: nil, presetSubscription: true) }
    }

    private func total(_ title: String, _ cents: Int) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Color.secondary)
            Text(Money.format(cents))
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }
}

struct RecurringRow: View {
    let recurring: Recurring

    private var detail: String {
        var parts = [recurring.frequencyDescription]
        if let next = recurring.nextDate {
            parts.append("prossimo: \(Formatters.relativeDay(next).lowercased())")
        } else {
            parts.append(recurring.isActive ? "conclusa" : "in pausa")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: recurring.iconName, color: recurring.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(recurring.name).lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(Money.format(recurring.amountCents))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(recurring.kind == .income ? Color.green : Color.primary)
                Text(recurring.autoRecord ? "Auto" : "Da confermare")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .foregroundStyle(recurring.autoRecord ? Color.secondary : Color.orange)
                    .background((recurring.autoRecord ? Color.secondary : Color.orange).opacity(0.12), in: Capsule())
            }
        }
        .contentShape(Rectangle())
        .opacity(recurring.nextDate == nil ? 0.55 : 1)
    }
}

enum RecurringEndMode: String, CaseIterable, Identifiable {
    case never, date, count
    var id: String { rawValue }
    var title: String {
        switch self {
        case .never: "Mai"
        case .date: "In una data"
        case .count: "Dopo N volte"
        }
    }
}

struct RecurringEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    let recurring: Recurring?
    var presetSubscription = false

    @State private var name = ""
    @State private var kind: EntryKind = .expense
    @State private var amountText = ""
    @State private var category: Category?
    @State private var account: Account?
    @State private var toAccount: Account?
    @State private var tags: [Tag] = []
    @State private var frequency: Frequency = .month
    @State private var interval = 1
    @State private var nextDate = Calendar.current.startOfDay(for: Date())
    @State private var endMode: RecurringEndMode = .never
    @State private var endDate = Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date()
    @State private var count = 12
    @State private var autoRecord = true
    @State private var isSubscription = false
    @State private var isActive = true
    @State private var loaded = false
    @State private var confirmDelete = false
    @FocusState private var amountFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var amountCents: Int { Money.parse(amountText) ?? 0 }

    private var selectableAccounts: [Account] {
        accounts.filter { !$0.isArchived || $0.id == account?.id || $0.id == toAccount?.id }
    }

    private var visibleCategories: [Category] {
        let wanted: CategoryKind = kind == .income ? .income : .expense
        return categories.filter { $0.kind == wanted && (!$0.isArchived || $0.id == category?.id) }
    }

    private var canSave: Bool {
        guard !trimmedName.isEmpty, amountCents > 0, account != nil else { return false }
        if kind == .transfer { return toAccount != nil && toAccount?.id != account?.id }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (es. Netflix, Affitto, Stipendio)", text: $name)
                        .font(.title3.weight(.medium))
                    Picker("Tipo", selection: $kind) {
                        ForEach(EntryKind.allCases) { k in
                            Text(k.title).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    AmountField(text: $amountText, color: kind == .income ? .green : .primary, focus: $amountFocused)
                }

                Section("Ripetizione") {
                    Picker("Frequenza", selection: $frequency) {
                        ForEach(Frequency.allCases) { f in
                            Text(f.title).tag(f)
                        }
                    }
                    Stepper(value: $interval, in: 1...99) {
                        Text(interval == 1 ? "Ogni \(frequency.label(1))" : "Ogni \(interval) \(frequency.label(interval))")
                    }
                    DatePicker(recurring == nil ? "Prima scadenza" : "Prossima scadenza",
                               selection: $nextDate, displayedComponents: .date)
                    Picker("Termina", selection: $endMode) {
                        ForEach(RecurringEndMode.allCases) { m in
                            Text(m.title).tag(m)
                        }
                    }
                    if endMode == .date {
                        DatePicker("Ultima data", selection: $endDate, displayedComponents: .date)
                    }
                    if endMode == .count {
                        Stepper("Totale: \(count) volte", value: $count, in: 1...999)
                    }
                }

                Section {
                    Toggle("Registra automaticamente", isOn: $autoRecord)
                    Toggle("È un abbonamento", isOn: $isSubscription)
                    if recurring != nil {
                        Toggle("Attiva", isOn: $isActive)
                    }
                } footer: {
                    Text(autoRecord
                         ? "Alla scadenza il movimento viene registrato e scalato dal conto in automatico."
                         : "Alla scadenza riceverai un promemoria e potrai confermare o correggere l'importo (utile per le bollette).")
                }

                if kind != .transfer {
                    Section("Categoria") {
                        if visibleCategories.isEmpty {
                            Text("Nessuna categoria").foregroundStyle(Color.secondary)
                        } else {
                            CategoryGrid(categories: visibleCategories, selection: $category)
                                .padding(.vertical, 6)
                        }
                    }
                }

                Section(kind == .transfer ? "Conti" : "Conto") {
                    AccountPicker(title: kind == .transfer ? "Da" : "Conto", accounts: selectableAccounts, selection: $account)
                    if kind == .transfer {
                        AccountPicker(title: "A", accounts: selectableAccounts, selection: $toAccount)
                    }
                }

                Section("Etichette") {
                    TagSelector(selection: $tags)
                }

                if let recurring {
                    Section {
                        LabeledContent("Già registrate", value: "\(recurring.recordedCount)")
                        Button("Elimina ricorrenza", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("I movimenti già registrati non verranno eliminati.")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(recurring == nil ? "Nuova ricorrenza" : "Modifica ricorrenza")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .onAppear(perform: load)
            .onChange(of: kind) { _, newKind in
                let wanted: CategoryKind = newKind == .income ? .income : .expense
                if let c = category, c.kind != wanted { category = nil }
            }
            .onChange(of: isSubscription) { _, isSub in
                if isSub && category == nil {
                    category = categories.first { $0.kind == .expense && $0.name == "Abbonamenti" }
                }
            }
            .confirmationDialog("Eliminare la ricorrenza?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) {
                    if let recurring {
                        context.delete(recurring)
                        try? context.save()
                        Notifier.reschedule(context: context)
                    }
                    dismiss()
                }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let r = recurring {
            name = r.name
            kind = r.kind
            amountText = Money.editString(r.amountCents)
            category = r.category
            account = r.account
            toAccount = r.toAccount
            tags = r.tags ?? []
            frequency = r.frequency
            interval = max(r.interval, 1)
            nextDate = r.nextDate ?? r.date(at: r.nextIndex) ?? r.startDate
            if let end = r.endDate {
                endMode = .date
                endDate = end
            } else if r.maxOccurrences > 0 {
                endMode = .count
                count = r.maxOccurrences
            }
            autoRecord = r.autoRecord
            isSubscription = r.isSubscription
            isActive = r.isActive
        } else {
            account = accounts.defaultAccount
            isSubscription = presetSubscription
            if presetSubscription {
                category = categories.first { $0.kind == .expense && $0.name == "Abbonamenti" }
            }
        }
    }

    private func save() {
        let cal = Calendar.current
        let day = cal.startOfDay(for: nextDate)
        let target: Recurring
        if let recurring {
            target = recurring
            let oldNext = recurring.nextDate ?? recurring.date(at: recurring.nextIndex) ?? recurring.startDate
            let scheduleChanged = cal.startOfDay(for: oldNext) != day
                || recurring.frequency != frequency
                || recurring.interval != interval
            if scheduleChanged {
                target.startDate = day
                target.nextIndex = 0
            }
        } else {
            target = Recurring(name: trimmedName)
            context.insert(target)
            target.startDate = day
            target.nextIndex = 0
            target.recordedCount = 0
        }
        target.name = trimmedName
        target.kind = kind
        target.amountCents = amountCents
        target.frequency = frequency
        target.interval = interval
        target.endDate = endMode == .date ? cal.startOfDay(for: endDate) : nil
        target.maxOccurrences = endMode == .count ? count : 0
        target.autoRecord = autoRecord
        target.isSubscription = isSubscription
        target.isActive = isActive
        target.account = account
        target.toAccount = kind == .transfer ? toAccount : nil
        target.category = kind == .transfer ? nil : category
        target.tags = tags
        try? context.save()
        RecurringEngine.process(context: context)
        Notifier.reschedule(context: context)
        dismiss()
    }
}
