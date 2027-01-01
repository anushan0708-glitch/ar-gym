import Foundation

public struct Ingredient: Identifiable, Hashable, Sendable {
    public let id, name, aisle: String
    public let per100: Macros
    public let allergens: Set<String>
    /// Fx "beef" eller "fish": hele gruppen kan vælges fra på én gang.
    public let group: String
    public let pieceGrams: Double?
    public let pieceName: String?
    /// Krydderier og basisvarer, man ofte har.
    public let pantry: Bool
    /// Hverken kød, fisk, skaldyr eller æg.
    public var isVegetarian: Bool {
        !["Kød", "Fisk"].contains(aisle) && !["beef", "chicken", "fish", "lamb", "pork", "shellfish", "egg"].contains(group)
            && allergens.isDisjoint(with: ["fisk", "skaldyr", "æg"])
    }
}

/// Færdig mad og drikke til logning. Næring pr. portion.
public struct ReadyFood: Identifiable, Hashable, Sendable {
    public let id, name, portion: String
    public let macros: Macros
    public let units: Double
    public let kind: String
    /// Kæden, hvis det er fastfood (kind = "ff:<kæde>").
    public var chain: String? { kind.hasPrefix("ff:") ? String(kind.dropFirst(3)) : nil }
}

/// En naturlig enhed for en råvare, fx en skive eller en spiseske.
public struct FoodUnit: Hashable, Sendable {
    public let name: String
    public let grams: Double
    public init(name: String, grams: Double) { self.name = name; self.grams = grams }
}

/// Hvad en råvare indeholder, og hvad stofferne gør i kroppen.
public struct NutrientInfo: Hashable, Sendable {
    public let contains, goodFor: String
}

public struct RecipeItem: Hashable, Sendable {
    public let ingredientID: String
    public let grams: Double
    /// Kan udelades, hvis han ikke kan lide den.
    public let optional: Bool
}

public struct Recipe: Identifiable, Hashable, Sendable {
    public let id, name: String
    public let cuisine: Cuisine
    public let slots: Set<MealSlot>
    public let minutes: Int
    /// Antal dage retten kan holde sig på køl. 0 = spises frisk.
    public let keepsDays: Int
    public let items: [RecipeItem]
    public let steps: [String]
}

public struct Exercise: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case weight, body, seconds, minutes }
    public var id, name, muscle: String
    public var kind: Kind
    public var cue: String
    public init(id: String, name: String, muscle: String, kind: Kind, cue: String = "") {
        self.id = id; self.name = name; self.muscle = muscle; self.kind = kind; self.cue = cue
    }
    /// Øvelser, hvor man går en strækning med vægt. De logges som vægt gange længder a ca. 20 m, så `SetLog.reps` er antal længder.
    public static let distanceIDs: Set<String> = ["farmers_walk", "slaedeskub"]
    public var isDistance: Bool { Self.distanceIDs.contains(id) }
    /// Anbefalet pause efter et sæt i sekunder. 0 = ingen pause (kondi og bevægelighed).
    public var restSeconds: Int {
        if muscle == "Kondi" || muscle == "Bevægelighed" || kind == .minutes { return 0 }
        if ["squat", "goblet", "benpres", "hack_squat", "rdl", "doedloeft", "lunges", "hip_thrust", "slaedeskub"].contains(id) { return 120 }
        return muscle == "Mave" && !isDistance ? 60 : 90
    }
    public var repUnit: String {
        if isDistance { return "længder" }
        return switch kind {
        case .weight, .body: "gentagelser"
        case .seconds: "sekunder"
        case .minutes: "minutter"
        }
    }
}

public struct TemplateItem: Hashable, Sendable {
    public let exerciseID: String
    public let sets, low, high: Int
    /// Forsigtig øvelse: vægten stiger senere og i mindre trin. Se Training.nextSets.
    public var cautious = false
    /// Starter med et opvarmningssæt uden vægt før de rigtige sæt.
    public var warmup = false
}

