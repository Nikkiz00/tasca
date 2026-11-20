import SwiftUI

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

enum Palette {
    static let all: [String] = [
        "#34C759", "#00C7BE", "#30B0C7", "#32ADE6",
        "#0A84FF", "#5856D6", "#AF52DE", "#FF2D55",
        "#FF3B30", "#FF6B6B", "#FF9500", "#FF9F0A",
        "#FFCC00", "#A2845E", "#64748B", "#8E8E93",
    ]
}

enum SymbolSet {
    static let categories: [String] = [
        "cart.fill", "fork.knife", "cup.and.saucer.fill", "takeoutbag.and.cup.and.straw.fill",
        "car.fill", "fuelpump.fill", "tram.fill", "bicycle", "parkingsign.circle.fill",
        "house.fill", "lightbulb.fill", "drop.fill", "flame.fill", "wifi", "phone.fill",
        "film.fill", "tv.fill", "gamecontroller.fill", "music.note", "book.fill",
        "bag.fill", "tshirt.fill", "gift.fill", "sparkles", "scissors",
        "heart.fill", "cross.case.fill", "pills.fill", "dumbbell.fill", "stethoscope",
        "airplane", "suitcase.fill", "bed.double.fill", "beach.umbrella.fill", "map.fill",
        "repeat", "graduationcap.fill", "pawprint.fill", "figure.and.child.holdinghands", "wrench.and.screwdriver.fill",
        "briefcase.fill", "banknote.fill", "creditcard.fill", "arrow.uturn.backward", "chart.line.uptrend.xyaxis",
        "building.columns.fill", "percent", "star.fill", "leaf.fill", "shippingbox.fill",
    ]

    static let accounts: [String] = [
        "building.columns.fill", "creditcard.fill", "banknote.fill", "wallet.pass.fill",
        "eurosign.circle.fill", "dollarsign.circle.fill", "sterlingsign.circle.fill", "bitcoinsign.circle.fill",
        "briefcase.fill", "house.fill", "person.fill", "person.2.fill",
        "cart.fill", "gift.fill", "airplane", "chart.line.uptrend.xyaxis",
        "lock.fill", "star.fill", "leaf.fill", "giftcard.fill",
    ]
}

// MARK: - Componenti di base

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}

struct IconBadge: View {
    let icon: String
    let color: Color
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.bold))
            Spacer()
            trailing()
                .font(.subheadline)
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

struct AddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 60, height: 60)
                .background(Color.accentColor.gradient, in: Circle())
                .shadow(color: Color.black.opacity(0.2), radius: 10, y: 5)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Nuovo movimento")
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// Layout che va a capo automaticamente (per le etichette).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Aspetto dei modelli

extension Account {
    var color: Color { Color(hex: colorHex) }
}

extension Category {
    var color: Color { Color(hex: colorHex) }
}

extension Movement {
    var iconName: String {
        if kind == .transfer { return "arrow.left.arrow.right" }
        return category?.icon ?? (kind == .income ? "arrow.down" : "circle.dashed")
    }

    var color: Color {
        if kind == .transfer { return Color(hex: "#64748B") }
        return category?.color ?? Color(hex: "#8E8E93")
    }

    var displayTitle: String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if kind == .transfer { return "Trasferimento" }
        return category?.name ?? "Senza categoria"
    }

    var subtitle: String {
        var parts: [String] = []
        let hasNote = !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasNote, kind != .transfer, let name = category?.name { parts.append(name) }
        if kind == .transfer {
            parts.append("\(account?.name ?? "?") → \(toAccount?.name ?? "?")")
        } else if let name = account?.name {
            parts.append(name)
        }
        let tagText = (tags ?? []).map { "#\($0.name)" }.joined(separator: " ")
        if !tagText.isEmpty { parts.append(tagText) }
        return parts.joined(separator: " · ")
    }

    var amountString: String {
        switch kind {
        case .expense: return "−" + Money.format(amountCents)
        case .income: return "+" + Money.format(amountCents)
        case .transfer: return Money.format(amountCents)
        }
    }

    var amountColor: Color {
        switch kind {
        case .expense: return Color.primary
        case .income: return Color.green
        case .transfer: return Color.secondary
        }
    }
}

extension Recurring {
    var iconName: String {
        if let icon = category?.icon { return icon }
        switch kind {
        case .income: return "arrow.down"
        case .transfer: return "arrow.left.arrow.right"
        case .expense: return "arrow.triangle.2.circlepath"
        }
    }

    var color: Color { category?.color ?? Color.accentColor }
}

extension QuickExpense {
    var color: Color { category?.color ?? Color.accentColor }
}

// MARK: - Riga movimento

struct EntryRow: View {
    let entry: Movement

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: entry.iconName, color: entry.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayTitle)
                    .font(.body)
                    .lineLimit(1)
                if !entry.subtitle.isEmpty {
                    Text(entry.subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(entry.amountString)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(entry.amountColor)
        }
        .contentShape(Rectangle())
    }
}
