import SwiftUI
import SwiftData

// MARK: - Budget

struct BudgetsView: View {
    @Query private var budgets: [Budget]
    @State private var editing: Budget?
    @State private var creating = false

    private var period: DateInterval { Periods.month(containing: Date()) }
    private var sorted: [Budget] {
        budgets.filter { $0.category != nil }.sorted { ($0.category?.name ?? "") < ($1.category?.name ?? "") }
    }

    var body: some View {
        List {
            if !sorted.isEmpty {
                Section {
                    ForEach(sorted) { b in
                        Button { editing = b } label: { BudgetRow(budget: b, period: period) }
                            .buttonStyle(.plain)
                            .padding(.vertical, 4)
                    }
                } header: {
                    Text(Periods.title(period, kind: .month))
                } footer: {
                    Text("Riceverai un avviso quando raggiungi l'80% e il 100% del budget.")
                }
            }
        }
        .overlay {
            if sorted.isEmpty {
                ContentUnavailableView("Nessun budget", systemImage: "chart.bar",
                                       description: Text("Imposta un limite mensile per le categorie in cui vuoi tenere sotto controllo le spese."))
            }
        }
        .navigationTitle("Budget")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing) { b in BudgetEditorView(budget: b) }
        .sheet(isPresented: $creating) { BudgetEditorView(budget: nil) }
    }
}