public struct WorkoutTemplate: Identifiable, Hashable, Sendable {
    public let id, name, program: String
    public let items: [TemplateItem]
}

public struct CatalogError: Error, CustomStringConvertible { public let description: String }

public struct Catalog: Sendable {
    public let ingredients: [Ingredient]
    public let recipes: [Recipe]
    public let foods: [ReadyFood]
    /// Fastfoodkæder i den rækkefølge, de står i filen.
    public let chains: [String]
    public let exercises: [Exercise]
    public let templates: [WorkoutTemplate]
    /// Husholdningsmål pr. råvare-id.
    public let units: [String: [FoodUnit]]
    /// Instruktionsvideo pr. øvelses-id.
    public let videos: [String: URL]
    /// Vitaminer og mineraler pr. råvare-id.
    public let nutrients: [String: NutrientInfo]
    private let nutrientNames: [String: NutrientInfo]
    private let ingredientIndex: [String: Ingredient]
    private let recipeIndex: [String: Recipe]

    public static let shared: Catalog = {
        do { return try Catalog() } catch { fatalError("Katalogfejl: \(error)") }
    }()

    public static let allergenNames = ["gluten", "mælk", "æg", "nødder", "jordnødder", "soja", "fisk", "skaldyr", "sesam", "sennep", "selleri"]
    /// Muskelgrupper og afdelinger i den rækkefølge, de vises. Værdierne i filerne skal stå her.
    public static let muscles = ["Bryst", "Ryg", "Ben", "Skuldre", "Arme", "Mave", "Kondi", "Bevægelighed"]
    public static let aisles = ["Grønt", "Frugt", "Kød", "Fisk", "Mejeri og æg", "Brød", "Kolonial", "Frost", "Krydderier"]

    /// Gode kilder til protein sammen med jern, zink, omega-3, biotin, D-vitamin eller selen.
    /// Maden hjælper kun, hvis man mangler et af stofferne. Den stopper ikke arveligt hårtab.
    public static let hairFriendly: Set<String> = [
        "aeg", "laks", "roeget_laks", "makrel", "hk_okse", "oksestrimler", "lam",
        "roede_linser", "moong", "urad", "kikaerter", "kidney", "hvide_boenner", "edamame",
        "spinat", "havregryn", "graeskarkerner", "valnoedder", "mandler", "cashew", "chiafroe"]
    /// Kerner og nødder spises i små mængder og tæller derfor med fra 10 g. Resten tæller fra 40 g.
    static let hairSmall: Set<String> = ["graeskarkerner", "valnoedder", "mandler", "cashew", "chiafroe"]

    public func ingredient(_ id: String) -> Ingredient { ingredientIndex[id]! }
    public func recipe(_ id: String) -> Recipe? { recipeIndex[id] }

