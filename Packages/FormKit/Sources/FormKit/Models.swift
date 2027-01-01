import Foundation

public struct Macros: Codable, Hashable, Sendable {
    public var kcal, protein, carbs, fat: Double
    /// Kostfibre i gram.
    public var fiber: Double
    public init(kcal: Double = 0, protein: Double = 0, carbs: Double = 0, fat: Double = 0, fiber: Double = 0) {
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat; self.fiber = fiber
    }
    /// Ældre gemte data har ingen fibre. De læses som 0.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kcal = try c.decode(Double.self, forKey: .kcal)
        protein = try c.decode(Double.self, forKey: .protein)
        carbs = try c.decode(Double.self, forKey: .carbs)
        fat = try c.decode(Double.self, forKey: .fat)
        fiber = try c.decodeIfPresent(Double.self, forKey: .fiber) ?? 0
    }
    public static func + (a: Macros, b: Macros) -> Macros {
        Macros(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat, fiber: a.fiber + b.fiber)
    }
    public static func * (a: Macros, s: Double) -> Macros {
        Macros(kcal: a.kcal * s, protein: a.protein * s, carbs: a.carbs * s, fat: a.fat * s, fiber: a.fiber * s)
    }
}

public enum Sex: String, Codable, CaseIterable, Sendable {
    case male, female
    public var title: String { self == .male ? "Mand" : "Kvinde" }
}

public enum Job: String, Codable, CaseIterable, Sendable {
    case sitting, standing, physical
    public var title: String {
        switch self {
        case .sitting: "Sidder mest"
        case .standing: "Står og går"
        case .physical: "Fysisk hårdt"
        }
    }
    var factor: Double {
        switch self {
        case .sitting: 1.2
        case .standing: 1.35
        case .physical: 1.5
        }
    }
}

public enum Goal: String, Codable, CaseIterable, Sendable {
    case both, fatFirst, muscleFirst
    public var title: String {
        switch self {
        case .both: "Muskler op, fedt ned"
        case .fatFirst: "Fedtet først"
        case .muscleFirst: "Musklerne først"
        }
    }
    public var detail: String {
        switch self {
        case .both: "Mildt underskud på 12 %. Et godt sted at starte."
        case .fatFirst: "Underskud på 18 %. Fedtet ryger hurtigere, men det er sværere at tage muskler på."
        case .muscleFirst: "Lille overskud på 7 %. Bedst, når fedtprocenten allerede er lav."
        }
    }
    var factor: Double {
        switch self {
        case .both: 0.88
        case .fatFirst: 0.82
        case .muscleFirst: 1.07
        }
    }
}

public struct Measurement: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var date: Date
    public var weight: Double
    public var fatPercent: Double?
    public var muscleKg: Double?
    public var waistCm: Double?
    public var visceralFat: Double?
    /// Omkreds på det bredeste sted om maven og hofterne. Valgfri, så ældre gemte data stadig kan læses.
    public var widestCm: Double?
    /// Hentet fra Apple Health. Valgfri, så ældre gemte data stadig kan læses.
    public var fromHealth: Bool?
    public init(date: Date = .now, weight: Double, fatPercent: Double? = nil, muscleKg: Double? = nil,
                waistCm: Double? = nil, visceralFat: Double? = nil) {
        self.date = date; self.weight = weight; self.fatPercent = fatPercent
        self.muscleKg = muscleKg; self.waistCm = waistCm; self.visceralFat = visceralFat
    }
    public var fatKg: Double? { fatPercent.map { weight * $0 / 100 } }
    public var leanKg: Double? { fatKg.map { weight - $0 } }
}

public struct Profile: Codable, Hashable, Sendable {
    public var name = ""
    public var sex = Sex.male
    public var birthYear = 1998
    public var heightCm = 178.0
    public var job = Job.sitting
    public var trainingDays = 4
    public var goal = Goal.both
    /// Rettelse af det beregnede forbrug ud fra faktisk vægtudvikling (kcal pr. dag).
    public var expenditureOffset = 0.0
    public var disliked: Set<String> = []
    /// Ting han særligt godt kan lide. Valgfri, så ældre gemte data stadig kan læses.
    public var liked: Set<String>?
    /// Apple Health: om appen er koblet på, gennemsnitlige skridt pr. dag, og om de bruges i kaloriemålet.
    public var healthConnected: Bool?
    public var stepsPerDay: Double?
    public var useSteps: Bool?
    /// Dagens mål for skridt. nil = 10.000.
    public var stepGoal: Double?
    /// Drikker han alkohol? nil eller false = nej, og så skjuler appen alkohol. Valgfri, så ældre gemte data stadig kan læses.
    public var drinksAlcohol: Bool?
    /// Skal madplanen læne sig mod mad med næring til håret? nil eller true = ja.
    public var hairFocus: Bool?
    public var allergens: Set<String> = []
    public var cuisines: Set<Cuisine> = Set(Cuisine.allCases)
    /// 1 = søndag ... 7 = lørdag, som i Calendar. nil = intet cheat meal.
    public var cheatWeekday: Int? = 7
    public var cheatExtra = 600.0
    public init() {}

