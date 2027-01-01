import Foundation

/// Slår en stregkode op hos Open Food Facts. Kun stregkoden sendes.
public enum FoodLookup {
    public enum Failure: Error { case notFound, noNutrition, network }

    public static func parse(_ data: Data, barcode: String) throws -> CustomFood {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let p = root["product"] as? [String: Any] else { throw Failure.notFound }
        let n = p["nutriments"] as? [String: Any] ?? [:]
        func num(_ k: String) -> Double? { (n[k] as? NSNumber)?.doubleValue ?? (n[k] as? String).flatMap(Double.init) }
        let protein = num("proteins_100g"), carbs = num("carbohydrates_100g"), fat = num("fat_100g")
        guard let kcal = num("energy-kcal_100g") ?? num("energy_100g").map({ $0 / 4.184 }) else { throw Failure.noNutrition }
        let names = [p["product_name_da"], p["product_name"], p["product_name_en"]].compactMap { $0 as? String }.filter { !$0.isEmpty }
        let brand = (p["brands"] as? String)?.split(separator: ",").first.map(String.init) ?? ""
        let name = [brand, names.first ?? "Vare \(barcode)"].filter { !$0.isEmpty }.joined(separator: " ")
        let portion = (p["serving_quantity"] as? NSNumber)?.doubleValue ?? (p["serving_quantity"] as? String).flatMap(Double.init) ?? 100
        return CustomFood(name: name, per100: Macros(kcal: kcal, protein: protein ?? 0, carbs: carbs ?? 0, fat: fat ?? 0, fiber: num("fiber_100g") ?? 0),
                          portionGrams: portion > 0 ? portion : 100, barcode: barcode,
                          alcoholPercent: (num("alcohol_100g") ?? num("alcohol")).flatMap { $0 > 0 && $0 < 100 ? $0 : nil })
    }

    public static func fetch(_ barcode: String) async throws -> CustomFood {
        guard !barcode.isEmpty, barcode.allSatisfy({ $0.isASCII && $0.isNumber }) else { throw Failure.notFound }
        let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json?fields=product_name,product_name_da,product_name_en,brands,serving_quantity,nutriments")!
        var r = URLRequest(url: url, timeoutInterval: 12)
        r.setValue("FitnessApp/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let result: (Data, URLResponse)
        do { result = try await URLSession.shared.data(for: r) } catch { throw Failure.network }
        let code = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404 { throw Failure.notFound }
        guard code == 200 else { throw Failure.network }
        return try parse(result.0, barcode: barcode)
    }
}