    static func lines(_ file: String) throws -> [String] {
        guard let url = Bundle.module.url(forResource: file, withExtension: "txt") else {
            throw CatalogError(description: "\(file).txt mangler")
        }
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("//") }
    }
    /// `optional` er antallet af felter til sidst på linjen, der må mangle. De læses som tomme.
    static func fields(_ line: String, _ count: Int, optional: Int = 0) throws -> [String] {
        var f = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        while f.count < count, f.count >= count - optional { f.append("") }
        guard f.count == count else { throw CatalogError(description: "Forkert antal felter: \(line)") }
        return f
    }
    static func number(_ s: String, _ line: String) throws -> Double {
        guard let d = Double(s) else { throw CatalogError(description: "Ikke et tal '\(s)': \(line)") }
        return d
    }

    init() throws {
        // id|navn|afdeling|kcal|protein|kulhydrat|fedt|allergener|gruppe|gram pr. stk|stk-navn|basisvare|fibre
        ingredients = try Self.lines("ingredients").map { l in
            let f = try Self.fields(l, 13, optional: 1)
            return Ingredient(id: f[0], name: f[1], aisle: f[2],
                per100: Macros(kcal: try Self.number(f[3], l), protein: try Self.number(f[4], l), carbs: try Self.number(f[5], l), fat: try Self.number(f[6], l), fiber: f[12].isEmpty ? 0 : try Self.number(f[12], l)),
                allergens: Set(f[7].split(separator: ",").map(String.init)), group: f[8],
                pieceGrams: Double(f[9]), pieceName: f[10].isEmpty ? nil : f[10], pantry: f[11] == "x")
        }
        ingredientIndex = try Dictionary(ingredients.map { ($0.id, $0) }) { a, _ in throw CatalogError(description: "Dublet: \(a.id)") }

        var measures: [String: [FoodUnit]] = [:]
        for l in try Self.lines("units") {
            let f = try Self.fields(l, 3)
            guard ingredientIndex[f[0]] != nil else { throw CatalogError(description: "Enhed: \(l)") }
            measures[f[0], default: []].append(FoodUnit(name: f[1], grams: try Self.number(f[2], l)))
        }
        units = measures

        // = id|navn|køkken|måltider|minutter|holdbarhed, derefter "+ id gram[?]; ..." og "- trin"
        var out: [Recipe] = [], head: [String]?, items: [RecipeItem] = [], steps: [String] = []
        func flush() throws {
            guard let h = head else { return }
            guard let c = Cuisine(rawValue: h[2]) else { throw CatalogError(description: "Køkken: \(h)") }
            let slots = Set(try h[3].split(separator: ",").map { s -> MealSlot in
                guard let m = MealSlot(rawValue: String(s)) else { throw CatalogError(description: "Måltid: \(h)") }
                return m
            })
            guard !items.isEmpty, !steps.isEmpty else { throw CatalogError(description: "Ufuldstændig opskrift: \(h[0])") }
            out.append(Recipe(id: h[0], name: h[1], cuisine: c, slots: slots, minutes: Int(try Self.number(h[4], h[0])),
                              keepsDays: Int(try Self.number(h[5], h[0])), items: items, steps: steps))
            items = []; steps = []
        }
        for l in try Self.lines("recipes") {
            let rest = String(l.dropFirst()).trimmingCharacters(in: .whitespaces)
            switch l.first {
            case "=": try flush(); head = try Self.fields(rest, 6)
            case "+":
                for part in rest.split(separator: ";") {
                    let p = part.split(separator: " ").map(String.init)
                    guard p.count == 2, ingredientIndex[p[0]] != nil else { throw CatalogError(description: "Råvare: \(part) i \(head?[0] ?? "?")") }
                    let opt = p[1].hasSuffix("?")
                    items.append(RecipeItem(ingredientID: p[0], grams: try Self.number(opt ? String(p[1].dropLast()) : p[1], l), optional: opt))
                }
            case "-": steps.append(rest)
            default: throw CatalogError(description: "Ukendt linje: \(l)")
            }
        }
        try flush()
        recipes = out
        recipeIndex = try Dictionary(out.map { ($0.id, $0) }) { a, _ in throw CatalogError(description: "Dublet: \(a.id)") }

        // id|navn|portion|kcal|protein|kulhydrat|fedt|genstande|type|fibre
        var ready = try Self.lines("foods").map { l in
            let f = try Self.fields(l, 10, optional: 1)
            return ReadyFood(id: f[0], name: f[1], portion: f[2],
                macros: Macros(kcal: try Self.number(f[3], l), protein: try Self.number(f[4], l), carbs: try Self.number(f[5], l), fat: try Self.number(f[6], l), fiber: f[9].isEmpty ? 0 : try Self.number(f[9], l)),
                units: try Self.number(f[7], l), kind: f[8])
        }
        // kæde|navn|portion|kcal|protein|kulhydrat|fedt
        var order: [String] = []
        for (n, l) in try Self.lines("fastfood").enumerated() {
            let f = try Self.fields(l, 7)
            if !order.contains(f[0]) { order.append(f[0]) }
            ready.append(ReadyFood(id: "ff\(n)-" + f[0] + "-" + f[1], name: f[1], portion: f[2],
                macros: Macros(kcal: try Self.number(f[3], l), protein: try Self.number(f[4], l), carbs: try Self.number(f[5], l), fat: try Self.number(f[6], l)),
                units: 0, kind: "ff:" + f[0]))
        }
        foods = ready
        chains = order
        // id|vitaminer og mineraler|godt for
        var info: [String: NutrientInfo] = [:]
        for l in try Self.lines("nutrients") {
            let f = try Self.fields(l, 3)
            guard ingredientIndex[f[0]] != nil, info[f[0]] == nil, !f[1].isEmpty, !f[2].isEmpty else { throw CatalogError(description: "Om varen: \(l)") }
            info[f[0]] = NutrientInfo(contains: f[1], goodFor: f[2])
        }
        nutrients = info
        // Råvarernes navne først. Færdig mad med samme id, fx kogt æg, peger på samme tekst.
        var named: [String: NutrientInfo] = [:]
        for (id, name) in ingredients.map({ ($0.id, $0.name) }) + ready.map({ ($0.id, $0.name) }) {
            if let n = info[id], named[Self.shortName(name)] == nil { named[Self.shortName(name)] = n }
        }
        nutrientNames = named
        // id|navn|muskel|type|teknik
        let ex = try Self.lines("exercises").map { l -> Exercise in
            let f = try Self.fields(l, 5)
            guard let k = Exercise.Kind(rawValue: f[3]) else { throw CatalogError(description: "Type: \(l)") }
            return Exercise(id: f[0], name: f[1], muscle: f[2], kind: k, cue: f[4])
        }
        exercises = ex
        var links: [String: URL] = [:]
        for l in try Self.lines("videos") {
            let f = try Self.fields(l, 2)
            guard ex.contains(where: { $0.id == f[0] }), let u = URL(string: f[1]), u.host == "www.youtube.com" else { throw CatalogError(description: "Video: \(l)") }
            links[f[0]] = u
        }
        videos = links
        // id|navn|program|[+]øvelse sæt lav høj[!]; ...  "!" = forsigtig, "+" foran = opvarmningssæt uden vægt først
        templates = try Self.lines("templates").map { l in
            let f = try Self.fields(l, 4)
            return WorkoutTemplate(id: f[0], name: f[1], program: f[2], items: try f[3].split(separator: ";").map { part in
                var p = part.split(separator: " ").map(String.init)
                let warm = p.first?.hasPrefix("+") ?? false
                if warm { p[0].removeFirst() }
                let careful = p.last?.hasSuffix("!") ?? false
                guard p.count == 4, ex.contains(where: { $0.id == p[0] }), let s = Int(p[1]), let lo = Int(p[2]), let hi = Int(careful ? String(p[3].dropLast()) : p[3])
                else { throw CatalogError(description: "Skabelon: \(part)") }
                return TemplateItem(exerciseID: p[0], sets: s, low: lo, high: hi, cautious: careful, warmup: warm)
            })
        }
    }

    /// Navnet før et komma eller "eller", med små bogstaver: "Blåbær, friske eller frosne" bliver til "blåbær".
    static func shortName(_ name: String) -> String {
        let first = name.lowercased().split(separator: ",").first.map(String.init) ?? ""
        return (first.components(separatedBy: " eller ").first ?? first).trimmingCharacters(in: .whitespaces)
    }
    /// Info om en vare: først på råvare-id, ellers på navnet.
    public func nutrients(id: String? = nil, name: String) -> NutrientInfo? {
        if let hit = id.flatMap({ nutrients[$0] }) ?? nutrientNames[Self.shortName(name)] { return hit }
        // Scannede varer og tilberedte udgaver: "Rema Blåbær" og "Stegt laks" finder varen på det sidste ord.
        let last = Self.shortName(name).split(whereSeparator: { !$0.isLetter }).last.map(String.init) ?? ""
        return last.count >= 3 ? nutrientNames[last] : nil
    }

    /// Samme vare i andre størrelser, fx lille, mellem og stor.
    public func sizes(of f: ReadyFood) -> [ReadyFood] { foods.filter { $0.name == f.name && $0.kind == f.kind } }
    /// Én linje pr. vare, uanset hvor mange størrelser den findes i.
    public func unique(_ list: [ReadyFood]) -> [ReadyFood] {
        var seen = Set<String>()
        return list.filter { seen.insert($0.kind + "|" + $0.name).inserted }
    }
    /// Naturlige enheder for en råvare: stykmål først, derefter husholdningsmål.
    public func units(for i: Ingredient) -> [FoodUnit] {
        var out: [FoodUnit] = []
        if let g = i.pieceGrams, let n = i.pieceName { out.append(FoodUnit(name: n, grams: g)) }
        return out + (units[i.id] ?? []).filter { u in !out.contains { $0.name == u.name } }
    }

    /// Programmet, der passer til antal træningsdage.
    public func program(days: Int) -> [WorkoutTemplate] {
        let name = days <= 3 ? "Hele kroppen" : days == 4 ? "Over- og underkrop" : "Pres, træk, ben"
        return program(named: name)
    }
    public func program(named name: String) -> [WorkoutTemplate] { templates.filter { $0.program == name } }
    /// Alle programmer i den rækkefølge, de står i filen.
    public var programNames: [String] {
        templates.reduce(into: []) { if !$0.contains($1.program) { $0.append($1.program) } }
    }
}

