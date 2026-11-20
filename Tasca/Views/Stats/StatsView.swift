import SwiftUI
import SwiftData
import Charts

struct CategorySlice: Identifiable {
    let id: String
    let name: String
    let icon: String
    let color: Color
    var cents: Int
}

struct MonthPoint: Identifiable {
    let id = UUID()
    let label: String
    let type: String
    let value: Double
}

struct BalancePoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

struct TagStat: Identifiable {
    let id: UUID
    let name: String
    let cents: Int
}

struct StatsView: View {
    @Query(sort: \Movement.date) private var entries: [Movement]
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query private var recurrings: [Recurring]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var periodKind: PeriodKind = .month
    @State private var anchor = Date()
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var accountFilter: Account?
    @State private var trendMonths = 6

    // MARK: Dati

    private var interval: DateInterval {
        switch periodKind {
        case .month:
            return Periods.month(containing: anchor)
        case .year:
            return Periods.year(containing: anchor)
        case .custom:
            let cal = Calendar.current
            let start = cal.startOfDay(for: min(customStart, customEnd))
            let lastDay = cal.startOfDay(for: max(customStart, customEnd))
            let end = cal.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay.addingTimeInterval(86400)
            return DateInterval(start: start, end: end)
        }
    }

    private func inScope(_ e: Movement) -> Bool {
        guard let accountFilter else { return true }
        return e.account?.id == accountFilter.id
    }

    private func scoped(_ period: DateInterval) -> [Movement] {
        entries.filter { period.containsHalfOpen($0.date) && inScope($0) }
    }

    private func totals(_ list: [Movement]) -> (income: Int, expense: Int) {
        var income = 0
        var expense = 0
        for e in list {
            if e.kind == .income { income += e.amountCents }
            if e.kind == .expense { expense += e.amountCents }
        }
        return (income, expense)
    }

    private func slices(_ list: [Movement]) -> [CategorySlice] {
        var dict: [String: CategorySlice] = [:]
        for e in list where e.kind == .expense {
            let key = e.category?.id.uuidString ?? "none"
            if dict[key] == nil {
                dict[key] = CategorySlice(id: key,
                                          name: e.category?.name ?? "Senza categoria",
                                          icon: e.category?.icon ?? "circle.dashed",
                                          color: e.category?.color ?? Color(hex: "#8E8E93"),
                                          cents: 0)
            }
            dict[key]?.cents += e.amountCents
        }
        return dict.values.sorted { $0.cents > $1.cents }
    }

    private var trend: [MonthPoint] {
        var periods: [DateInterval] = []
        var p = Periods.month(containing: Date())
        for _ in 0..<trendMonths {
            periods.insert(p, at: 0)
            p = Periods.previous(p, kind: .month)
        }
        var result: [MonthPoint] = []
        for period in periods {
            let t = totals(scoped(period))
            let label = Periods.shortMonthLabel(period)
            result.append(MonthPoint(label: label, type: "Entrate", value: Double(t.income) / 100))
            result.append(MonthPoint(label: label, type: "Uscite", value: Double(t.expense) / 100))
        }
        return result
    }

    private var balanceSeries: [BalancePoint] {
        let targets: [Account] = accountFilter.map { [$0] } ?? accounts.filter { !$0.isArchived }
        let cal = Calendar.current
        let now = Date()
        guard let thisMonth = cal.date(from: cal.dateComponents([.year, .month], from: now)) else { return [] }
        var points: [BalancePoint] = []
        for i in stride(from: 11, through: 0, by: -1) {
            guard let d = cal.date(byAdding: .month, value: -i + 1, to: thisMonth) else { continue }
            let date = min(d, now)
            let value = targets.reduce(0) { $0 + $1.balance(before: date) }
            points.append(BalancePoint(date: date, value: Double(value) / 100))
        }
        return points
    }

