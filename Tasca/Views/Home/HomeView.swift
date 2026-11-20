import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \QuickExpense.sortOrder) private var quickExpenses: [QuickExpense]
    @Query private var recurrings: [Recurring]
    @Query private var budgets: [Budget]
    @Query(sort: \Movement.date, order: .reverse) private var entries: [Movement]

    @State private var confirming: Recurring?
    @State private var variableQuick: QuickExpense?
    @State private var editingEntry: Movement?
    @State private var toast: Movement?
    @State private var toastTask: Task<Void, Never>?

    private var activeAccounts: [Account] { accounts.filter { !$0.isArchived } }
    private var period: DateInterval { Periods.month(containing: Date()) }

    private var monthTotals: (income: Int, expense: Int) {
        var income = 0
        var expense = 0
        for e in entries where period.containsHalfOpen(e.date) {
            if e.kind == .income { income += e.amountCents }
            if e.kind == .expense { expense += e.amountCents }
        }
        return (income, expense)
    }

    private var pending: [Recurring] {
        recurrings
            .filter { !$0.autoRecord && $0.isDue }
            .sorted { ($0.nextDate ?? .distantFuture) < ($1.nextDate ?? .distantFuture) }
    }

    private var upcoming: [UpcomingItem] {
        let now = Date()
        let limit = Calendar.current.date(byAdding: .day, value: 14, to: now) ?? now
        return recurrings
            .compactMap { r -> UpcomingItem? in
                guard let d = r.nextDate, d > now, d <= limit else { return nil }
                return UpcomingItem(recurring: r, date: d)
            }
            .sorted { $0.date < $1.date }
    }

    private var sortedBudgets: [Budget] {
        budgets
            .filter { $0.category != nil }
            .sorted { ($0.category?.name ?? "") < ($1.category?.name ?? "") }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    let totals = monthTotals
                    BalanceCard(
                        total: activeAccounts.reduce(0) { $0 + $1.balanceCents },
                        income: totals.income,
                        expense: totals.expense,
                        periodTitle: Periods.title(period, kind: .month)
                    )

                    if !activeAccounts.isEmpty { accountsSection }
                    if !pending.isEmpty { pendingSection }
                    quickSection
                    if !sortedBudgets.isEmpty { budgetSection }
                    if !upcoming.isEmpty { upcomingSection }
                    recentSection
                }
                .padding(.horizontal)
                .padding(.top, 4)
                .padding(.bottom, 110)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Tasca")
            .sheet(item: $confirming) { r in
                ConfirmRecurringView(recurring: r)
            }
            .sheet(item: $variableQuick) { q in
                QuickAmountView(quick: q) { entry in showToast(entry) }
            }
            .sheet(item: $editingEntry) { e in
                EntryEditorView(entry: e)
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    ToastView(entry: toast) { undo(toast) }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 86)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sensoryFeedback(.success, trigger: toast?.id)
        }
    }

    // MARK: Sezioni

    private var accountsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Conti") {
                NavigationLink("Gestisci") { AccountsView() }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(activeAccounts) { a in
                        AccountCard(account: a)
                    }
                }
                .padding(.horizontal, 1)
            }
        }
    }

    private var pendingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Da confermare")
            VStack(spacing: 0) {
                ForEach(Array(pending.enumerated()), id: \.element.id) { index, r in
                    if index > 0 { Divider().padding(.leading, 48) }
                    HStack(spacing: 12) {
                        IconBadge(icon: r.iconName, color: r.color)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.body.weight(.medium)).lineLimit(1)
                            Text("Scaduto \(Formatters.relativeDay(r.nextDate ?? Date()).lowercased()) · \(Money.format(r.amountCents))")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        Button("Conferma") { confirming = r }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .clipShape(Capsule())
                    }
                    .padding(.vertical, 8)
                }
            }
            .card()
        }
    }

    private var quickSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Spese abituali") {
                NavigationLink(quickExpenses.isEmpty ? "Aggiungi" : "Modifica") { QuickExpensesView() }
            }
            if quickExpenses.isEmpty {
                HStack(spacing: 14) {
                    IconBadge(icon: "bolt.fill", color: .accentColor, size: 40)
                    Text("Aggiungi le spese che fai spesso (caffè, benzina…) e registrale con un tocco.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                .card()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                    ForEach(quickExpenses) { q in
                        QuickButton(quick: q) { tapQuick(q) }
                    }
                }
            }
        }
    }

    private var budgetSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Budget") {
                NavigationLink("Gestisci") { BudgetsView() }
            }
            VStack(spacing: 16) {
                ForEach(sortedBudgets) { b in
                    BudgetRow(budget: b, period: period)
                }
            }
            .card()
        }
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("In arrivo") {
                NavigationLink("Ricorrenti") { RecurringListView() }
            }
            VStack(spacing: 0) {
                ForEach(Array(upcoming.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().padding(.leading, 48) }
                    HStack(spacing: 12) {
                        IconBadge(icon: item.recurring.iconName, color: item.recurring.color)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.recurring.name).font(.body).lineLimit(1)
                            Text(Formatters.relativeDay(item.date) + (item.recurring.autoRecord ? "" : " · da confermare"))
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        Text(Money.format(item.recurring.amountCents))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(item.recurring.kind == .income ? Color.green : Color.primary)
                    }
                    .padding(.vertical, 8)
                }
            }
            .card()
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Ultimi movimenti")
            if entries.isEmpty {
                HStack(spacing: 14) {
                    IconBadge(icon: "plus", color: .accentColor, size: 40)
                    Text("Nessun movimento. Tocca + per registrare la prima spesa o entrata.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entries.prefix(6).enumerated()), id: \.element.id) { index, e in
                        if index > 0 { Divider().padding(.leading, 48) }
                        Button { editingEntry = e } label: { EntryRow(entry: e) }
                            .buttonStyle(.plain)
                            .padding(.vertical, 8)
                    }
                }
                .card()
            }
        }
    }

    // MARK: Azioni

    private func tapQuick(_ q: QuickExpense) {
        if q.isFixedAmount && q.amountCents > 0 {
            if let entry = q.record(amountCents: q.amountCents, defaultAccount: accounts.defaultAccount, context: context) {
                showToast(entry)
            }
        } else {
            variableQuick = q
        }
    }

    private func showToast(_ entry: Movement) {
        withAnimation(.spring(duration: 0.35)) { toast = entry }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled {
                withAnimation(.easeOut) { toast = nil }
            }
        }
    }

    private func undo(_ entry: Movement) {
        toastTask?.cancel()
        context.delete(entry)
        try? context.save()
        withAnimation { toast = nil }
    }
}