public extension Recipe {
    /// Ingredienserne han faktisk skal bruge. nil, hvis retten ikke passer til ham.
    func items(for p: Profile, _ c: Catalog = .shared) -> [RecipeItem]? {
        var kept: [RecipeItem] = []
        for i in items {
            let ing = c.ingredient(i.ingredientID)
            // En allergen afviser hele retten, også når råvaren kan udelades: den kan stå i navn og trin.
            if !ing.allergens.isDisjoint(with: p.allergens) { return nil }
            let no = p.disliked.contains(ing.id) || (!ing.group.isEmpty && p.disliked.contains("gruppe:" + ing.group))
            if !no { kept.append(i) } else if !i.optional { return nil }
        }
        return kept
    }
    /// Uden kød, fisk, skaldyr og æg. Mælk og ost er med.
    func isVegetarian(for p: Profile, _ c: Catalog = .shared) -> Bool {
        guard let kept = items(for: p, c) else { return false }
        return kept.allSatisfy { c.ingredient($0.ingredientID).isVegetarian }
    }
    /// Indeholder retten noget, han særligt godt kan lide?
    func isFavourite(for p: Profile, _ c: Catalog = .shared) -> Bool {
        guard let liked = p.liked, !liked.isEmpty else { return false }
        return (items(for: p, c) ?? []).contains { i in
            let ing = c.ingredient(i.ingredientID)
            return liked.contains(ing.id) || (!ing.group.isEmpty && liked.contains("gruppe:" + ing.group))
        }
    }
    /// Har retten næring til håret? Ja, hvis den har mindst to råvarer fra `Catalog.hairFriendly` i en rigtig mængde,
    /// eller hvis en af dem er rettens største proteinkilde. Med en profil tælles kun det, han faktisk spiser.
    func isHairFriendly(_ c: Catalog = .shared, for p: Profile? = nil) -> Bool {
        let used = p.map { items(for: $0, c) ?? [] } ?? items
        let count = used.filter { Catalog.hairFriendly.contains($0.ingredientID) && $0.grams >= (Catalog.hairSmall.contains($0.ingredientID) ? 10 : 40) }.count
        func protein(_ i: RecipeItem) -> Double { c.ingredient(i.ingredientID).per100.protein * i.grams }
        let main = used.max { protein($0) < protein($1) }
        return count >= 2 || main.map { Catalog.hairFriendly.contains($0.ingredientID) } == true
    }
    func macros(for p: Profile, scale: Double = 1, _ c: Catalog = .shared) -> Macros {
        (items(for: p, c) ?? items).reduce(Macros()) { $0 + c.ingredient($1.ingredientID).per100 * ($1.grams / 100 * scale) }
    }
}
