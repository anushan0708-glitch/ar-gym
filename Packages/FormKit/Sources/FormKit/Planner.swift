import Foundation

public struct ShoppingLine: Identifiable, Hashable, Sendable {
    public var ingredient: Ingredient
    public var grams: Double
    public var id: String { ingredient.id }
}

public struct Planner: Sendable {
    public let catalog: Catalog
    public let profile: Profile
    public let targets: Targets
    public var calendar = Calendar.current
    public init(profile: Profile, targets: Targets, catalog: Catalog = .shared) {
        self.profile = profile; self.targets = targets; self.catalog = catalog
    }

    public static let scaleRange = 0.6...1.8

    /// Fradrag i pointtallet for retter med næring til håret. Lidt under favoritternes 14 og prisen for at gentage
    /// en morgenmad (12), så ønsket alene ikke giver den samme ret igen og igen.
    static let hairBonus = 10.0

    public func candidates(_ slot: MealSlot) -> [Recipe] {
        catalog.recipes.filter { $0.slots.contains(slot) && profile.cuisines.contains($0.cuisine) && $0.items(for: profile, catalog) != nil }
    }

    public func scale(_ r: Recipe, kcal: Double) -> Double {
        let s = kcal / max(1, r.macros(for: profile, catalog).kcal)
        return min(Self.scaleRange.upperBound, max(Self.scaleRange.lowerBound, (s * 20).rounded() / 20))
    }

    /// Lægger en plan. Med meal prep laves samme frokost og samme aftensmad til flere dage i træk,
    /// så længe retten kan holde sig. Frokost og aftensmad er aldrig den samme ret på samme dag.
    public func week(from start: Date, days: Int = 7, mealPrep: Bool, seed: UInt64) -> [PlannedMeal] {
        var rng = SeededRNG(seed: seed)
        let pools = Dictionary(uniqueKeysWithValues: MealSlot.allCases.map { ($0, candidates($0)) })
        let hair = profile.hairFocus == false ? [] : Set(pools.values.joined().filter { $0.isHairFriendly(catalog, for: profile) }.map(\.id))
        var plan: [PlannedMeal] = [], used: [String: Int] = [:]
        var batches: [MealSlot: (recipe: Recipe, left: Int)] = [:]
        func running(_ s: MealSlot) -> Recipe? { batches[s].flatMap { $0.left > 0 ? $0.recipe : nil } }
        for d in 0..<days {
            let day = calendar.date(byAdding: .day, value: d, to: calendar.startOfDay(for: start))!.addingTimeInterval(12 * 3600) // middag, så dagen holder på rejser
            let goal = Energy.dayKcal(targets, profile, on: day, calendar: calendar)
            // Et cheat meal planlægges ikke som en ret; pladsen holdes fri.
            let food = min(goal, targets.kcal)
            var best: (score: Double, meals: [(MealSlot, Recipe, Double)])?
            for _ in 0..<250 {
                var meals: [(MealSlot, Recipe, Double)] = []
                var score = 0.0
                for slot in MealSlot.allCases {
                    var pick = pools[slot]!.randomElement(using: &rng)
                    let prepped = mealPrep && (slot == .lunch || slot == .dinner)
                    if prepped {
                        if let r = running(slot) { pick = r } else {
                            // Ikke samme ret som sidst, og ikke den, der spises til dagens andet hovedmåltid.
                            let lunch = slot == .dinner ? meals.first { $0.0 == .lunch }?.1.id : running(.dinner)?.id
                            let free = pools[slot]!.filter { $0.id != lunch }
                            let keeps = free.filter { $0.keepsDays >= 2 && $0.id != batches[slot]?.recipe.id }
                            let quick = slot == .lunch ? keeps.filter { $0.minutes <= 30 } : keeps
                            pick = quick.randomElement(using: &rng) ?? keeps.randomElement(using: &rng) ?? free.randomElement(using: &rng) ?? pick
                        }
                    }
                    guard let r = pick else { continue }
                    if meals.contains(where: { $0.1.id == r.id }) { score += 400 }
                    let repeated = Double(used[r.id] ?? 0)
                    let inBatch = prepped && running(slot) != nil
                    if !inBatch { score += repeated * (slot == .snack || slot == .breakfast ? 12 : 40) }
                    if r.isFavourite(for: profile, catalog) { score -= 14 }
                    if hair.contains(r.id) { score -= Self.hairBonus }
                    // Frokost skal være nem: lang tilberedning tæller imod, undtagen rester fra meal prep.
                    if slot == .lunch, !inBatch { score += Double(max(0, r.minutes - 20)) * 1.5 }
                    meals.append((slot, r, scale(r, kcal: food * slot.share)))
                }
                let sum = meals.reduce(Macros()) { $0 + $1.1.macros(for: profile, scale: $1.2, catalog) }
                score += abs(sum.kcal - food) * 0.3 + max(0, targets.protein - sum.protein) * 3
                score += max(0, sum.fat - targets.fat * 1.25)
                if best == nil || score < best!.score { best = (score, meals) }
            }
            for (slot, r, s) in best?.meals ?? [] {
                plan.append(PlannedMeal(day: day, slot: slot, recipeID: r.id, scale: s))
                used[r.id, default: 0] += 1
                if mealPrep, slot == .lunch || slot == .dinner {
                    if let b = batches[slot], b.left > 0 { batches[slot] = (b.recipe, b.left - 1) }
                    else { batches[slot] = (r, min(3, max(1, r.keepsDays)) - 1) }
                }
            }
        }
        return plan
    }

    /// Andre retter til samme måltid, bedste match først.
    public func alternatives(to meal: PlannedMeal) -> [Recipe] {
        let kcal = min(Energy.dayKcal(targets, profile, on: meal.day, calendar: calendar), targets.kcal) * meal.slot.share
        func density(_ r: Recipe) -> Double { let m = r.macros(for: profile, catalog); return m.protein / max(1, m.kcal) }
        _ = kcal
        return candidates(meal.slot).filter { $0.id != meal.recipeID }.sorted { density($0) > density($1) }
    }

    public func swapped(_ meal: PlannedMeal, to r: Recipe) -> PlannedMeal {
        let kcal = min(Energy.dayKcal(targets, profile, on: meal.day, calendar: calendar), targets.kcal) * meal.slot.share
        var m = meal
        m.recipeID = r.id; m.scale = scale(r, kcal: kcal)
        return m
    }

    public static func shopping(_ meals: [PlannedMeal], profile: Profile, catalog: Catalog = .shared) -> [ShoppingLine] {
        var sum: [String: Double] = [:]
        for m in meals {
            guard let r = catalog.recipe(m.recipeID) else { continue }
            guard let items = r.items(for: profile, catalog) else { continue }
            for i in items { sum[i.ingredientID, default: 0] += i.grams * m.scale }
        }
        return sum.map { ShoppingLine(ingredient: catalog.ingredient($0.key), grams: $0.value) }
            .sorted { $0.ingredient.name.localizedCompare($1.ingredient.name) == .orderedAscending }
    }
}

public struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
