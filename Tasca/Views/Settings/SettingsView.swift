import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKeys.currency) private var currency = "EUR"
    @AppStorage(SettingsKeys.monthStartDay) private var monthStartDay = 1
    @AppStorage(SettingsKeys.faceID) private var faceID = false
    @AppStorage(SettingsKeys.recurringReminders) private var reminders = true
    @AppStorage(SettingsKeys.budgetAlerts) private var budgetAlerts = true
    @AppStorage(SettingsKeys.weeklySummary) private var weeklySummary = false
    @AppStorage(SettingsKeys.notificationHour) private var hour = 9

    @State private var exportDocument: ExportDocument?
    @State private var exportType: UTType = .json
    @State private var exportName = "Tasca-backup"
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: Data?
    @State private var message: String?

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        Form {
            Section {
                Picker("Valuta", selection: $currency) {
                    ForEach(Currencies.all, id: \.self) { code in
                        Text("\(code) – \(Currencies.name(code))").tag(code)
                    }
                }
                Picker("Il mese inizia il giorno", selection: $monthStartDay) {
                    ForEach(1...28, id: \.self) { d in
                        Text("\(d)").tag(d)
                    }
                }
            } header: {
                Text("Generale")
            } footer: {
                Text("Se lo stipendio arriva a fine mese, imposta quel giorno: budget e statistiche partiranno da lì.")
            }

            Section("Sicurezza") {
                Toggle("Blocca con Face ID", isOn: faceIDBinding)
            }

            Section {
                Toggle("Promemoria pagamenti da confermare", isOn: $reminders)
                Toggle("Avvisi budget (80% e 100%)", isOn: $budgetAlerts)
                Toggle("Riepilogo settimanale (lunedì)", isOn: $weeklySummary)
                Picker("Orario notifiche", selection: $hour) {
                    ForEach(0..<24, id: \.self) { h in
                        Text(String(format: "%02d:00", h)).tag(h)
                    }
                }
            } header: {
                Text("Notifiche")
            }

            Section {
                Button {
                    exportBackup()
                } label: {
                    Label("Esporta backup", systemImage: "square.and.arrow.up")
                }
                Button {
                    showImporter = true
                } label: {
                    Label("Importa backup", systemImage: "square.and.arrow.down")
                }
                Button {
                    exportCSV()
                } label: {
                    Label("Esporta movimenti in CSV (Excel)", systemImage: "tablecells")
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("I dati sono salvati solo su questo iPhone. Esporta un backup ogni tanto e salvalo in File o iCloud Drive: se l'app viene eliminata potrai recuperare tutto.")
            }

            Section("Info") {
                LabeledContent("Versione", value: appVersion)
            }
        }
        .navigationTitle("Impostazioni")
        .onChange(of: reminders) { refreshNotifications() }
        .onChange(of: weeklySummary) { refreshNotifications() }
        .onChange(of: budgetAlerts) { refreshNotifications() }
        .onChange(of: hour) { refreshNotifications() }
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: exportType,
                      defaultFilename: exportName) { result in
            switch result {
            case .success: message = "Esportazione completata."
            case .failure(let error): message = "Esportazione non riuscita: \(error.localizedDescription)"
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    pendingImport = try Data(contentsOf: url)
                } catch {
                    message = "Impossibile leggere il file: \(error.localizedDescription)"
                }
            case .failure(let error):
                message = "Importazione annullata: \(error.localizedDescription)"
            }
        }
        .confirmationDialog("Sostituire tutti i dati attuali con quelli del backup?",
                            isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                            titleVisibility: .visible) {
            Button("Importa e sostituisci", role: .destructive) { importBackup() }
            Button("Annulla", role: .cancel) { pendingImport = nil }
        } message: {
            Text("I dati attuali verranno eliminati. Questa operazione non si può annullare.")
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private var faceIDBinding: Binding<Bool> {
        Binding(
            get: { faceID },
            set: { newValue in
                if newValue {
                    AppLock.authenticate(reason: "Attiva il blocco di Tasca") { ok in
                        if ok { faceID = true }
                    }
                } else {
                    faceID = false
                }
            }
        )
    }

    private func refreshNotifications() {
        Task {
            await Notifier.requestAuthorization()
            Notifier.reschedule(context: context)
        }
    }

    private func dateSuffix() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private func exportBackup() {
        do {
            exportDocument = ExportDocument(data: try BackupService.makeBackup(context: context))
            exportType = .json
            exportName = "Tasca-backup-\(dateSuffix())"
            showExporter = true
        } catch {
            message = "Impossibile creare il backup: \(error.localizedDescription)"
        }
    }

    private func exportCSV() {
        exportDocument = ExportDocument(data: BackupService.makeCSV(context: context))
        exportType = .commaSeparatedText
        exportName = "Tasca-movimenti-\(dateSuffix())"
        showExporter = true
    }

    private func importBackup() {
        guard let data = pendingImport else { return }
        pendingImport = nil
        do {
            try BackupService.restore(data, context: context)
            RecurringEngine.process(context: context)
            Notifier.reschedule(context: context)
            message = "Backup importato correttamente."
        } catch {
            message = "Il file non è un backup valido di Tasca."
        }
    }
}
