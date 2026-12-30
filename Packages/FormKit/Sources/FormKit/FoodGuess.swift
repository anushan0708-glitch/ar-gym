import Foundation

/// Almindelige skøn på enheder for scannede og egne varer, gættet ud fra navnet. Vægtene er omtrentlige.
public enum FoodGuess {
    private static let rules: [(words: [String], unit: String, grams: Double)] = [
        (["pålægschokolade", "paalaegschokolade"], "skive", 5),
        (["smør", "smørbar", "kærgården", "lurpak", "bakkedal", "margarine", "plantesmør"], "tyndt lag", 7),
        (["rugbrød"], "skive", 50),
        (["toastbrød", "franskbrød", "sandwichbrød", "fuldkornsbrød"], "skive", 35),
        (["knækbrød"], "stk", 12),
        (["skiveost", "ost", "danbo", "havarti", "cheddar", "gouda", "emmentaler"], "skive", 20),
        (["skinke", "kalkun", "kalkunbryst", "kyllingebryst", "hamburgerryg", "spegepølse", "salami", "rullepølse", "pålæg"], "skive", 12),
        (["æg"], "stk", 55),
        (["skyr", "yoghurt", "kvark"], "portion", 150),
        (["mælk", "skummetmælk", "minimælk", "letmælk", "kakaomælk"], "glas", 200),
        (["banan"], "stk", 110), (["æble"], "stk", 150),
    ]

    public static func units(for name: String) -> [FoodUnit] {
        let words = Set(name.lowercased().split { !$0.isLetter }.map(String.init))
        // Første regel vinder, så pålægschokolade ikke også bliver til noget andet.
        guard let r = rules.first(where: { !words.isDisjoint(with: $0.words) }) else { return [] }
        return [FoodUnit(name: r.unit, grams: r.grams)]
    }
}