    /// Udgangspunktet ved første start. Ret det til dig selv her eller i appen. Vægt og fedtprocent kommer fra første vejning.
    public static var standard: Profile {
        var p = Profile()
        p.name = ""; p.sex = .male; p.birthYear = 1995; p.heightCm = 180
        p.goal = .fatFirst; p.trainingDays = 4
        p.disliked = []; p.liked = ["soed_kartoffel", "rugbroed"]
        p.drinksAlcohol = false; p.hairFocus = false
        return p
    }
}

public enum MealSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, dinner, snack
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .breakfast: "Morgenmad"
        case .lunch: "Frokost"
        case .dinner: "Aftensmad"
        case .snack: "Mellemmåltid og snacks"
        }
    }
    public var share: Double {
        switch self {
        case .breakfast: 0.25
        case .lunch: 0.30
        case .dinner: 0.33
        case .snack: 0.12
        }
    }
    public static func suggested(at date: Date, calendar: Calendar = .current) -> MealSlot {
        switch calendar.component(.hour, from: date) {
        case 4..<10: .breakfast
        case 10..<15: .lunch
        case 17..<21: .dinner
        default: .snack
        }
    }
}

public enum Cuisine: String, Codable, CaseIterable, Identifiable, Sendable {
    case danish, tamil, english
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .danish: "Dansk"
        case .tamil: "Tamilsk"
        case .english: "Engelsk"
        }
    }
}

public struct FoodEntry: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var date: Date
    public var slot: MealSlot
    public var name: String
    public var amount: String
    public var macros: Macros
    /// Genstande (12 g ren alkohol).
    public var units: Double
    /// Peger på det planlagte måltid, hvis det er logget fra madplanen.
    public var plannedMealID: UUID?
    public init(date: Date = .now, slot: MealSlot, name: String, amount: String = "", macros: Macros,
                units: Double = 0, plannedMealID: UUID? = nil) {
        self.date = date; self.slot = slot; self.name = name; self.amount = amount
        self.macros = macros; self.units = units; self.plannedMealID = plannedMealID
    }
}

/// En fødevare han selv har oprettet eller scannet. Næring pr. 100 g.
public struct CustomFood: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var per100: Macros
    public var portionGrams: Double
    public var barcode: String?
    /// Alkohol i volumenprocent, hvis det er en drik med alkohol.
    public var alcoholPercent: Double?
    /// Egne enheder som "skive" eller "stk" med vægt i gram, så varen kan logges i antal.
    public var measures: [String: Double]?
    public init(name: String, per100: Macros, portionGrams: Double = 100, barcode: String? = nil, alcoholPercent: Double? = nil) {
        self.name = name; self.per100 = per100; self.portionGrams = portionGrams; self.barcode = barcode
        self.alcoholPercent = alcoholPercent
    }
    /// Genstande (12 g alkohol) i en mængde, hvor 1 g regnes som 1 ml.
    public func units(grams: Double) -> Double {
        guard let a = alcoholPercent, a > 0 else { return 0 }
        return grams * a / 100 * 0.789 / 12
    }
}

public struct SetLog: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var weight: Double
    /// Gentagelser, sekunder eller minutter alt efter øvelsens type.
    public var reps: Int
    public var done: Bool
    public init(weight: Double = 0, reps: Int = 10, done: Bool = false) {
        self.weight = weight; self.reps = reps; self.done = done
    }
}

public struct ExerciseLog: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var exerciseID: String
    public var sets: [SetLog]
    public init(exerciseID: String, sets: [SetLog]) { self.exerciseID = exerciseID; self.sets = sets }
}

public struct Workout: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var start: Date
    public var end: Date?
    public var exercises: [ExerciseLog]
    public var note = ""
    public init(name: String, start: Date = .now, exercises: [ExerciseLog] = []) {
        self.name = name; self.start = start; self.exercises = exercises
    }
    public var doneSets: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }
}

public struct PlannedMeal: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var day: Date
    public var slot: MealSlot
    public var recipeID: String
    /// Hvor stor hans portion er i forhold til opskriftens grundportion.
    public var scale: Double
    public init(day: Date, slot: MealSlot, recipeID: String, scale: Double) {
        self.day = day; self.slot = slot; self.recipeID = recipeID; self.scale = scale
    }
}

public struct ShoppingExtra: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public init(name: String) { self.name = name }
}

/// Alt hvad appen gemmer.
public struct AppData: Codable, Sendable {
    public var version = 1
    public var onboarded = false
    public var profile = Profile()
    public var measurements: [Measurement] = []
    public var entries: [FoodEntry] = []
    public var customFoods: [CustomFood] = []
    public var customExercises: [Exercise] = []
    public var workouts: [Workout] = []
    public var activeWorkout: Workout?
    public var plan: [PlannedMeal] = []
    public var mealPrep = true
    public var checkedItems: Set<String> = []
    public var shoppingExtras: [ShoppingExtra] = []
    /// Dage uden kød, fisk og æg. Valgfri, så ældre gemte data stadig kan læses.
    public var vegDays: [Date]?
    public init() {}
    public var latest: Measurement? { measurements.max { $0.date < $1.date } }
    /// Seneste måling til beregninger. Mangler fedtprocenten, bruges den senest kendte.
    public var energyBasis: Measurement? {
        guard var m = latest else { return nil }
        if m.fatPercent == nil {
            m.fatPercent = measurements.filter { $0.fatPercent != nil && $0.date <= m.date }.max { $0.date < $1.date }?.fatPercent
        }
        return m
    }
}
