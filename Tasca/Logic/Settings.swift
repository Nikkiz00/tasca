import Foundation

enum SettingsKeys {
    static let currency = "currencyCode"
    static let onboardingDone = "onboardingDone"
    static let monthStartDay = "monthStartDay"
    static let faceID = "faceIDEnabled"
    static let notificationHour = "notificationHour"
    static let recurringReminders = "recurringRemindersEnabled"
    static let budgetAlerts = "budgetAlertsEnabled"
    static let weeklySummary = "weeklySummaryEnabled"
}

enum AppSettings {
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            SettingsKeys.currency: "EUR",
            SettingsKeys.onboardingDone: false,
            SettingsKeys.monthStartDay: 1,
            SettingsKeys.faceID: false,
            SettingsKeys.notificationHour: 9,
            SettingsKeys.recurringReminders: true,
            SettingsKeys.budgetAlerts: true,
            SettingsKeys.weeklySummary: false,
        ])
    }
}

enum Currencies {
    static let all = ["EUR", "USD", "GBP", "CHF", "SEK", "NOK", "DKK", "PLN", "CZK", "RON", "CAD", "AUD"]

    static func name(_ code: String) -> String {
        Locale(identifier: "it_IT").localizedString(forCurrencyCode: code)?.capitalizedFirst ?? code
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
