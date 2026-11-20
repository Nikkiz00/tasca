# Tasca

App iPhone (SwiftUI + SwiftData, iOS 17+) per segnare spese, entrate, trasferimenti, pagamenti ricorrenti e abbonamenti su più conti. Include categorie colorate, etichette, budget, spese abituali con un tocco e statistiche.

I dati restano **solo sul telefono**. Per non perderli usa *Altro → Impostazioni → Esporta backup*.

## Come ottenere l'app sul telefono (senza Mac)

### 1. Metti il codice su GitHub
1. Crea un repository **privato** su github.com (es. `tasca`), senza README.
2. Da questa cartella:
   ```bash
   git init
   git add .
   git commit -m "Prima versione di Tasca"
   git branch -M main
   git remote add origin https://github.com/TUO-UTENTE/tasca.git
   git push -u origin main
   ```

### 2. Compila con GitHub Actions
- Ogni `push` su `main` avvia la build in automatico (scheda **Actions** del repository). Puoi anche avviarla a mano con **Run workflow**.
- La build dura circa 5-10 minuti su macOS. Nei repository privati hai circa 200 minuti macOS gratuiti al mese.
- A build finita, in fondo alla pagina della build scarica l'artefatto **Tasca-ipa**. È uno zip: estrai `Tasca.ipa`.
- Se la build fallisce, scarica l'artefatto **build-log** per vedere gli errori.

### 3. Installa con Sideloadly
1. Collega l'iPhone al PC con il cavo e apri Sideloadly.
2. Trascina `Tasca.ipa`, inserisci il tuo Apple ID e premi **Start**.
3. Sull'iPhone: *Impostazioni → Generali → VPN e gestione dispositivi* → autorizza il tuo Apple ID.
4. Attiva la *Modalità sviluppatore* se richiesta (*Impostazioni → Privacy e sicurezza*).

**Ogni 7 giorni** la firma scade (Apple ID gratuito). Reinstallala con Sideloadly, oppure attiva il rinnovo automatico (auto-refresh). Reinstallando la stessa app (stesso bundle ID `com.tasca.app`) **i dati restano**. Non eliminare l'app dal telefono.

## Struttura

```
project.yml                 progetto Xcode (generato da XcodeGen)
.github/workflows/build.yml build IPA non firmata
Tasca/
  App/        avvio, schermata principale, blocco Face ID
  Models/     modelli SwiftData (Conto, Categoria, Etichetta, Movimento, Ricorrente, Spesa abituale, Budget)
  Logic/      importi, periodi, saldi, ricorrenze, notifiche, backup
  Views/      Home, Movimenti, Statistiche, gestione, impostazioni, onboarding
```

Se un giorno avrai un Mac: `brew install xcodegen && xcodegen generate`, poi apri `Tasca.xcodeproj`.
