import SwiftUI
import FormKit

@MainActor @Observable final class Store {
    var data: AppData { didSet { scheduleSave() } }
    var notice: String?
    var today = Date.now
    let catalog = Catalog.shared
    let health = Health()
    @ObservationIgnored private let storage: Storage
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init() {
        let demo = ProcessInfo.processInfo.arguments.contains("-demo")
        let base = demo ? FileManager.default.temporaryDirectory.appending(path: "demo-\(UUID().uuidString)") : URL.applicationSupportDirectory
        storage = Storage(folder: base.appending(path: "ARGym"))
        switch storage.load() {
        case .fresh: data = AppData()
        case .ok(let d): data = d
        case .recovered(let d):
            data = d
            notice = "Den seneste gemte fil kunne ikke læses, så appen bruger den forrige. Det sidste, du skrev ind, kan mangle."
        case .damaged:
            data = AppData()
            notice = "Dine gemte data kunne ikke læses. Filen er gemt som en kopi, og appen starter forfra."
        }
        if demo { data = Demo.data() }
        let limit = Calendar.current.date(byAdding: .day, value: -14, to: .now)!
        if data.plan.contains(where: { $0.day < limit }) { data.plan.removeAll { $0.day < limit } }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.saveNow() }
        }
    }
    func saveNow() {
        saveTask?.cancel()
        do { try storage.save(data) } catch { notice = "Kunne ikke gemme: \(error.localizedDescription)" }
    }

    var targets: Targets? { data.energyBasis.map { Energy.targets($0, data.profile) } }
    func goal(on day: Date) -> Double { targets.map { Energy.dayKcal($0, data.profile, on: day) } ?? 0 }
    func isCheatDay(_ day: Date) -> Bool {
        data.profile.cheatExtra > 0 && data.profile.cheatWeekday == Calendar.current.component(.weekday, from: day)
    }
    func entries(on day: Date) -> [FoodEntry] { data.entries.filter { sameDay($0.date, day) }.sorted { $0.date < $1.date } }
    func eaten(on day: Date) -> Macros { entries(on: day).reduce(Macros()) { $0 + $1.macros } }
    func units(on day: Date) -> Double { entries(on: day).reduce(0) { $0 + $1.units } }
    /// Genstande i ugen (mandag til søndag), som dagen ligger i.
    func weekUnits(_ day: Date) -> Double {
        var c = Calendar.current; c.firstWeekday = 2
        guard let w = c.dateInterval(of: .weekOfYear, for: day) else { return 0 }
        return data.entries.filter { w.contains($0.date) }.reduce(0) { $0 + $1.units }
    }
    func stamp(for day: Date) -> Date {
        sameDay(day, .now) ? .now : Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
    }

    func exercise(_ id: String) -> Exercise {
        catalog.exercises.first { $0.id == id } ?? data.customExercises.first { $0.id == id }
            ?? Exercise(id: id, name: "Slettet øvelse", muscle: "", kind: .weight)
    }
    var allExercises: [Exercise] { catalog.exercises + data.customExercises }

    var planner: Planner? { targets.map { Planner(profile: data.profile, targets: $0) } }
    var fittingRecipes: [Recipe] {
        catalog.recipes.filter { data.profile.cuisines.contains($0.cuisine) && $0.items(for: data.profile) != nil }
    }
    func makePlan() {
        guard let p = planner else { return }
        let start = Calendar.current.startOfDay(for: .now)
        // Det, han allerede har spist i dag, bliver stående.
        let kept = data.plan.filter { $0.day < start || (sameDay($0.day, .now) && isLogged($0)) }
        let new = p.week(from: start, mealPrep: data.mealPrep, seed: .random(in: 0...UInt64.max))
            .filter { m in !kept.contains { sameDay($0.day, m.day) && $0.slot == m.slot } }
        data.plan = kept + new
        data.checkedItems = []
        for d in data.vegDays ?? [] where d >= start { applyVeg(d) }
    }
    func isVegDay(_ day: Date) -> Bool { (data.vegDays ?? []).contains { sameDay($0, day) } }
    /// Slår en vegetardag til eller fra. Til: dagens retter med kød, fisk eller æg skiftes ud.
    func setVegDay(_ day: Date, _ on: Bool) {
        var days = (data.vegDays ?? []).filter { !sameDay($0, day) && $0 >= Calendar.current.date(byAdding: .day, value: -1, to: .now)! }
        if on { days.append(Calendar.current.startOfDay(for: day)) }
        data.vegDays = days
        if on { applyVeg(day) }
    }
    private func applyVeg(_ day: Date) {
        guard let p = planner else { return }
        var plan = data.plan
        for i in plan.indices where sameDay(plan[i].day, day) && !isLogged(plan[i]) {
            let m = plan[i]
            if catalog.recipe(m.recipeID)?.isVegetarian(for: data.profile) == true { continue }
            let taken = Set(plan.filter { sameDay($0.day, day) }.map(\.recipeID))
            let alts = p.alternatives(to: m).filter { $0.isVegetarian(for: data.profile) }
            if let alt = alts.first(where: { !taken.contains($0.id) }) ?? alts.first { plan[i] = p.swapped(m, to: alt) }
        }
        if plan != data.plan { data.plan = plan; data.checkedItems = [] }
    }
    /// Efter ændringer i profil eller mål: skift retter, der ikke længere passer, og tilpas portionerne.
    func repairPlan() {
        guard let p = planner else { return }
        let start = Calendar.current.startOfDay(for: .now)
        var plan = data.plan
        for i in plan.indices where plan[i].day >= start && !isLogged(plan[i]) {
            let m = plan[i]
            if let r = catalog.recipe(m.recipeID), data.profile.cuisines.contains(r.cuisine), r.items(for: data.profile) != nil {
                plan[i] = p.swapped(m, to: r)
            } else {
                let alts = p.alternatives(to: m)
                let sameDayIDs = Set(plan.filter { sameDay($0.day, m.day) }.map(\.recipeID))
                if let alt = alts.first(where: { !sameDayIDs.contains($0.id) }) ?? alts.first { plan[i] = p.swapped(m, to: alt) }
                else { plan[i].recipeID = "" }
            }
        }
        plan.removeAll { $0.recipeID.isEmpty }
        if plan != data.plan { data.plan = plan }
    }
    func planned(on day: Date, _ slot: MealSlot) -> PlannedMeal? {
        data.plan.first { sameDay($0.day, day) && $0.slot == slot }
    }
    func isLogged(_ m: PlannedMeal) -> Bool { data.entries.contains { $0.plannedMealID == m.id } }
    func log(_ m: PlannedMeal) {
        guard let r = catalog.recipe(m.recipeID), !isLogged(m) else { return }
        data.entries.append(FoodEntry(date: stamp(for: m.day), slot: m.slot, name: r.name, amount: "1 portion",
                                      macros: r.macros(for: data.profile, scale: m.scale), plannedMealID: m.id))
    }

    func start(_ w: Workout) { data.activeWorkout = w }
    /// Gemmer træningen med de sæt, der er sat flueben ved, og returnerer den. Nil, hvis der ikke er nogen.
    func finishWorkout() -> Workout? {
        guard var w = data.activeWorkout else { return nil }
        for i in w.exercises.indices { w.exercises[i].sets.removeAll { !$0.done } }
        w.exercises.removeAll { $0.sets.isEmpty }
        guard !w.exercises.isEmpty else { return nil }
        w.end = .now
        data.workouts.append(w)
        data.activeWorkout = nil
        return w
    }

    /// Beder om adgang til Apple Health og henter data første gang.
    func connectHealth() async {
        guard await health.connect() else {
            notice = "Apple Health kunne ikke åbnes på denne enhed."
            return
        }
        data.profile.healthConnected = true
        await refreshHealth()
    }
    /// Henter dagens tal, opdaterer skridt-gennemsnittet og tager nye vejninger med ind.
    func refreshHealth() async {
        guard data.profile.healthConnected == true else { return }
        await health.refresh()
        var changed = false
        if let avg = health.averageSteps {
            let rounded = (avg / 500).rounded() * 500
            if data.profile.stepsPerDay != rounded { data.profile.stepsPerDay = rounded; changed = true }
        }
        // Vejninger fra Health efter den første måling i appen, én pr. dag, og kun dage uden måling i forvejen.
        if let first = data.measurements.map(\.date).min() {
            for b in health.body where b.date > first && (30...300).contains(b.kg) && !data.measurements.contains(where: { sameDay($0.date, b.date) }) {
                var m = Measurement(date: b.date, weight: b.kg, fatPercent: b.fatPercent.flatMap { (3...60).contains($0) ? $0 : nil }, waistCm: b.waistCm)
                m.fromHealth = true
                data.measurements.append(m)
                changed = true
            }
        }
        if changed { repairPlan() }
    }

    func exportFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appending(path: "AR Gym data.json")
        guard let d = try? Storage.encode(data), (try? d.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }
}

