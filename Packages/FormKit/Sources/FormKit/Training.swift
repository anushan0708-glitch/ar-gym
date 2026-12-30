import Foundation

public enum Training {
    /// Programmet, appen starter med. Skånsomt for skuldre og knæ.
    public static let defaultProgram = "Januar 27"
    /// Selvstændigt pas til hviledage.
    public static let mobilityProgram = "Bevægelighed"
    /// Så mange træninger skal en forsigtig øvelse være logget, før vægten må stige.
    public static let cautiousSessions = 4

    /// Anslået maks. for én gentagelse (Epley). Kun rimelig op til ca. 12 gentagelser.
    public static func oneRepMax(_ s: SetLog) -> Double {
        s.reps <= 1 ? s.weight : s.weight * (1 + Double(min(s.reps, 12)) / 30)
    }

    public static func lastLog(_ exerciseID: String, in workouts: [Workout]) -> ExerciseLog? {
        for w in workouts.sorted(by: { $0.start > $1.start }) {
            if let l = w.exercises.first(where: { $0.exerciseID == exerciseID && $0.sets.contains(where: \.done) }) { return l }
        }
        return nil
    }

    /// Antal træninger, hvor øvelsen har mindst ét færdigt sæt.
    public static func sessions(_ exerciseID: String, in workouts: [Workout]) -> Int {
        workouts.filter { $0.exercises.contains { $0.exerciseID == exerciseID && $0.sets.contains(where: \.done) } }.count
    }

    /// Vægte coachen har sat efter at have set loggen. Gælder, indtil øvelsen er logget igen efter datoen; derefter styrer loggen som normalt.
    public struct CoachWeight: Sendable {
        public let exerciseID: String, from: Date, weight: Double, reps: Int
        public init(exerciseID: String, from: Date, weight: Double, reps: Int) { self.exerciseID = exerciseID; self.from = from; self.weight = weight; self.reps = reps }
    }
    public static let coachWeights: [CoachWeight] = [
        // Eksempel: CoachWeight(exerciseID: "hack_squat", from: day(2027, 1, 4), weight: 20, reps: 10),
    ]
    private static func day(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d))! }
    public static func coachWeight(_ exerciseID: String, workouts: [Workout], table: [CoachWeight] = coachWeights) -> CoachWeight? {
        guard let c = table.last(where: { $0.exerciseID == exerciseID }) else { return nil }
        let logged = workouts.contains { $0.start >= c.from && $0.exercises.contains { $0.exerciseID == exerciseID && $0.sets.contains(where: \.done) } }
        return logged ? nil : c
    }

    /// Ens færdige sæt lige efter hinanden samles, så fire gange 65 kg x 8 bliver til én linje.
    public static func grouped(_ sets: [SetLog]) -> [(count: Int, set: SetLog)] {
        sets.filter(\.done).reduce(into: []) { out, s in
            if let l = out.last, l.set.weight == s.weight, l.set.reps == s.reps { out[out.count - 1].count += 1 } else { out.append((1, s)) }
        }
    }

    /// Sæt til næste træning. Ramte han øverste antal gentagelser i alle sæt, lægges der vægt på.
    /// Forsigtige øvelser venter til mindst 4 træninger og stiger kun 1 kg ad gangen.
    public static func nextSets(_ item: TemplateItem, kind: Exercise.Kind, workouts: [Workout], coach: [CoachWeight] = coachWeights) -> (sets: [SetLog], progressed: Bool) {
        // Opvarmningssættet står først og tæller ikke med, når vægten vurderes.
        let warm = item.warmup && kind == .weight ? [SetLog(weight: 0, reps: item.low)] : []
        if let c = coachWeight(item.exerciseID, workouts: workouts, table: coach) {
            return (warm + (0..<item.sets).map { _ in SetLog(weight: c.weight, reps: c.reps) }, false)
        }
        guard let last = lastLog(item.exerciseID, in: workouts) else {
            return (warm + (0..<item.sets).map { _ in SetLog(weight: 0, reps: item.low) }, false)
        }
        let all = last.sets.filter(\.done), loaded = Array(all.drop { $0.weight == 0 })
        let done = warm.isEmpty || loaded.isEmpty ? all : loaded
        let up = kind == .weight && done.count >= item.sets && done.allSatisfy { $0.reps >= item.high && $0.weight > 0 }
            && (!item.cautious || sessions(item.exerciseID, in: workouts) >= cautiousSessions)
        let sets = (0..<item.sets).map { i -> SetLog in
            let prev = done[min(i, done.count - 1)]
            return up ? SetLog(weight: prev.weight + (prev.weight >= 20 && !item.cautious ? 2.5 : 1), reps: item.low) : SetLog(weight: prev.weight, reps: prev.reps)
        }
        return (warm + sets, up)
    }

    /// Sæt til en øvelse uden for programmet: som sidst, ellers tre tomme.
    public static func freeSets(_ exerciseID: String, kind: Exercise.Kind, workouts: [Workout]) -> [SetLog] {
        if let last = lastLog(exerciseID, in: workouts) {
            return last.sets.filter(\.done).map { SetLog(weight: $0.weight, reps: $0.reps) }
        }
        if kind == .minutes { return [SetLog(weight: 0, reps: 20)] }
        if Exercise.distanceIDs.contains(exerciseID) { return (0..<3).map { _ in SetLog(weight: 0, reps: 2) } }
        return (0..<3).map { _ in SetLog(weight: 0, reps: kind == .seconds ? 30 : 10) }
    }

    public static func workout(from t: WorkoutTemplate, data: AppData, catalog: Catalog = .shared) -> Workout {
        Workout(name: t.name, exercises: t.items.map { i in
            let kind = catalog.exercises.first { $0.id == i.exerciseID }?.kind ?? .weight
            return ExerciseLog(exerciseID: i.exerciseID, sets: nextSets(i, kind: kind, workouts: data.workouts).sets)
        })
    }

    /// Næste pas i programmet: det, der er længst tid siden.
    public static func nextTemplate(_ program: [WorkoutTemplate], workouts: [Workout]) -> WorkoutTemplate? {
        let last = workouts.sorted { $0.start > $1.start }.first { w in program.contains { $0.name == w.name } }
        guard let last, let i = program.firstIndex(where: { $0.name == last.name }) else { return program.first }
        return program[(i + 1) % program.count]
    }

    /// Bedste anslåede maks. pr. træning.
    public static func history(_ exerciseID: String, in workouts: [Workout]) -> [(date: Date, best: SetLog)] {
        workouts.sorted { $0.start < $1.start }.compactMap { w in
            let sets = w.exercises.filter { $0.exerciseID == exerciseID }.flatMap(\.sets).filter(\.done)
            return sets.max { (oneRepMax($0), $0.reps) < (oneRepMax($1), $1.reps) }.map { (w.start, $0) }
        }
    }
}
