import SwiftUI
import SwiftData

struct DayGroup: Identifiable {
    let day: Date
    let items: [Movement]
    var id: Date { day }

    var net: Int {
        var total = 0
        for e in items {
            switch e.kind {
            case .income: total += e.amountCents
            case .expense: total -= e.amountCents
            case .transfer: break
            }
        }
        return total
    }
}

struct EntriesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Movement.date, order: .reverse) private var entries: [Movement]
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var search = ""
    @State private var kindFilter: EntryKind?
    @State private var accountFilter: Account?
    @State private var categoryFilter: Category?
    @State private var tagFilter: Tag?
    @State private var editing: Movement?

    private var hasFilters: Bool {
        kindFilter != nil || accountFilter != nil || categoryFilter != nil || tagFilter != nil
    }

    private var filtered: [Movement] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return entries.filter { e in
            if let kindFilter, e.kind != kindFilter { return false }
            if let accountFilter, e.account?.id != accountFilter.id, e.toAccount?.id != accountFilter.id { return false }
            if let categoryFilter, e.category?.id != categoryFilter.id { return false }
            if let tagFilter, !(e.tags ?? []).contains(where: { $0.id == tagFilter.id }) { return false }
            guard !query.isEmpty else { return true }
            let haystack = [
                e.note, e.category?.name ?? "", e.account?.name ?? "", e.toAccount?.name ?? "",
                (e.tags ?? []).map { "#" + $0.name }.joined(separator: " "),
                Money.editString(e.amountCents),
            ].joined(separator: " ").lowercased()
            return haystack.contains(query)
        }
    }

    private var groups: [DayGroup] {
        let cal = Calendar.current
        let dict = Dictionary(grouping: filtered) { cal.startOfDay(for: $0.date) }
        return dict.keys.sorted(by: >).map { DayGroup(day: $0, items: dict[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            List {
                if hasFilters {
                    Section {
                        filterSummary
                    }
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.items) { e in
                            Button { editing = e } label: { EntryRow(entry: e) }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) { delete(e) } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button { duplicate(e) } label: {
                                        Label("Duplica", systemImage: "plus.square.on.square")
                                    }
                                    .tint(.accentColor)
                                }
                        }
                    } header: {
                        HStack {
                            Text(Formatters.dayTitle(group.day))
                            Spacer()
                            if group.net != 0 {
                                Text((group.net > 0 ? "+" : "") + Money.format(group.net))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if filtered.isEmpty {
                    if !search.isEmpty {
                        ContentUnavailableView.search(text: search)
                    } else {
                        ContentUnavailableView("Nessun movimento",
                                               systemImage: "tray",
                                               description: Text(hasFilters ? "Nessun movimento corrisponde ai filtri." : "Tocca + per aggiungere il primo."))
                    }
                }
            }
            .searchable(text: $search, prompt: "Cerca note, categorie, #etichette")
            .navigationTitle("Movimenti")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { filterMenu }
            }
            .sheet(item: $editing) { e in
                EntryEditorView(entry: e)
            }
        }
    }

    private var filterSummary: some View {
        HStack {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .foregroundStyle(Color.accentColor)
            Text(activeFilterText)
                .font(.subheadline)
                .lineLimit(2)
            Spacer()
            Button("Rimuovi") { resetFilters() }
                .font(.subheadline)
        }
    }

    private var activeFilterText: String {
        var parts: [String] = []
        if let kindFilter { parts.append(kindFilter.title) }
        if let accountFilter { parts.append(accountFilter.name) }
        if let categoryFilter { parts.append(categoryFilter.name) }
        if let tagFilter { parts.append("#" + tagFilter.name) }
        return parts.joined(separator: " · ")
    }

    private var filterMenu: some View {
        Menu {
            Picker("Tipo", selection: $kindFilter) {
                Text("Tutti i tipi").tag(EntryKind?.none)
                ForEach(EntryKind.allCases) { k in
                    Text(k.title).tag(EntryKind?.some(k))
                }
            }
            .pickerStyle(.menu)
            Picker("Conto", selection: $accountFilter) {
                Text("Tutti i conti").tag(Account?.none)
                ForEach(accounts) { a in
                    Text(a.name).tag(Account?.some(a))
                }
            }
            .pickerStyle(.menu)
            Picker("Categoria", selection: $categoryFilter) {
                Text("Tutte le categorie").tag(Category?.none)
                ForEach(categories) { c in
                    Text(c.name).tag(Category?.some(c))
                }
            }
            .pickerStyle(.menu)
            if !tags.isEmpty {
                Picker("Etichetta", selection: $tagFilter) {
                    Text("Tutte le etichette").tag(Tag?.none)
                    ForEach(tags) { t in
                        Text("#" + t.name).tag(Tag?.some(t))
                    }
                }
                .pickerStyle(.menu)
            }
            if hasFilters {
                Button("Rimuovi filtri", role: .destructive) { resetFilters() }
            }
        } label: {
            Image(systemName: hasFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }

    private func resetFilters() {
        kindFilter = nil
        accountFilter = nil
        categoryFilter = nil
        tagFilter = nil
    }

    private func delete(_ e: Movement) {
        context.delete(e)
        try? context.save()
    }

    private func duplicate(_ e: Movement) {
        let copy = Movement(kind: e.kind, amountCents: e.amountCents, date: Date(), note: e.note)
        context.insert(copy)
        copy.account = e.account
        copy.toAccount = e.toAccount
        copy.category = e.category
        copy.tags = e.tags ?? []
        try? context.save()
        if copy.kind == .expense { BudgetMonitor.check(category: copy.category) }
    }
}
