import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKeys.onboardingDone) private var onboardingDone = false
    @AppStorage(SettingsKeys.currency) private var currency = "EUR"

    @State private var step = 0
    @State private var accountName = "Conto principale"
    @State private var accountIcon = "building.columns.fill"
    @State private var accountColor = "#0A84FF"
    @State private var balanceText = ""
    @State private var negative = false
    @State private var useDefaultCategories = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(i <= step ? Color.accentColor : Color(.tertiarySystemFill))
                            .frame(width: i == step ? 22 : 8, height: 8)
                    }
                }
                .animation(.spring(duration: 0.3), value: step)
                Spacer()
                if step < 2 {
                    Button("Salta") { finish() }
                        .font(.subheadline.weight(.medium))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            TabView(selection: $step) {
                currencyStep.tag(0)
                accountStep.tag(1)
                categoriesStep.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            Button {
                if step < 2 {
                    withAnimation { step += 1 }
                } else {
                    finish()
                }
            } label: {
                Text(step < 2 ? "Continua" : "Inizia a usare Tasca")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundStyle(Color.white)
                    .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: Passi

    private var currencyStep: some View {
        Form {
            Section {
                VStack(spacing: 14) {
                    IconBadge(icon: "wallet.pass.fill", color: .accentColor, size: 84)
                    Text("Benvenuto in Tasca")
                        .font(.largeTitle.weight(.bold))
                        .multilineTextAlignment(.center)
                    Text("Spese, entrate, conti e abbonamenti in un solo posto. Iniziamo con tre domande veloci.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }
            Section("Che valuta usi?") {
                Picker("Valuta", selection: $currency) {
                    ForEach(Currencies.all, id: \.self) { code in
                        Text("\(code) – \(Currencies.name(code))").tag(code)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
    }

    private var accountStep: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Il tuo primo conto")
                        .font(.title.weight(.bold))
                    Text("Da qui verranno scalate le spese. Potrai aggiungere altri conti (carta, contanti, risparmi…) quando vuoi.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                .padding(.vertical, 6)
                .listRowBackground(Color.clear)
            }
            Section {
                HStack(spacing: 14) {
                    IconBadge(icon: accountIcon, color: Color(hex: accountColor), size: 52)
                    TextField("Nome del conto", text: $accountName)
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
                Text("Saldo attuale")
            }
            Section("Colore") {
                ColorSwatchPicker(hex: $accountColor)
            }
            Section("Icona") {
                IconGridPicker(icon: $accountIcon, symbols: SymbolSet.accounts, color: Color(hex: accountColor))
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var categoriesStep: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Categorie")
                        .font(.title.weight(.bold))
                    Text("Vuoi partire con le categorie già pronte? Potrai modificarle, cambiarne i colori e aggiungerne di nuove.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                .padding(.vertical, 6)
                .listRowBackground(Color.clear)
            }
            Section {
                Toggle("Usa le categorie predefinite", isOn: $useDefaultCategories)
            }
            if useDefaultCategories {
                Section("Spese") {
                    seedGrid(DefaultData.expense)
                }
                Section("Entrate") {
                    seedGrid(DefaultData.income)
                }
            }
        }
    }

    private func seedGrid(_ seeds: [DefaultData.CategorySeed]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 6)], spacing: 14) {
            ForEach(seeds) { s in
                VStack(spacing: 6) {
                    IconBadge(icon: s.icon, color: Color(hex: s.color), size: 44)
                    Text(s.name)
                        .font(.caption2)
                        .lineLimit(1)
                        .foregroundStyle(Color.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: Fine

    private func finish() {
        let existingAccounts = (try? context.fetchCount(FetchDescriptor<Account>())) ?? 0
        if existingAccounts == 0 {
            let name = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
            let cents = Money.parse(balanceText) ?? 0
            let account = Account(name: name.isEmpty ? "Conto principale" : name,
                                  icon: accountIcon,
                                  colorHex: accountColor,
                                  initialBalanceCents: negative ? -cents : cents,
                                  isDefault: true)
            context.insert(account)
        }
        let existingCategories = (try? context.fetchCount(FetchDescriptor<Category>())) ?? 0
        if useDefaultCategories && existingCategories == 0 {
            DefaultData.insertCategories(context: context)
        }
        try? context.save()
        withAnimation { onboardingDone = true }
        Task { await Notifier.requestAuthorization() }
    }
}