enum Demo {
    static func data() -> AppData {
        var d = AppData()
        let cal = Calendar.current, now = Date.now
        d.onboarded = true
        d.profile.name = "Test"
        d.profile.heightCm = 180
        d.profile.cheatWeekday = 7
        for k in 0...5 {
            let w = 84.0 - Double(k) * 0.55
            d.measurements.append(Measurement(date: cal.date(byAdding: .day, value: -35 + 7 * k, to: now)!, weight: w,
                                              fatPercent: 22 - Double(k) * 0.5, muscleKg: 36.2 + Double(k) * 0.15, waistCm: 92 - Double(k) * 0.6))
        }
        let c = Catalog.shared
        for k in 0...4 {
            var w = Workout(name: "Overkrop A", start: cal.date(byAdding: .day, value: -30 + 7 * k, to: now)!)
            w.end = w.start.addingTimeInterval(3600)
            w.exercises = [ExerciseLog(exerciseID: "baenkpres", sets: (0..<4).map { _ in SetLog(weight: 55 + Double(k) * 2.5, reps: 8, done: true) }),
                           ExerciseLog(exerciseID: "roning_kabel", sets: (0..<4).map { _ in SetLog(weight: 45 + Double(k) * 2.5, reps: 10, done: true) })]
            d.workouts.append(w)
        }
        let t = Energy.targets(d.latest!, d.profile)
        d.plan = Planner(profile: d.profile, targets: t).week(from: now, mealPrep: true, seed: 7)
        if let b = d.plan.first(where: { $0.slot == .breakfast }), let r = c.recipe(b.recipeID) {
            d.entries.append(FoodEntry(date: now, slot: .breakfast, name: r.name, amount: "1 portion", macros: r.macros(for: d.profile, scale: b.scale), plannedMealID: b.id))
        }
        let beer = c.foods.first { $0.id == "pilsner" }!
        d.entries.append(FoodEntry(date: now, slot: .snack, name: beer.name, amount: beer.portion, macros: beer.macros, units: beer.units))
        return d
    }
}
