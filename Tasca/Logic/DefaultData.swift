import Foundation
import SwiftData

enum DefaultData {
    struct CategorySeed: Identifiable {
        let name: String
        let icon: String
        let color: String
        var id: String { name + icon }
    }

    static let expense: [CategorySeed] = [
        .init(name: "Spesa", icon: "cart.fill", color: "#34C759"),
        .init(name: "Ristoranti", icon: "fork.knife", color: "#FF9500"),
        .init(name: "Trasporti", icon: "car.fill", color: "#0A84FF"),
        .init(name: "Casa", icon: "house.fill", color: "#A2845E"),
        .init(name: "Bollette", icon: "lightbulb.fill", color: "#FFCC00"),
        .init(name: "Svago", icon: "film.fill", color: "#AF52DE"),
        .init(name: "Shopping", icon: "bag.fill", color: "#FF2D55"),
        .init(name: "Salute", icon: "heart.fill", color: "#FF3B30"),
        .init(name: "Abbonamenti", icon: "repeat", color: "#5856D6"),
        .init(name: "Viaggi", icon: "airplane", color: "#32ADE6"),
        .init(name: "Regali", icon: "gift.fill", color: "#FF6B6B"),
        .init(name: "Altro", icon: "shippingbox.fill", color: "#8E8E93"),
    ]

    static let income: [CategorySeed] = [
        .init(name: "Stipendio", icon: "briefcase.fill", color: "#34C759"),
        .init(name: "Extra", icon: "banknote.fill", color: "#00C7BE"),
        .init(name: "Regali ricevuti", icon: "gift.fill", color: "#FF9F0A"),
        .init(name: "Rimborsi", icon: "arrow.uturn.backward", color: "#0A84FF"),
        .init(name: "Altro", icon: "shippingbox.fill", color: "#8E8E93"),
    ]

    @MainActor
    static func insertCategories(context: ModelContext) {
        for (i, seed) in expense.enumerated() {
            context.insert(Category(name: seed.name, icon: seed.icon, colorHex: seed.color, kind: .expense, sortOrder: i))
        }
        for (i, seed) in income.enumerated() {
            context.insert(Category(name: seed.name, icon: seed.icon, colorHex: seed.color, kind: .income, sortOrder: i))
        }
    }
}
