import SwiftUI
import SwiftData

struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var kind: CategoryKind = .expense
    @State private var editing: Category?
    @State private var creating = false

    private var filtered: [Category] { categories.filter { $0.kind == kind } }

    var body: some View {
        List {
            Section {
                Picker("Tipo", selection: $kind) {
                    ForEach(CategoryKind.allCases) { k in
                        Text(k.title).tag(k)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                ForEach(filtered) { c in
                    Button { editing = c } label: {
                        HStack(spacing: 12) {
                            IconBadge(icon: c.icon, color: c.color)
                            Text(c.name)
                                .foregroundStyle(c.isArchived ? Color.secondary : Color.primary)
                            Spacer()
                            if c.isArchived {
                                Text("Archiviata").font(.caption).foregroundStyle(Color.secondary)
                            } else {
                                Text("\((c.entries ?? []).count)")
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .onMove(perform: move)
            } footer: {
                Text("Il numero indica quanti movimenti usano la categoria.")
            }
        }
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView("Nessuna categoria", systemImage: "square.grid.2x2",
                                       description: Text("Tocca + per crearne una."))
            }
        }
        .navigationTitle("Categorie")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Button { creating = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing) { c in CategoryEditorView(category: c, defaultKind: c.kind) }
        .sheet(isPresented: $creating) { CategoryEditorView(category: nil, defaultKind: kind) }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var list = filtered
        list.move(fromOffsets: source, toOffset: destination)
        for (i, c) in list.enumerated() { c.sortOrder = i }
        try? context.save()
    }
}

struct CategoryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    let category: Category?
    let defaultKind: CategoryKind

    @State private var name = ""
    @State private var icon = "tag.fill"
    @State private var colorHex = "#0A84FF"
    @State private var kind: CategoryKind = .expense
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
                        TextField("Nome della categoria", text: $name)
                            .font(.title3.weight(.medium))
                    }
                    .padding(.vertical, 4)
                    if category == nil {
                        Picker("Tipo", selection: $kind) {
                            ForEach(CategoryKind.allCases) { k in
                                Text(k == .expense ? "Spesa" : "Entrata").tag(k)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section("Colore") {
                    ColorSwatchPicker(hex: $colorHex)
                }
                Section("Icona") {
                    IconGridPicker(icon: $icon, symbols: SymbolSet.categories, color: Color(hex: colorHex))
                }
                if category != nil {
                    Section {
                        Toggle("Archiviata", isOn: $isArchived)
                    } footer: {
                        Text("Una categoria archiviata non viene più proposta ma resta sui movimenti già registrati.")
                    }
                    Section {
                        Button("Elimina categoria", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("I movimenti con questa categoria resteranno senza categoria. Il budget collegato verrà eliminato.")
                    }
                }
            }
            .navigationTitle(category == nil ? "Nuova categoria" : "Modifica categoria")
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
            .confirmationDialog("Eliminare la categoria?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) {
                    if let category {
                        context.delete(category)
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
        if let category {
            name = category.name
            icon = category.icon
            colorHex = category.colorHex
            kind = category.kind
            isArchived = category.isArchived
        } else {
            kind = defaultKind
            colorHex = Palette.all.randomElement() ?? "#0A84FF"
        }
    }

    private func save() {
        let target: Category
        if let category {
            target = category
        } else {
            let order = (categories.filter { $0.kind == kind }.map(\.sortOrder).max() ?? -1) + 1
            target = Category(name: trimmedName, icon: icon, colorHex: colorHex, kind: kind, sortOrder: order)
            context.insert(target)
        }
        target.name = trimmedName
        target.icon = icon
        target.colorHex = colorHex
        target.isArchived = isArchived
        try? context.save()
        dismiss()
    }
}

struct TagsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Tag.name) private var tags: [Tag]
    @State private var showAdd = false
    @State private var newName = ""
    @State private var renaming: Tag?
    @State private var renameText = ""

    var body: some View {
        List {
            Section {
                ForEach(tags) { t in
                    HStack {
                        Text("#\(t.name)")
                        Spacer()
                        Text("\((t.entries ?? []).count) movimenti")
                            .font(.caption)
                            .foregroundStyle(Color.secondary)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            context.delete(t)
                            try? context.save()
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                        Button {
                            renameText = t.name
                            renaming = t
                        } label: {
                            Label("Rinomina", systemImage: "pencil")
                        }
                        .tint(.orange)
                    }
                }
            } footer: {
                if !tags.isEmpty {
                    Text("Scorri a sinistra per rinominare o eliminare. Eliminare un'etichetta non elimina i movimenti.")
                }
            }
        }
        .overlay {
            if tags.isEmpty {
                ContentUnavailableView("Nessuna etichetta", systemImage: "number",
                                       description: Text("Le etichette (es. #vacanza, #lavoro) ti aiutano a raggruppare movimenti di categorie diverse."))
            }
        }
        .navigationTitle("Etichette")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newName = ""
                    showAdd = true
                } label: { Image(systemName: "plus") }
            }
        }
        .alert("Nuova etichetta", isPresented: $showAdd) {
            TextField("Nome", text: $newName)
                .textInputAutocapitalization(.never)
            Button("Annulla", role: .cancel) {}
            Button("Aggiungi") {
                let name = clean(newName)
                guard !name.isEmpty, !tags.contains(where: { $0.name.lowercased() == name.lowercased() }) else { return }
                context.insert(Tag(name: name))
                try? context.save()
            }
        }
        .alert("Rinomina etichetta", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Nome", text: $renameText)
                .textInputAutocapitalization(.never)
            Button("Annulla", role: .cancel) { renaming = nil }
            Button("Salva") {
                let name = clean(renameText)
                if let renaming, !name.isEmpty {
                    renaming.name = name
                    try? context.save()
                }
                renaming = nil
            }
        }
    }

    private func clean(_ s: String) -> String {
        var name = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix("#") { name.removeFirst() }
        return name
    }
}
