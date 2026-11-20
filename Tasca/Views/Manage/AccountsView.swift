import SwiftUI
import SwiftData

struct AccountsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @State private var editing: Account?
    @State private var creating = false

    private var active: [Account] { accounts.filter { !$0.isArchived } }
    private var archived: [Account] { accounts.filter { $0.isArchived } }

    var body: some View {
        List {
            Section {
                ForEach(active) { a in
                    Button { editing = a } label: { AccountRow(account: a) }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading) {
                            if !a.isDefault {
                                Button {
                                    AccountService.makeDefault(a, context: context)
                                    try? context.save()
                                } label: {
                                    Label("Predefinito", systemImage: "star.fill")
                                }
                                .tint(.yellow)
                            }
                        }
                }
                .onMove(perform: move)
            } header: {
                Text("Attivi")
            } footer: {
                Text("Il conto con la ★ è il predefinito: viene proposto per ogni nuovo movimento. Scorri verso destra per cambiarlo.")
            }

            if !archived.isEmpty {
                Section("Archiviati") {
                    ForEach(archived) { a in
                        Button { editing = a } label: { AccountRow(account: a) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .overlay {
            if accounts.isEmpty {
                ContentUnavailableView("Nessun conto", systemImage: "building.columns",
                                       description: Text("Crea un conto per iniziare a registrare i movimenti."))
            }
        }
        .navigationTitle("Conti")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Button { creating = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing) { a in AccountEditorView(account: a) }
        .sheet(isPresented: $creating) { AccountEditorView(account: nil) }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var list = active
        list.move(fromOffsets: source, toOffset: destination)
        for (i, a) in list.enumerated() { a.sortOrder = i }
        try? context.save()
    }
}

struct AccountRow: View {
    let account: Account

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: account.icon, color: account.color)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(account.name)
                    if account.isDefault {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(Color.yellow)
                    }
                }
                Text("\((account.entries ?? []).count) movimenti")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
            Spacer()
            Text(Money.format(account.balanceCents))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(account.balanceCents < 0 ? Color.red : Color.primary)
        }
        .contentShape(Rectangle())
    }
}

struct AccountEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    let account: Account?

    @State private var name = ""
    @State private var icon = "building.columns.fill"
    @State private var colorHex = "#0A84FF"
    @State private var balanceText = ""
    @State private var negative = false
    @State private var isDefault = false
    @State private var isArchived = false
    @State private var loaded = false
    @State private var confirmDelete = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        IconBadge(icon: icon, color: Color(hex: colorHex), size: 52)
                        TextField("Nome del conto", text: $name)
                            .font(.title3.weight(.medium))
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    HStack {
                        Text(Money.symbol).foregroundStyle(Color.secondary)
                        TextField("0,00", text: $balanceText)
                            .keyboardType(.decimalPad)
                    }
                    Toggle("Saldo negativo", isOn: $negative)
                } header: {
                    Text("Saldo iniziale")
                } footer: {
                    Text("Il saldo del conto prima dei movimenti registrati in Tasca. Per una carta di credito usa un saldo negativo.")
                }

                Section("Colore") {
                    ColorSwatchPicker(hex: $colorHex)
                }

                Section("Icona") {
                    IconGridPicker(icon: $icon, symbols: SymbolSet.accounts, color: Color(hex: colorHex))
                }

                Section {
                    Toggle("Conto predefinito", isOn: $isDefault)
                    if account != nil {
                        Toggle("Archiviato", isOn: $isArchived)
                    }
                } footer: {
                    if account != nil {
                        Text("Un conto archiviato non compare più nelle scelte ma conserva i suoi movimenti.")
                    }
                }

                if account != nil {
                    Section {
                        Button("Elimina conto", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Eliminando il conto verranno eliminati anche tutti i suoi movimenti e le sue ricorrenze.")
                    }
                }
            }
            .navigationTitle(account == nil ? "Nuovo conto" : "Modifica conto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .fontWeight(.semibold)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: load)
            .confirmationDialog("Eliminare il conto e tutti i suoi movimenti?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) {
                    if let account {
                        context.delete(account)
                        AccountService.ensureDefault(context: context)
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
        if let account {
            name = account.name
            icon = account.icon
            colorHex = account.colorHex
            balanceText = Money.editString(account.initialBalanceCents)
            negative = account.initialBalanceCents < 0
            isDefault = account.isDefault
            isArchived = account.isArchived
        } else {
            isDefault = accounts.allSatisfy { $0.isArchived }
        }
    }

    private func save() {
        let target: Account
        if let account {
            target = account
        } else {
            target = Account(name: trimmedName)
            target.sortOrder = (accounts.map(\.sortOrder).max() ?? -1) + 1
            context.insert(target)
        }
        target.name = trimmedName
        target.icon = icon
        target.colorHex = colorHex
        let cents = Money.parse(balanceText) ?? 0
        target.initialBalanceCents = negative ? -cents : cents
        target.isArchived = isArchived
        if isDefault && !isArchived {
            AccountService.makeDefault(target, context: context)
        } else {
            target.isDefault = false
        }
        AccountService.ensureDefault(context: context)
        try? context.save()
        dismiss()
    }
}