struct BudgetEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    let budget: Budget?

    @State private var category: Category?
    @State private var amountText = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    private var available: [Category] {
        categories.filter { c in
            c.kind == .expense && !c.isArchived
                && ((c.budgets ?? []).isEmpty || c.id == budget?.category?.id)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Limite mensile") {
                    AmountField(text: $amountText, focus: $focused)
                }
                Section("Categoria") {
                    if available.isEmpty {
                        Text("Tutte le categorie hanno già un budget.").foregroundStyle(Color.secondary)
                    } else {
                        CategoryGrid(categories: available, selection: $category)
                            .padding(.vertical, 6)
                    }
                }
                if let budget {
                    Section {
                        Button("Elimina budget", role: .destructive) {
                            context.delete(budget)
                            try? context.save()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(budget == nil ? "Nuovo budget" : "Modifica budget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .fontWeight(.semibold)
                        .disabled(category == nil || (Money.parse(amountText) ?? 0) <= 0)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let budget {
                    category = budget.category
                    amountText = Money.editString(budget.limitCents)
                }
            }
        }
    }

    private func save() {
        let target: Budget
        if let budget {
            target = budget
        } else {
            target = Budget(limitCents: 0)
            context.insert(target)
        }
        target.limitCents = Money.parse(amountText) ?? 0
        target.category = category
        try? context.save()
        dismiss()
    }
}

// MARK: - Spese abituali

struct QuickExpensesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \QuickExpense.sortOrder) private var items: [QuickExpense]
    @State private var editing: QuickExpense?
    @State private var creating = false

    var body: some View {
        List {
            Section {
                ForEach(items) { q in
                    Button { editing = q } label: {
                        HStack(spacing: 12) {
                            IconBadge(icon: q.icon, color: q.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(q.name)
                                Text([q.category?.name, q.account?.name ?? "Conto predefinito"]
                                        .compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            Text(q.isFixedAmount && q.amountCents > 0 ? Money.format(q.amountCents) : "Libero")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(q.kind == .income ? Color.green : Color.primary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .onMove(perform: move)
                .onDelete(perform: delete)
            } footer: {
                if !items.isEmpty {
                    Text("Compaiono in Home: un tocco registra subito il movimento.")
                }
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("Nessuna spesa abituale", systemImage: "bolt",
                                       description: Text("Crea pulsanti per le spese frequenti (caffè, benzina, pranzo…) e registrale con un tocco dalla Home."))
            }
        }
        .navigationTitle("Spese abituali")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Button { creating = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing) { q in QuickExpenseEditorView(quick: q) }
        .sheet(isPresented: $creating) { QuickExpenseEditorView(quick: nil) }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var list = items
        list.move(fromOffsets: source, toOffset: destination)
        for (i, q) in list.enumerated() { q.sortOrder = i }
        try? context.save()
    }

    private func delete(at offsets: IndexSet) {
        for i in offsets { context.delete(items[i]) }
        try? context.save()
    }
}

struct QuickExpenseEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \QuickExpense.sortOrder) private var items: [QuickExpense]
    let quick: QuickExpense?

    @State private var name = ""
    @State private var icon = "cup.and.saucer.fill"
    @State private var kind: EntryKind = .expense
    @State private var isFixed = true
    @State private var amountText = ""
    @State private var category: Category?
    @State private var account: Account?
    @State private var tags: [Tag] = []
    @State private var loaded = false
    @FocusState private var amountFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var visibleCategories: [Category] {
        let wanted: CategoryKind = kind == .income ? .income : .expense
        return categories.filter { $0.kind == wanted && (!$0.isArchived || $0.id == category?.id) }
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && (!isFixed || (Money.parse(amountText) ?? 0) > 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        IconBadge(icon: icon, color: category?.color ?? Color.accentColor, size: 52)
                        TextField("Nome (es. Caffè)", text: $name)
                            .font(.title3.weight(.medium))
                    }
                    .padding(.vertical, 4)
                    Picker("Tipo", selection: $kind) {
                        Text("Spesa").tag(EntryKind.expense)
                        Text("Entrata").tag(EntryKind.income)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle("Importo fisso", isOn: $isFixed)
                    if isFixed {
                        AmountField(text: $amountText, focus: $amountFocused)
                    }
                } footer: {
                    Text(isFixed
                         ? "Con un importo fisso basta un tocco per registrare."
                         : "Al tocco ti verrà chiesto solo l'importo.")
                }

                Section("Categoria") {
                    if visibleCategories.isEmpty {
                        Text("Nessuna categoria").foregroundStyle(Color.secondary)
                    } else {
                        CategoryGrid(categories: visibleCategories, selection: $category)
                            .padding(.vertical, 6)
                    }
                }

                Section("Conto") {
                    AccountPicker(title: "Conto", accounts: accounts.filter { !$0.isArchived || $0.id == account?.id },
                                  selection: $account, noneLabel: "Predefinito")
                }

                Section("Etichette") {
                    TagSelector(selection: $tags)
                }

                Section("Icona") {
                    IconGridPicker(icon: $icon, symbols: SymbolSet.categories, color: category?.color ?? Color.accentColor)
                }

                if let quick {
                    Section {
                        Button("Elimina spesa abituale", role: .destructive) {
                            context.delete(quick)
                            try? context.save()
                            dismiss()
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(quick == nil ? "Nuova spesa abituale" : "Modifica")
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
            .onChange(of: category?.id) { _, _ in
                if let c = category, quick == nil, icon == "cup.and.saucer.fill" {
                    icon = c.icon
                }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let q = quick else { return }
        name = q.name
        icon = q.icon
        kind = q.kind
        isFixed = q.isFixedAmount
        amountText = Money.editString(q.amountCents)
        category = q.category
        account = q.account
        tags = q.tags ?? []
    }

    private func save() {
        let target: QuickExpense
        if let quick {
            target = quick
        } else {
            target = QuickExpense(name: trimmedName)
            target.sortOrder = (items.map(\.sortOrder).max() ?? -1) + 1
            context.insert(target)
        }
        target.name = trimmedName
        target.icon = icon
        target.kind = kind
        target.isFixedAmount = isFixed
        target.amountCents = isFixed ? (Money.parse(amountText) ?? 0) : 0
        target.category = category
        target.account = account
        target.tags = tags
        try? context.save()
        dismiss()
    }
}

// MARK: - Altro

struct MoreView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Conti", "building.columns.fill", .blue) { AccountsView() }
                    row("Categorie", "square.grid.2x2.fill", .orange) { CategoriesView() }
                    row("Etichette", "number", .purple) { TagsView() }
                }
                Section {
                    row("Spese abituali", "bolt.fill", .yellow) { QuickExpensesView() }
                    row("Ricorrenti", "arrow.triangle.2.circlepath", .green) { RecurringListView() }
                    row("Abbonamenti", "repeat", .indigo) { SubscriptionsView() }
                    row("Budget", "chart.bar.fill", .red) { BudgetsView() }
                }
                Section {
                    row("Impostazioni", "gearshape.fill", .gray) { SettingsView() }
                }
            }
            .navigationTitle("Altro")
        }
    }

    private func row<Destination: View>(_ title: String, _ icon: String, _ color: Color,
                                        @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                IconBadge(icon: icon, color: color, size: 30)
                Text(title)
            }
        }
    }
}
