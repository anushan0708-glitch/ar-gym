import Foundation
import Testing
@testable import FormKit

let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Copenhagen")!; return c }()
func day(_ s: String) -> Date { let f = DateFormatter(); f.calendar = cal; f.timeZone = cal.timeZone; f.dateFormat = "yyyy-MM-dd HH"; return f.date(from: s + " 12")! }

@Suite struct CatalogTests {
    let c = try! Catalog()

    @Test func caloriesMatchMacros() {
        for i in c.ingredients where !["Krydderier"].contains(i.aisle) {
            let m = i.per100, calc = m.protein * 4 + m.carbs * 4 + m.fat * 9
            #expect(abs(calc - m.kcal) <= max(16, m.kcal * 0.14), "\(i.id): \(calc) mod \(m.kcal)")
        }
        for f in c.foods where f.chain != nil { // kædernes egne tal: fibre og afrunding giver lidt større udsving
            let calc = f.macros.protein * 4 + f.macros.carbs * 4 + f.macros.fat * 9
            #expect(abs(calc - f.macros.kcal) <= max(25, f.macros.kcal * 0.15), "\(f.name): \(calc) mod \(f.macros.kcal)")
            #expect(f.macros.kcal > 0 && f.macros.kcal < 2500)
        }
        for f in c.foods where f.chain == nil {
            let calc = f.macros.protein * 4 + f.macros.carbs * 4 + f.macros.fat * 9 + f.units * 12 * 7
            #expect(abs(calc - f.macros.kcal) <= max(18, f.macros.kcal * 0.12), "\(f.id): \(calc) mod \(f.macros.kcal)")
        }
    }
    @Test func fiber() throws {
        #expect(c.ingredient("havregryn").per100.fiber == 10 && c.ingredient("laks").per100.fiber == 0)
        #expect(c.foods.first { $0.id == "f_hindbaer" }?.macros.fiber == 3)
        for i in c.ingredients { #expect((0...60).contains(i.per100.fiber), "\(i.id)") }
        let sum = c.ingredient("havregryn").per100 * 0.5 + c.ingredient("blaabaer").per100
        #expect(sum.fiber == 7.5)
        #expect(c.recipe("skyr_baer")!.macros(for: Profile(), c).fiber > 5)
        // Linjer uden den nye kolonne kan stadig læses, men andre fejl fanges.
        #expect(try Catalog.fields("a|b", 3, optional: 1) == ["a", "b", ""])
        #expect(throws: CatalogError.self) { try Catalog.fields("a", 3, optional: 1) }
    }
    @Test func oldMacrosWithoutFiberDecode() throws {
        let old = try JSONDecoder().decode(Macros.self, from: Data(#"{"kcal":100,"protein":10,"carbs":5,"fat":2}"#.utf8))
        #expect(old == Macros(kcal: 100, protein: 10, carbs: 5, fat: 2) && old.fiber == 0)
        let new = Macros(kcal: 100, fiber: 4.2)
        #expect(try JSONDecoder().decode(Macros.self, from: JSONEncoder().encode(new)) == new)
    }
    @Test func nutrientInfo() {
        let berries = c.nutrients["blaabaer"]
        #expect(berries != nil && c.nutrients(id: "blaabaer", name: "noget andet") == berries)
        #expect(c.nutrients(name: "Blåbær") == berries && c.nutrients(name: "BLÅBÆR, frosne") == berries)
        #expect(c.nutrients(name: "Fersken eller nektarin") == c.nutrients["fersken"])
        #expect(c.nutrients(name: "Kogt æg") == c.nutrients["aeg"])
        #expect(c.nutrients(name: "Pizza, hel") == nil)
        for i in c.ingredients where ["Frugt", "Grønt"].contains(i.aisle) { #expect(c.nutrients[i.id] != nil, "\(i.id)") }
    }
    @Test func allergensAndGroupsAreKnown() {
        for i in c.ingredients { #expect(i.allergens.isSubset(of: Set(Catalog.allergenNames)), "\(i.id)") }
    }
    @Test func recipesAreReasonable() {
        let p = Profile()
        for r in c.recipes {
            let m = r.macros(for: p, c)
            let range: ClosedRange<Double> = r.slots == [.snack] ? 120...300 : r.slots.contains(.snack) ? 180...320 : r.slots.contains(.breakfast) ? 340...620 : 430...700
            #expect(range.contains(m.kcal), "\(r.id): \(m.kcal) kcal, \(m.protein) g")
            #expect(m.protein / m.kcal > (r.slots.contains(.snack) ? 0.045 : 0.058), "\(r.id): \(m.kcal) kcal, \(m.protein) g")
        }
        for k in Cuisine.allCases { for s in MealSlot.allCases {
            #expect(c.recipes.filter { $0.cuisine == k && $0.slots.contains(s) }.count >= 3, "\(k) \(s)")
        } }
    }
    @Test func programs() {
        #expect(c.exercises.allSatisfy { Catalog.muscles.contains($0.muscle) } && c.ingredients.allSatisfy { Catalog.aisles.contains($0.aisle) })
        #expect(c.program(days: 3).count == 3); #expect(c.program(days: 4).count == 4); #expect(c.program(days: 5).count == 3)
    }
}

@Suite struct ARGymTests {
    let c = Catalog.shared
    func log(_ id: String, _ kg: Double, _ reps: Int, _ n: Int) -> [Workout] {
        (0..<n).map { k in Workout(name: "Styrke A", start: day("2027-01-0\(k + 4)"), exercises: [ExerciseLog(exerciseID: id, sets: (0..<3).map { _ in SetLog(weight: kg, reps: reps, done: true) })]) }
    }

    @Test func januaryProgram() {
        let p = c.program(named: Training.defaultProgram)
        #expect(p.map(\.name) == ["Styrke A", "Styrke B", "Løb", "Styrke C"])
        let ids = Set(p.flatMap(\.items).map(\.exerciseID))
        #expect(ids.isDisjoint(with: ["flyes", "militaer", "squat", "goblet", "lunges", "dips", "rdl", "doedloeft"]))
        for i in p.flatMap(\.items) where ["Skuldre", "Bryst"].contains(c.exercises.first { $0.id == i.exerciseID }!.muscle) {
            #expect(i.cautious && i.low >= 12, "\(i.exerciseID)")
        }
        for i in p.flatMap(\.items) where ["hack_squat", "benpres"].contains(i.exerciseID) { #expect(i.cautious) }
        #expect(c.program(named: Training.mobilityProgram).count == 1)
        #expect(Training.nextTemplate(p, workouts: log("hack_squat", 40, 12, 1))?.name == "Styrke B")
    }
    @Test func cautiousWaitsAndTakesSmallSteps() {
        let i = TemplateItem(exerciseID: "hack_squat", sets: 3, low: 10, high: 12, cautious: true)
        let three = Training.nextSets(i, kind: .weight, workouts: log(i.exerciseID, 40, 12, 3))
        #expect(!three.progressed && three.sets.allSatisfy { $0.weight == 40 && $0.reps == 12 })
        let four = Training.nextSets(i, kind: .weight, workouts: log(i.exerciseID, 40, 12, 4))
        #expect(four.progressed && four.sets.allSatisfy { $0.weight == 41 && $0.reps == 10 })
        #expect(!Training.nextSets(i, kind: .weight, workouts: log(i.exerciseID, 40, 11, 4)).progressed)
    }
    @Test func presetFitsRecipes() {
        let p = Profile.standard
        #expect(p.birthYear == 1995 && p.heightCm == 180 && p.goal == .fatFirst && p.trainingDays == 4)
        #expect(p.disliked.union(p.liked ?? []).allSatisfy { id in c.ingredients.contains { $0.id == id } })
        for id in ["soed_kylling_fad", "soed_chili", "soed_kyllingefrikadeller", "soed_kyllingesalat"] {
            let r = c.recipe(id)!
            #expect(r.isFavourite(for: p) && r.keepsDays >= 2 && r.macros(for: p).protein > 40)
        }
        let t = Energy.targets(Measurement(weight: 75, fatPercent: 20), p, year: 2027)
        var pl = Planner(profile: p, targets: t); pl.calendar = cal
        for seed in 1...10 as ClosedRange<UInt64> {
            let meals = pl.week(from: day("2027-01-04"), mealPrep: true, seed: seed)
            #expect(meals.count == 28 && !Planner.shopping(meals, profile: p).contains { $0.id == "broccoli" })
        }
    }
    @Test func carriesAreLoggedAsLengths() {
        let p = c.program(named: Training.defaultProgram)
        for (name, id) in [("Styrke B", "farmers_walk"), ("Styrke C", "slaedeskub")] {
            let e = c.exercises.first { $0.id == id }!, i = p.first { $0.name == name }!.items.first { $0.exerciseID == id }!
            #expect(e.kind == .weight && e.isDistance && e.repUnit == "længder" && e.cue.contains("20 m") && i.cautious && c.videos[id] != nil)
            #expect(Training.freeSets(id, kind: e.kind, workouts: []).allSatisfy { $0.reps == 2 })
        }
        for (id, s) in [("hack_squat", 120), ("roning_kabel", 90), ("farmers_walk", 90), ("sideplanke", 60), ("kat_ko", 0), ("loeb_ude", 0)] {
            #expect(c.exercises.first { $0.id == id }!.restSeconds == s, "\(id)")
        }
    }
    @Test func newProfileFieldsAreOptional() throws {
        #expect(Profile.standard.drinksAlcohol == false && Profile.standard.hairFocus == false)
        var j = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Profile.standard)) as! [String: Any]
        j["drinksAlcohol"] = nil; j["hairFocus"] = nil
        let old = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: j))
        #expect(old.drinksAlcohol == nil && old.hairFocus == nil && old.name == "")
    }
    @Test func drinksExist() {
        #expect(c.units(for: c.ingredient("skummetmaelk")).map(\.name) == ["glas", "dl"])
        #expect(c.foods.contains { $0.name == "Skummetmælk" && $0.portion.contains("glas") } && c.foods.contains { $0.name == "Vand" && $0.macros.kcal == 0 })
    }
    @Test func hairFriendlyRecipes() {
        #expect(Catalog.hairFriendly.allSatisfy { id in c.ingredients.contains { $0.id == id } } && Catalog.hairSmall.isSubset(of: Catalog.hairFriendly))
        let new = ["laks_soed_spinat", "linse_spinat_aeg", "koedsovs_linser", "boennesalat_laks", "spinatomelet", "skyr_kerner"].map { c.recipe($0)! }
        for r in new { #expect(r.isHairFriendly(c) && r.items(for: .standard) != nil && r.macros(for: .standard).protein > 35, "\(r.id)") }
        #expect(new.filter { $0.keepsDays >= 2 }.count >= 3)
        // En smule æg og havregryn i en fars tæller ikke.
        for id in ["frikadeller_kartofler", "soed_kylling_fad", "skyr_banan"] { #expect(!c.recipe(id)!.isHairFriendly(c), "\(id)") }
        // Med profilen tæller en fravalgt råvare ikke med.
        var p = Profile(); #expect(c.recipe("skyr_baer")!.isHairFriendly(c, for: p))
        p.disliked = ["mandler"]; #expect(!c.recipe("skyr_baer")!.isHairFriendly(c, for: p))
    }
    @Test func hairFocusTiltsPlanAndKeepsVariety() {
        func run(_ on: Bool?) -> (hair: Int, distinct: Int) {
            var p = Profile.standard; p.hairFocus = on
            var pl = Planner(profile: p, targets: Energy.targets(Measurement(weight: 75, fatPercent: 20), p, year: 2027)); pl.calendar = cal
            return (1...20 as ClosedRange<UInt64>).reduce(into: (0, 0)) { sum, seed in
                let ids = pl.week(from: day("2027-01-04"), mealPrep: true, seed: seed).map(\.recipeID)
                sum.0 += ids.filter { c.recipe($0)!.isHairFriendly(c) }.count; sum.1 += Set(ids).count
            }
        }
        let on = run(true), off = run(false), unset = run(nil)
        #expect(on.hair > off.hair && unset == on, "til \(on), fra \(off)")
        #expect(on.distinct >= 20 * 12, "\(on)")
        print("Hårvenlige måltider pr. uge: til \(on), fra \(off), over 20 uger. Retter: \(c.recipes.filter { $0.isHairFriendly(c) }.count) af \(c.recipes.count)")
    }
    @Test func coachWeightsWinUntilLoggedAgain() {
        let item = TemplateItem(exerciseID: "face_pull", sets: 3, low: 12, high: 15, cautious: true)
        func log(_ d: String, _ kg: Double) -> Workout {
            Workout(name: "Styrke A", start: day(d), exercises: [ExerciseLog(exerciseID: "face_pull", sets: [SetLog(weight: kg, reps: 12, done: true)])])
        }
        let coach = [Training.CoachWeight(exerciseID: "face_pull", from: day("2026-12-31"), weight: 16, reps: 15)]
        let before = Training.nextSets(item, kind: .weight, workouts: [log("2026-12-30", 32)], coach: coach).sets
        #expect(before.count == 3 && before.allSatisfy { $0.weight == 16 && $0.reps == 15 })
        let after = Training.nextSets(item, kind: .weight, workouts: [log("2026-12-30", 32), log("2027-01-04", 17)], coach: coach).sets
        #expect(after.allSatisfy { $0.weight == 17 })
    }
    @Test func warmupSetComesFirstAndDoesNotCount() {
        let item = Catalog.shared.templates.first { $0.id == "styrke_a" }!.items.first { $0.exerciseID == "hack_squat" }!
        #expect(item.warmup && item.sets == 3)
        func log(_ d: String, _ sets: [SetLog]) -> Workout { Workout(name: "Styrke A", start: day(d), exercises: [ExerciseLog(exerciseID: "hack_squat", sets: sets)]) }
        let first = log("2026-12-30", [SetLog(weight: 0, reps: 10, done: true)] + (0..<3).map { _ in SetLog(weight: 10, reps: 10, done: true) })
        // Coachens 20 kg gælder første gang efter den 30.12.
        let coach = [Training.CoachWeight(exerciseID: "hack_squat", from: day("2026-12-31"), weight: 20, reps: 10)]
        #expect(Training.nextSets(item, kind: .weight, workouts: [first], coach: coach).sets.map(\.weight) == [0, 20, 20, 20])
        let second = log("2027-01-04", [SetLog(weight: 0, reps: 10, done: true)] + (0..<3).map { _ in SetLog(weight: 20, reps: 11, done: true) })
        let next = Training.nextSets(item, kind: .weight, workouts: [first, second], coach: coach).sets
        #expect(next.map(\.weight) == [0, 20, 20, 20] && next.map(\.reps) == [10, 11, 11, 11])
    }
    @Test func scannedFoodsGetUsualUnits() {
        #expect(FoodGuess.units(for: "Jakobsen Mørk Pålægschokolade 73%") == [FoodUnit(name: "skive", grams: 5)])
        #expect(FoodGuess.units(for: "Kærgården Original") == [FoodUnit(name: "tyndt lag", grams: 7)])
        #expect(FoodGuess.units(for: "Toast med frost").isEmpty)
    }
    @Test func weekSummary() {
        var d = AppData(); d.profile = .standard; d.profile.name = "Navn"
        let now = day("2027-01-18")
        #expect(WeekSummary.text(data: d, now: now, stepsPerDay: nil, sleepHours: nil, calendar: cal).contains("Vægt: ingen målinger"))
        d.measurements = [Measurement(date: day("2027-01-04"), weight: 75, fatPercent: 22, waistCm: 90),
                          Measurement(date: day("2027-01-11"), weight: 74.6, fatPercent: 21.8),
                          Measurement(date: day("2027-01-18"), weight: 74, fatPercent: 21.5, waistCm: 88.5)]
        d.entries = [FoodEntry(date: day("2027-01-10"), slot: .lunch, name: "for gammel", macros: Macros(kcal: 9000, protein: 900)),
                     FoodEntry(date: day("2027-01-13"), slot: .lunch, name: "x", macros: Macros(kcal: 1800, protein: 140)),
                     FoodEntry(date: day("2027-01-14"), slot: .lunch, name: "x", macros: Macros(kcal: 2000, protein: 150)),
                     FoodEntry(date: now, slot: .breakfast, name: "x", macros: Macros(kcal: 300, protein: 20))]
        var run = Workout(name: "Løb", start: day("2027-01-15"), exercises: [ExerciseLog(exerciseID: "loeb_ude", sets: [SetLog(reps: 32, done: true)])]); run.end = run.start
        var a = Workout(name: "Styrke A", start: day("2027-01-13"), exercises: [
            ExerciseLog(exerciseID: "hack_squat", sets: [SetLog(weight: 20, reps: 10, done: true), SetLog(weight: 22.5, reps: 8, done: true), SetLog(weight: 25, reps: 8)]),
            ExerciseLog(exerciseID: "face_pull", sets: [SetLog(weight: 9, reps: 12)])])
        a.end = a.start.addingTimeInterval(45 * 60); a.note = " Knæet var fint "
        d.workouts = [a, run, Workout(name: "Styrke B", start: day("2027-01-02"))]
        let s = WeekSummary.text(data: d, now: now, stepsPerDay: 10234, sleepHours: 7.25, calendar: cal)
        for line in ["Uge: 12.01.2027 - 18.01.2027",
                     "Vægt: 74,0 kg (18.01.2027), -0,6 kg på 7 dage, -1,0 kg siden 04.01.2027",
                     "Talje: 88,5 cm (18.01.2027), -1,5 cm siden 04.01.2027",
                     "Mad: 1900 kcal og 145 g protein i snit pr. dag (2 dage logget)",
                     "Træninger: 2 (Styrke A, Løb)", "Løb: 1 tur, 32 minutter", "Skridt: 10234 pr. dag", "Søvn: 7,3 timer pr. nat",
                     "13.01.2027 Styrke A, 45 min\n- Hack squat: 20 kg x 10, 22,5 kg x 8\nNote: Knæet var fint",
                     "15.01.2027 Løb\n- "] {
            #expect(s.contains(line), "\(line) mangler i:\n\(s)")
        }
        #expect(!s.contains("Navn") && !s.contains("Face pull") && !s.contains("Styrke B"))
    }
}

@Suite struct EnergyTests {
    // 80 kg, 20 % fedt: 64 kg fedtfri masse, hvile 370 + 21,6 x 64 = 1752,4
    let m = Measurement(weight: 80, fatPercent: 20)
    var p: Profile { var p = Profile(); p.birthYear = 1998; p.heightCm = 180; p.trainingDays = 4; return p }

    @Test func handCalculated() {
        let t = Energy.targets(m, p, year: 2026)
        #expect(abs(t.restingKcal - 1752.4) < 0.01)
        #expect(abs(t.expenditure - 1752.4 * 1.4) < 0.01)     // 2453
        #expect(t.kcal == 2160)                                // x 0,88 = 2159
        #expect(t.protein == 160)
        #expect(abs(t.protein * 4 + t.carbs * 4 + t.fat * 9 - t.kcal) < 8)
    }
    @Test func stepsReplaceJobGuess() {
        #expect(Energy.stepFactor(2000) == 1.2 && abs(Energy.stepFactor(20000) - 1.55) < 0.0001 && abs(Energy.stepFactor(8000) - 1.375) < 0.0001)
        var q = p; q.stepsPerDay = 8000
        #expect(abs(Energy.targets(m, q, year: 2026).expenditure - 1752.4 * 1.575) < 0.01)
        q.useSteps = false
        #expect(abs(Energy.targets(m, q, year: 2026).expenditure - 1752.4 * 1.4) < 0.01)
    }
    @Test func mifflinWithoutFat() {
        // 10*80 + 6,25*180 - 5*28 + 5 = 1790
        #expect(Energy.resting(Measurement(weight: 80), p, year: 2026) == 1790)
    }
    @Test func safety() {
        var young = p; young.birthYear = 2010
        let y = Energy.targets(m, young, year: 2026)
        #expect(y.safetyNote != nil && y.kcal >= y.expenditure - 10)
        let thin = Energy.targets(Measurement(weight: 55, fatPercent: 12), p, year: 2026)
        #expect(thin.safetyNote != nil && thin.kcal >= thin.expenditure - 10)
        var hard = p; hard.trainingDays = 0; hard.goal = .fatFirst; hard.expenditureOffset = -400
        #expect(Energy.targets(m, hard, year: 2026).kcal >= 1750)
    }
    @Test func cheatDayKeepsWeek() {
        let t = Energy.targets(m, p, year: 2026)
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: day("2026-12-28"))! }
        let sum = days.map { Energy.dayKcal(t, p, on: $0, calendar: cal) }.reduce(0, +)
        #expect(abs(sum - t.kcal * 7) < 0.01)
        #expect(Energy.dayKcal(t, p, on: day("2027-01-02"), calendar: cal) == t.kcal + 600) // lørdag
    }
    @Test func adjustmentNeedsDataAndFindsTruth() {
        var d = AppData(); d.profile = p
        let now = day("2026-12-29")
        #expect(Energy.adjustment(d, now: now, calendar: cal) == nil)
        for k in 0...4 { // 0,7 kg tab på 28 dage = 192,5 kcal/dag
            let back = 28 - 7 * k
            d.measurements.append(Measurement(date: cal.date(byAdding: .day, value: -back, to: now)!, weight: 80.7 - 0.175 * Double(k), fatPercent: 20))
        }
        #expect(Energy.adjustment(d, now: now, calendar: cal) == nil) // ingen mad logget
        for k in 1...28 { d.entries.append(FoodEntry(date: cal.date(byAdding: .day, value: -k, to: now)!, slot: .dinner, name: "x", macros: Macros(kcal: 2100))) }
        let a = Energy.adjustment(d, now: now, calendar: cal)
        #expect(a != nil && abs(a!.observed - 2292) < 12, "\(String(describing: a))")
    }
    @Test func sixpack() {
        let t = Energy.targets(m, p, year: 2026)
        let s = Energy.sixpack(m, p, t)!
        #expect(abs(s.targetWeight - 72.727) < 0.01)
        #expect(s.weeks == 27) // 7,27 kg x 7700 / 293 kcal om dagen
        var bulk = p; bulk.goal = .muscleFirst
        #expect(Energy.sixpack(m, bulk, Energy.targets(m, bulk, year: 2026))?.weeks == nil)
        #expect(Energy.sixpack(Measurement(weight: 80, fatPercent: 11), p, t) == nil)
    }
    @Test func fatPercentCarriesForward() {
        var d = AppData()
        d.measurements = [Measurement(date: day("2026-12-01"), weight: 84, fatPercent: 30), Measurement(date: day("2026-12-20"), weight: 83)]
        #expect(d.energyBasis?.fatPercent == 30 && d.energyBasis?.weight == 83)
    }
    @Test func scannedAlcohol() {
        // 330 ml x 4,6 % x 0,789 / 12 = 1,0 genstand
        #expect(abs(CustomFood(name: "Øl", per100: Macros(kcal: 42), alcoholPercent: 4.6).units(grams: 330) - 0.998) < 0.01)
    }
}

@Suite struct PlannerTests {
    func plan(_ change: (inout Profile) -> Void = { _ in }, weight: Double = 80, fat: Double = 20, seed: UInt64 = 1, prep: Bool = true) -> (Planner, [PlannedMeal]) {
        var p = Profile(); p.heightCm = 180; change(&p)
        var pl = Planner(profile: p, targets: Energy.targets(Measurement(weight: weight, fatPercent: fat), p, year: 2026)); pl.calendar = cal
        return (pl, pl.week(from: day("2026-12-28"), mealPrep: prep, seed: seed))
    }
    @Test(arguments: [(60.0, 12.0), (80, 20), (105, 30)]) func hitsTargets(w: Double, f: Double) {
        for seed in 1...8 as ClosedRange<UInt64> {
            let (pl, meals) = plan(weight: w, fat: f, seed: seed)
            #expect(meals.count == 28)
            for (d, ms) in Dictionary(grouping: meals, by: \.day) {
                let sum = ms.reduce(Macros()) { $0 + Catalog.shared.recipe($1.recipeID)!.macros(for: pl.profile, scale: $1.scale) }
                let goal = min(Energy.dayKcal(pl.targets, pl.profile, on: d, calendar: cal), pl.targets.kcal)
                #expect(abs(sum.kcal - goal) < goal * 0.08, "\(w) kg: \(sum.kcal) mod \(goal)")
                #expect(sum.protein >= pl.targets.protein * 0.88, "\(w) kg: \(sum.protein) mod \(pl.targets.protein)")
            }
        }
    }
    @Test func respectsDislikesAndAllergens() {
        let (_, meals) = plan { $0.disliked = ["gruppe:fish", "gruppe:pork", "koriander", "champignon"]; $0.allergens = ["æg", "nødder"] }
        #expect(meals.count == 28)
        var p = Profile(); p.disliked = ["gruppe:fish", "gruppe:pork", "koriander", "champignon"]; p.allergens = ["æg", "nødder"]
        for l in Planner.shopping(meals, profile: p) {
            #expect(!["fish", "pork"].contains(l.ingredient.group) && l.id != "koriander" && l.id != "champignon")
            #expect(l.ingredient.allergens.isDisjoint(with: ["æg", "nødder"]))
        }
    }
    @Test func impossibleWishesDoNotCrash() {
        let (_, meals) = plan { $0.disliked = Set(Catalog.shared.ingredients.map(\.id)) }
        #expect(meals.isEmpty)
    }
    @Test func shoppingSums() {
        let d = day("2026-12-28")
        let l = Planner.shopping([PlannedMeal(day: d, slot: .snack, recipeID: "skyr_banan", scale: 1), PlannedMeal(day: d, slot: .snack, recipeID: "skyr_banan", scale: 1.5)], profile: Profile())
        #expect(l.first { $0.id == "skyr" }?.grams == 550)
    }
    @Test func mealPrepRepeatsLunch() {
        let (_, meals) = plan()
        let lunches = meals.filter { $0.slot == .lunch }.sorted { $0.day < $1.day }.map(\.recipeID)
        #expect(Set(lunches).count <= 4 && lunches[0] == lunches[1])
        for seed in 1...40 as ClosedRange<UInt64> { // aldrig længere i træk, end retten kan holde sig
            let ls = plan(seed: seed).1.filter { $0.slot == .lunch }.sorted { $0.day < $1.day }.map(\.recipeID)
            var run = 1
            for i in 1..<ls.count {
                run = ls[i] == ls[i - 1] ? run + 1 : 1
                #expect(run <= min(3, Catalog.shared.recipe(ls[i])!.keepsDays), "\(ls)")
            }
        }
    }
    @Test func mealPrepRepeatsDinnerButNotLunch() {
        for seed in 1...40 as ClosedRange<UInt64> {
            let meals = plan(seed: seed).1.sorted { $0.day < $1.day }
            let ds = meals.filter { $0.slot == .dinner }.map(\.recipeID), ls = meals.filter { $0.slot == .lunch }.map(\.recipeID)
            #expect(ds[0] == ds[1] && Set(ds).count <= 4, "\(ds)")
            #expect(zip(ds, ls).allSatisfy { $0 != $1 }, "\(ds) \(ls)")
            var run = 1
            for i in 1..<ds.count {
                run = ds[i] == ds[i - 1] ? run + 1 : 1
                #expect(run <= min(3, Catalog.shared.recipe(ds[i])!.keepsDays), "\(ds)")
            }
        }
    }
    @Test func allergenRejectsEvenOptional() {
        var p = Profile(); p.allergens = ["nødder"]
        #expect(Catalog.shared.recipe("skyr_baer")!.items(for: p) == nil)
        p.allergens = []; p.disliked = ["mandler"]
        #expect(Catalog.shared.recipe("skyr_baer")!.items(for: p)?.contains { $0.ingredientID == "mandler" } == false)
    }
}

@Suite struct TrainingTests {
    let item = TemplateItem(exerciseID: "baenkpres", sets: 3, low: 6, high: 10)
    func w(_ reps: [Int]) -> Workout { Workout(name: "Pres", start: day("2026-12-20"), exercises: [ExerciseLog(exerciseID: "baenkpres", sets: reps.map { SetLog(weight: 60, reps: $0, done: true) })]) }
    @Test func progression() {
        let up = Training.nextSets(item, kind: .weight, workouts: [w([10, 10, 10])])
        #expect(up.progressed && up.sets.allSatisfy { $0.weight == 62.5 && $0.reps == 6 && !$0.done })
        let same = Training.nextSets(item, kind: .weight, workouts: [w([10, 9, 8])])
        #expect(!same.progressed && same.sets.map(\.reps) == [10, 9, 8] && same.sets[0].weight == 60)
        #expect(Training.nextSets(item, kind: .weight, workouts: []).sets.count == 3)
    }
    @Test func rotation() {
        let prog = Catalog.shared.program(days: 5)
        #expect(Training.nextTemplate(prog, workouts: [])?.name == "Pres")
        #expect(Training.nextTemplate(prog, workouts: [w([5])])?.name == "Træk")
    }
}

@Suite struct GroupedSetsTests {
    @Test func groupsOnlyConsecutiveDoneSets() {
        func s(_ kg: Double, _ reps: Int, _ done: Bool = true) -> SetLog { SetLog(weight: kg, reps: reps, done: done) }
        let g = Training.grouped([s(65, 8), s(65, 8), s(65, 8, false), s(65, 7), s(65, 8)])
        #expect(g.map(\.count) == [2, 1, 1] && g.map(\.set.reps) == [8, 7, 8])
        #expect(Training.grouped([]).isEmpty)
    }
}

@Suite struct StorageTests {
    @Test func roundTripAndRecovery() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let s = Storage(folder: dir)
        guard case .fresh = s.load() else { Issue.record("skulle være tom"); return }
        var a = AppData(); a.profile.name = "Test"; a.measurements = [Measurement(weight: 80)]
        try s.save(a); a.profile.name = "Ny"; try s.save(a)
        guard case .ok(let b) = s.load() else { Issue.record("skulle læse"); return }
        #expect(b.profile.name == "Ny" && b.measurements.count == 1)
        try Data("ødelagt".utf8).write(to: s.file)
        guard case .recovered(let c) = s.load() else { Issue.record("skulle gendanne"); return }
        #expect(c.profile.name == "Test")
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).contains { $0.hasPrefix("argym-ulaeselig") })
    }
    @Test func openFoodFacts() throws {
        let j = #"{"status":1,"product":{"product_name":"Skyr","brands":"Arla,X","serving_quantity":"150","nutriments":{"energy-kcal_100g":62,"proteins_100g":11,"carbohydrates_100g":"4","fat_100g":0.2}}}"#
        let f = try FoodLookup.parse(Data(j.utf8), barcode: "57")
        #expect(f.name == "Arla Skyr" && f.per100.protein == 11 && f.per100.carbs == 4 && f.portionGrams == 150)
        #expect(throws: FoodLookup.Failure.self) { try FoodLookup.parse(Data(#"{"status":0}"#.utf8), barcode: "1") }
    }

    @Test func vegetarianRecipesHaveNoMeatFishOrEgg() {
        let c = Catalog.shared, p = Profile()
        let veg = c.recipes.filter { $0.isVegetarian(for: p, c) }
        #expect(!veg.isEmpty)
        #expect(c.recipe("skyr_baer")?.isVegetarian(for: p, c) == true)
        #expect(c.recipe("laks_ovn")?.isVegetarian(for: p, c) == false)
        #expect(c.recipe("rugbroed_aeg_hytteost")?.isVegetarian(for: p, c) == false)
        for slot in MealSlot.allCases { #expect(veg.contains { $0.slots.contains(slot) }) }
    }
}
