import SwiftUI
import SwiftData

struct ColorSwatchPicker: View {
    @Binding var hex: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 12) {
            ForEach(Palette.all, id: \.self) { c in
                Circle()
                    .fill(Color(hex: c).gradient)
                    .frame(width: 30, height: 30)
                    .overlay {
                        if c.uppercased() == hex.uppercased() {
                            Image(systemName: "checkmark")
                                .font(.caption.bold())
                                .foregroundStyle(Color.white)
                        }
                    }
                    .onTapGesture { hex = c }
            }
        }
        .padding(.vertical, 6)
    }
}

struct IconGridPicker: View {
    @Binding var icon: String
    let symbols: [String]
    let color: Color

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
            ForEach(symbols, id: \.self) { s in
                let selected = s == icon
                Image(systemName: s)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .background(selected ? color : Color(.tertiarySystemFill),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onTapGesture { icon = s }
            }
        }
        .padding(.vertical, 6)
    }
}

/// Griglia di categorie colorate. Toccando quella selezionata la si deseleziona (categoria facoltativa).
struct CategoryGrid: View {
    let categories: [Category]
    @Binding var selection: Category?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 6)], spacing: 14) {
            ForEach(categories) { cat in
                let selected = selection?.id == cat.id
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        selection = selected ? nil : cat
                    }
                } label: {
                    VStack(spacing: 6) {
                        IconBadge(icon: cat.icon, color: cat.color, size: 44)
                            .overlay(
                                RoundedRectangle(cornerRadius: 17, style: .continuous)
                                    .stroke(selected ? cat.color : Color.clear, lineWidth: 2.5)
                                    .padding(-4)
                            )
                            .scaleEffect(selected ? 1.05 : 1)
                        Text(cat.name)
                            .font(.caption2.weight(selected ? .semibold : .regular))
                            .lineLimit(1)
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct AccountPicker: View {
    let title: String
    let accounts: [Account]
    @Binding var selection: Account?
    var noneLabel: String? = nil

    var body: some View {
        Picker(title, selection: $selection) {
            if let noneLabel {
                Text(noneLabel).tag(Account?.none)
            } else if selection == nil {
                Text("Scegli…").tag(Account?.none)
            }
            ForEach(accounts) { a in
                Label(a.name, systemImage: a.icon).tag(Account?.some(a))
            }
        }
    }
}

struct TagSelector: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Tag.name) private var allTags: [Tag]
    @Binding var selection: [Tag]
    @State private var showNew = false
    @State private var newName = ""

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(allTags) { tag in
                let on = selection.contains { $0.id == tag.id }
                Button {
                    toggle(tag)
                } label: {
                    Text("#\(tag.name)")
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(on ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Button {
                newName = ""
                showNew = true
            } label: {
                Label("Nuova", systemImage: "plus")
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .foregroundStyle(Color.accentColor)
                    .overlay(Capsule().strokeBorder(Color.accentColor, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .alert("Nuova etichetta", isPresented: $showNew) {
            TextField("Nome", text: $newName)
                .textInputAutocapitalization(.never)
            Button("Annulla", role: .cancel) {}
            Button("Aggiungi") { addTag() }
        }
    }

    private func toggle(_ tag: Tag) {
        if let i = selection.firstIndex(where: { $0.id == tag.id }) {
            selection.remove(at: i)
        } else {
            selection.append(tag)
        }
    }

    private func addTag() {
        var name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix("#") { name.removeFirst() }
        guard !name.isEmpty else { return }
        if let existing = allTags.first(where: { $0.name.lowercased() == name.lowercased() }) {
            if !selection.contains(where: { $0.id == existing.id }) { selection.append(existing) }
            return
        }
        let tag = Tag(name: name)
        context.insert(tag)
        try? context.save()
        selection.append(tag)
    }
}

/// Campo importo grande con simbolo valuta.
struct AmountField: View {
    @Binding var text: String
    var color: Color = .primary
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Money.symbol)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.secondary)
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .focused(focus)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .minimumScaleFactor(0.5)
        }
        .padding(.vertical, 6)
    }
}