struct UpcomingItem: Identifiable {
    let recurring: Recurring
    let date: Date
    var id: UUID { recurring.id }
}

// MARK: - Componenti Home

struct BalanceCard: View {
    let total: Int
    let income: Int
    let expense: Int
    let periodTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Saldo totale")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.secondary)
                Text(Money.format(total))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
            Divider()
            HStack(alignment: .top) {
                stat("Entrate", income, .green, "arrow.down.circle.fill")
                Spacer()
                stat("Uscite", expense, .red, "arrow.up.circle.fill")
                Spacer()
                stat("Risparmio", income - expense, .accentColor, "leaf.circle.fill")
            }
            Text(periodTitle)
                .font(.caption)
                .foregroundStyle(Color.secondary)
        }
        .card()
    }

    private func stat(_ title: String, _ value: Int, _ color: Color, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.medium))
                .foregroundStyle(color)
            Text(Money.format(value))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

struct AccountCard: View {
    let account: Account

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                IconBadge(icon: account.icon, color: account.color, size: 32)
                Spacer()
                if account.isDefault {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(Color.yellow)
                }
            }
            Text(account.name)
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
            Text(Money.format(account.balanceCents))
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(account.balanceCents < 0 ? Color.red : Color.primary)
        }
        .padding(14)
        .frame(width: 156, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct QuickButton: View {
    let quick: QuickExpense
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                IconBadge(icon: quick.icon, color: quick.color, size: 34)
                Text(quick.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(Color.primary)
                Text(quick.isFixedAmount && quick.amountCents > 0 ? Money.format(quick.amountCents) : "Importo libero")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}

struct BudgetRow: View {
    let budget: Budget
    let period: DateInterval

    var body: some View {
        let spent = budget.category?.spentCents(in: period) ?? 0
        let limit = max(budget.limitCents, 1)
        let ratio = Double(spent) / Double(limit)
        let baseColor: Color = budget.category?.color ?? Color.accentColor
        let barColor: Color = ratio >= 1 ? Color.red : (ratio >= 0.8 ? Color.orange : baseColor)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                IconBadge(icon: budget.category?.icon ?? "tag.fill", color: baseColor, size: 28)
                Text(budget.category?.name ?? "—")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Money.format(spent)) / \(Money.format(budget.limitCents))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Color.secondary)
            }
            ProgressView(value: min(ratio, 1))
                .tint(barColor)
            Text(ratio >= 1
                 ? "Superato di \(Money.format(spent - budget.limitCents))"
                 : "Restano \(Money.format(budget.limitCents - spent))")
                .font(.caption2)
                .foregroundStyle(ratio >= 1 ? Color.red : Color.secondary)
        }
    }
}