    private func tagStats(_ list: [Movement]) -> [TagStat] {
        tags.compactMap { tag -> TagStat? in
            let cents = list
                .filter { entry in entry.kind == .expense && (entry.tags ?? []).contains(where: { t in t.id == tag.id }) }
                .reduce(0) { $0 + $1.amountCents }
            return cents > 0 ? TagStat(id: tag.id, name: tag.name, cents: cents) : nil
        }
        .sorted { $0.cents > $1.cents }
    }

    private var subscriptions: [Recurring] {
        recurrings.filter { $0.isSubscription && $0.isActive && !$0.isFinished && $0.kind == .expense }
    }

    // MARK: Vista

    var body: some View {
        NavigationStack {
            ScrollView {
                let current = scoped(interval)
                let t = totals(current)
                let previous = totals(scoped(Periods.previous(interval, kind: periodKind)))
                VStack(alignment: .leading, spacing: 22) {
                    periodSelector
                    SummaryCard(income: t.income, expense: t.expense, previousExpense: previous.expense)
                    donutSection(slices(current), total: t.expense)
                    trendSection
                    balanceSection
                    tagSection(tagStats(current))
                    subscriptionSection
                }
                .padding(.horizontal)
                .padding(.bottom, 40)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Statistiche")
        }
    }

    private var periodSelector: some View {
        VStack(spacing: 12) {
            Picker("Periodo", selection: $periodKind) {
                ForEach(PeriodKind.allCases) { k in
                    Text(k.title).tag(k)
                }
            }
            .pickerStyle(.segmented)

            if periodKind == .custom {
                VStack(spacing: 8) {
                    DatePicker("Dal", selection: $customStart, displayedComponents: .date)
                    DatePicker("Al", selection: $customEnd, displayedComponents: .date)
                }
                .card()
            } else {
                HStack {
                    Button { shift(-1) } label: {
                        Image(systemName: "chevron.left").font(.headline)
                            .frame(width: 36, height: 36)
                    }
                    Spacer()
                    Text(Periods.title(interval, kind: periodKind))
                        .font(.headline)
                        .contentTransition(.numericText())
                    Spacer()
                    Button { shift(1) } label: {
                        Image(systemName: "chevron.right").font(.headline)
                            .frame(width: 36, height: 36)
                    }
                    .disabled(interval.end > Date())
                }
            }

            Menu {
                Picker("Conto", selection: $accountFilter) {
                    Text("Tutti i conti").tag(Account?.none)
                    ForEach(accounts) { a in
                        Label(a.name, systemImage: a.icon).tag(Account?.some(a))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: accountFilter?.icon ?? "square.stack.3d.up.fill")
                    Text(accountFilter?.name ?? "Tutti i conti")
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            }
        }
    }

    private func shift(_ value: Int) {
        let component: Calendar.Component = periodKind == .year ? .year : .month
        withAnimation {
            anchor = Calendar.current.date(byAdding: component, value: value, to: anchor) ?? anchor
        }
    }

    private func donutSection(_ data: [CategorySlice], total: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Spese per categoria")
            VStack(spacing: 16) {
                if data.isEmpty {
                    Text("Nessuna spesa in questo periodo.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 80)
                } else {
                    Chart(data) { s in
                        SectorMark(angle: .value("Importo", s.cents),
                                   innerRadius: .ratio(0.62),
                                   angularInset: 1.5)
                            .cornerRadius(5)
                            .foregroundStyle(s.color)
                    }
                    .frame(height: 220)
                    .overlay {
                        VStack(spacing: 2) {
                            Text("Uscite").font(.caption).foregroundStyle(Color.secondary)
                            Text(Money.format(total))
                                .font(.headline)
                                .monospacedDigit()
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                        }
                        .frame(width: 120)
                    }

                    VStack(spacing: 10) {
                        ForEach(data) { s in
                            HStack(spacing: 10) {
                                IconBadge(icon: s.icon, color: s.color, size: 28)
                                Text(s.name).font(.subheadline)
                                Spacer()
                                Text(percent(s.cents, of: total))
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                                    .monospacedDigit()
                                Text(Money.format(s.cents))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .card()
        }
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Andamento") {
                Picker("Mesi", selection: $trendMonths) {
                    Text("6 mesi").tag(6)
                    Text("12 mesi").tag(12)
                }
                .pickerStyle(.menu)
            }
            Chart(trend) { p in
                BarMark(x: .value("Mese", p.label), y: .value("Importo", p.value))
                    .foregroundStyle(by: .value("Tipo", p.type))
                    .position(by: .value("Tipo", p.type))
                    .cornerRadius(4)
            }
            .chartForegroundStyleScale(["Entrate": Color.green, "Uscite": Color.red.opacity(0.85)])
            .chartLegend(position: .top, alignment: .leading)
            .frame(height: 220)
            .card()
        }
    }

    private var balanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(accountFilter == nil ? "Saldo totale nel tempo" : "Saldo di \(accountFilter?.name ?? "")")
            Chart(balanceSeries) { p in
                AreaMark(x: .value("Data", p.date), y: .value("Saldo", p.value))
                    .foregroundStyle(
                        LinearGradient(colors: [Color.accentColor.opacity(0.35), Color.accentColor.opacity(0.02)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("Data", p.date), y: .value("Saldo", p.value))
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .interpolationMethod(.catmullRom)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month, count: 2)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
            .frame(height: 200)
            .card()
        }
    }

    private func tagSection(_ stats: [TagStat]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Spese per etichetta")
            VStack(spacing: 12) {
                if stats.isEmpty {
                    Text("Nessuna spesa con etichette in questo periodo.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                } else {
                    let maxValue = Double(stats.first?.cents ?? 1)
                    ForEach(stats) { s in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("#\(s.name)").font(.subheadline.weight(.medium))
                                Spacer()
                                Text(Money.format(s.cents)).font(.subheadline).monospacedDigit()
                            }
                            GeometryReader { geo in
                                Capsule()
                                    .fill(Color.accentColor.gradient)
                                    .frame(width: max(6, geo.size.width * Double(s.cents) / maxValue))
                            }
                            .frame(height: 6)
                        }
                    }
                }
            }
            .card()
        }
    }

    private var subscriptionSection: some View {
        let monthly = subscriptions.reduce(0.0) { $0 + $1.monthlyCents }
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Abbonamenti") {
                NavigationLink("Vedi") { SubscriptionsView() }
            }
            HStack(spacing: 12) {
                statTile("Al mese", Money.format(Int(monthly.rounded())), "calendar")
                statTile("All'anno", Money.format(Int((monthly * 12).rounded())), "calendar.badge.clock")
                statTile("Attivi", "\(subscriptions.count)", "repeat")
            }
        }
    }

    private func statTile(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(Color.accentColor)
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(Color.secondary)
        }
        .card()
    }

    private func percent(_ part: Int, of total: Int) -> String {
        guard total > 0 else { return "" }
        return "\(Int((Double(part) / Double(total) * 100).rounded()))%"
    }
}

struct SummaryCard: View {
    let income: Int
    let expense: Int
    let previousExpense: Int

    private var change: Double? {
        guard previousExpense > 0 else { return nil }
        return (Double(expense) - Double(previousExpense)) / Double(previousExpense) * 100
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                item("Entrate", income, Color.green)
                Spacer()
                item("Uscite", expense, Color.red)
                Spacer()
                item("Risparmio", income - expense, Color.accentColor)
            }
            if let change {
                let up = change > 0
                HStack(spacing: 6) {
                    Image(systemName: up ? "arrow.up.right" : "arrow.down.right")
                    Text("Uscite \(up ? "+" : "")\(Int(change.rounded()))% rispetto al periodo precedente")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(up ? Color.red : Color.green)
            }
        }
        .card()
    }

    private func item(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(color)
            Text(Money.format(value))
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}
