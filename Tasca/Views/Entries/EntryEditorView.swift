import SwiftUI
import SwiftData

struct EntryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    var entry: Movement? = nil
    var initialKind: EntryKind = .expense

    @State private var kind: EntryKind = .expense
    @State private var amountText = ""
    @State private var category: Category?
    @State private var account: Account?
    @State private var toAccount: Account?
    @State private var date = Date()
    @State private var note = ""
    @State private var tags: [Tag] = []
    @State private var loaded = false
    @State private var confirmDelete = false
    @FocusState private var amountFocused: Bool

    private var selectableAccounts: [Account] {
        accounts.filter { !$0.isArchived || $0.id == account?.id || $0.id == toAccount?.id }
    }

    private var visibleCategories: [Category] {
        let wanted: CategoryKind = kind == .income ? .income : .expense
        return categories.filter { $0.kind == wanted && (!$0.isArchived || $0.id == category?.id) }
    }

    private var amountCents: Int { Money.parse(amountText) ?? 0 }

    private var canSave: Bool {
        guard amountCents > 0, account != nil else { return false }
        if kind == .transfer {
            return toAccount != nil && toAccount?.id != account?.id
        }
        return true
    }

    private var tint: Color {
        switch kind {
        case .expense: .primary
        case .income: .green
        case .transfer: .blue
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tipo", selection: $kind) {
                        ForEach(EntryKind.allCases) { k in
                            Text(k.title).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    AmountField(text: $amountText, color: tint, focus: $amountFocused)
                }

                if kind != .transfer {
                    Section {
                        if visibleCategories.isEmpty {
                            Text("Nessuna categoria. Puoi crearle da Altro → Categorie.")
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary)
                        } else {
                            CategoryGrid(categories: visibleCategories, selection: $category)
                                .padding(.vertical, 6)
                        }
                    } header: {
                        Text("Categoria")
                    } footer: {
                        Text("Facoltativa: tocca di nuovo per togliere la selezione.")
                    }
                }

                Section(kind == .transfer ? "Conti" : "Conto") {
                    AccountPicker(title: kind == .transfer ? "Da" : "Conto",
                                  accounts: selectableAccounts, selection: $account)
                    if kind == .transfer {
                        AccountPicker(title: "A", accounts: selectableAccounts, selection: $toAccount)
                    }
                }

                Section {
                    DatePicker("Data", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    TextField("Nota (facoltativa)", text: $note, axis: .vertical)
                }

                Section("Etichette") {
                    TagSelector(selection: $tags)
                }

                if entry != nil {
                    Section {
                        Button("Elimina movimento", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(entry == nil ? "Nuovo movimento" : "Modifica movimento")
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
            .confirmationDialog("Eliminare questo movimento?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) {
                    if let entry {
                        context.delete(entry)
                        try? context.save()
                    }
                    dismiss()
                }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let entry {
            kind = entry.kind
            amountText = Money.editString(entry.amountCents)
            category = entry.category
            account = entry.account
            toAccount = entry.toAccount
            date = entry.date
            note = entry.note
            tags = entry.tags ?? []
        } else {
            kind = initialKind
            account = accounts.defaultAccount
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { amountFocused = true }
        }
    }

    private func save() {
        let target: Movement
        if let entry {
            target = entry
        } else {
            target = Movement(kind: kind, amountCents: amountCents, date: date)
            context.insert(target)
        }
        target.kind = kind
        target.amountCents = amountCents
        target.date = date
        target.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        target.account = account
        target.toAccount = kind == .transfer ? toAccount : nil
        target.category = kind == .transfer ? nil : category
        target.tags = tags
        try? context.save()
        if kind == .expense {
            BudgetMonitor.check(category: target.category)
        }
        dismiss()
    }
}