struct ToastView: View {
    let entry: Movement
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.green)
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text("Registrato").font(.caption).foregroundStyle(Color.secondary)
                Text("\(entry.displayTitle) · \(Money.format(entry.amountCents))")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            Spacer()
            Button("Annulla", action: onUndo)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color.black.opacity(0.15), radius: 12, y: 4)
    }
}

// MARK: - Fogli rapidi

struct QuickAmountView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    let quick: QuickExpense
    var onSaved: (Movement) -> Void

    @State private var amountText = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        IconBadge(icon: quick.icon, color: quick.color, size: 40)
                        VStack(alignment: .leading) {
                            Text(quick.name).font(.headline)
                            Text((quick.account ?? accounts.defaultAccount)?.name ?? "Nessun conto")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
                Section("Importo") {
                    AmountField(text: $amountText, color: quick.kind == .income ? .green : .primary, focus: $focused)
                }
            }
            .navigationTitle(quick.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Registra") {
                        if let e = quick.record(amountCents: Money.parse(amountText) ?? 0,
                                                defaultAccount: accounts.defaultAccount, context: context) {
                            onSaved(e)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled((Money.parse(amountText) ?? 0) <= 0)
                }
            }
            .onAppear {
                if quick.amountCents > 0 { amountText = Money.editString(quick.amountCents) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { focused = true }
            }
        }
        .presentationDetents([.medium])
    }
}

struct ConfirmRecurringView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let recurring: Recurring

    @State private var amountText = ""
    @State private var date = Date()
    @State private var loaded = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        IconBadge(icon: recurring.iconName, color: recurring.color, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recurring.name).font(.headline)
                            Text("Scadenza del \(Formatters.shortDate(recurring.nextDate ?? Date()))")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
                Section {
                    AmountField(text: $amountText, color: recurring.kind == .income ? .green : .primary, focus: $focused)
                } header: {
                    Text("Importo")
                } footer: {
                    Text("Puoi correggere l'importo se è cambiato (es. bolletta).")
                }
                Section {
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    if let name = recurring.account?.name {
                        LabeledContent("Conto", value: name)
                    }
                }
                Section {
                    Button("Salta questa scadenza", role: .destructive) {
                        recurring.advance()
                        finish()
                    }
                }
            }
            .navigationTitle("Conferma pagamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Registra") {
                        recurring.record(on: date, amountCents: Money.parse(amountText) ?? 0, context: context)
                        finish()
                    }
                    .fontWeight(.semibold)
                    .disabled((Money.parse(amountText) ?? 0) <= 0 || recurring.account == nil)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                amountText = Money.editString(recurring.amountCents)
                date = recurring.nextDate ?? Date()
            }
        }
    }

    private func finish() {
        try? context.save()
        if recurring.kind == .expense {
            BudgetMonitor.check(category: recurring.category)
        }
        Notifier.reschedule(context: context)
        dismiss()
    }
}
