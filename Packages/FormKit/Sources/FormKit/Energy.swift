import Foundation

public struct Targets: Equatable, Sendable {
    public var restingKcal: Double
    public var expenditure: Double
    public var kcal: Double
    public var protein, carbs, fat: Double
    public var usesFatPercent: Bool
    /// Forklaring, når målet er holdt oppe af en sikkerhedsgrænse.
    public var safetyNote: String?
    public var floor: Double
}

public enum Energy {
    public static func resting(_ m: Measurement, _ p: Profile, year: Int) -> Double {
        if let lean = m.leanKg { return 370 + 21.6 * lean }
        let age = Double(year - p.birthYear)
        return 10 * m.weight + 6.25 * p.heightCm - 5 * age + (p.sex == .male ? 5 : -161)
    }

    /// Beregnet dagligt forbrug uden personlig rettelse.
    public static func formulaExpenditure(_ m: Measurement, _ p: Profile, year: Int) -> Double {
        resting(m, p, year: year) * (dailyFactor(p) + 0.05 * Double(p.trainingDays))
    }

    /// Hverdagsaktivitet uden træning: fra målte skridt, hvis de findes, ellers fra typen af arbejde.
    public static func dailyFactor(_ p: Profile) -> Double {
        if p.useSteps ?? true, let s = p.stepsPerDay { return stepFactor(s) }
        return p.job.factor
    }
    /// 3.000 skridt eller færre svarer til stillesiddende (1,2), 13.000 eller flere til fysisk arbejde (1,55).
    public static func stepFactor(_ steps: Double) -> Double { 1.2 + min(1, max(0, (steps - 3000) / 10000)) * 0.35 }

    public static func targets(_ m: Measurement, _ p: Profile,
                               year: Int = Calendar.current.component(.year, from: .now)) -> Targets {
        let rest = resting(m, p, year: year)
        let spend = max(rest * 1.1, formulaExpenditure(m, p, year: year) + p.expenditureOffset)
        let bmi = m.weight / pow(p.heightCm / 100, 2)
        let floor = max(rest, p.sex == .male ? 1500 : 1200)
        var goal = spend * p.goal.factor
        var note: String?
        let leanAlready = m.fatPercent.map { $0 < (p.sex == .male ? 8 : 16) } ?? false
        if p.goal.factor < 1 {
            if year - p.birthYear < 18 {
                goal = spend; note = "Under 18 år regner appen ikke med underskud."
            } else if bmi < 18.5 {
                goal = spend; note = "Din vægt er lav for din højde, så der er ikke lagt underskud ind."
            } else if leanAlready {
                goal = spend; note = "Din fedtprocent er allerede meget lav, så der er ikke lagt underskud ind."
            }
        }
        if goal < floor { goal = floor; note = note ?? "Målet er holdt på et sikkert minimum." }
        goal = (goal / 10).rounded() * 10
        let protein = min(2.0 * m.weight, m.leanKg.map { 2.6 * $0 } ?? 2.0 * m.weight).rounded()
        let fat = max(0.7 * m.weight, goal * 0.27 / 9).rounded()
        let carbs = max(0, (goal - protein * 4 - fat * 9) / 4).rounded()
        return Targets(restingKcal: rest, expenditure: spend, kcal: goal, protein: protein, carbs: carbs, fat: fat,
                       usesFatPercent: m.leanKg != nil, safetyNote: note, floor: floor)
    }

    /// Dagens kaloriemål, når ugens cheat meal er fordelt. Ugens sum er den samme,
    /// medmindre de andre dage rammer minimum; så bliver cheat meal mindre.
    public static func dayKcal(_ t: Targets, _ p: Profile, on day: Date, calendar: Calendar = .current) -> Double {
        guard let cheat = p.cheatWeekday, p.cheatExtra > 0 else { return t.kcal }
        let cut = min(p.cheatExtra / 6, max(0, t.kcal - t.floor))
        return calendar.component(.weekday, from: day) == cheat ? t.kcal + cut * 6 : t.kcal - cut
    }

    public struct Adjustment: Equatable, Sendable {
        public var observed: Double
        public var newOffset: Double
        public var kgPerWeek: Double
    }

    /// Foreslår et nyt forbrug ud fra de sidste 28 dages mad og vægt.
    /// Kræver mindst 3 vejninger over 14 dage og 80 % loggede dage i perioden.
    public static func adjustment(_ data: AppData, now: Date = .now, calendar: Calendar = .current) -> Adjustment? {
        guard let latest = data.energyBasis else { return nil }
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -28, to: today)!
        let weights = data.measurements.filter { $0.date >= from && $0.date <= now }.sorted { $0.date < $1.date }
        guard weights.count >= 3, let first = weights.first, let last = weights.last else { return nil }
        let start = calendar.startOfDay(for: first.date), end = min(calendar.startOfDay(for: last.date), today)
        let span = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        guard span >= 14 else { return nil }
        // Hældning i kg pr. dag (mindste kvadrater).
        let xs = weights.map { $0.date.timeIntervalSince(first.date) / 86400 }, ys = weights.map(\.weight)
        let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
        let den = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard den > 0 else { return nil }
        let slope = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / den
        var perDay: [Date: Double] = [:]
        for e in data.entries where e.date >= start && e.date < end {
            perDay[calendar.startOfDay(for: e.date), default: 0] += e.macros.kcal
        }
        let year = calendar.component(.year, from: now)
        let goal = targets(latest, data.profile, year: year).kcal
        // Dage med meget lidt logget er sandsynligvis ufuldstændige.
        let full = perDay.values.filter { $0 >= goal * 0.6 }
        guard Double(full.count) >= Double(span) * 0.8 else { return nil }
        let observed = full.reduce(0, +) / Double(full.count) - slope * 7700
        let formula = formulaExpenditure(latest, data.profile, year: year)
        let offset = min(400, max(-400, ((observed - formula) / 10).rounded() * 10))
        guard abs(offset - data.profile.expenditureOffset) >= 75 else { return nil }
        return Adjustment(observed: formula + offset, newOffset: offset, kgPerWeek: slope * 7)
    }

    public struct SixpackEstimate: Equatable, Sendable {
        public var targetWeight, fatToLose: Double
        /// nil, når målet ikke giver et underskud.
        public var weeks: Int?
    }

    /// Groft skøn: samme fedtfri masse, 12 % fedt (mænd) eller 20 % (kvinder), i tempoet fra hans eget kaloriemål.
    public static func sixpack(_ m: Measurement, _ p: Profile, _ t: Targets) -> SixpackEstimate? {
        guard let lean = m.leanKg, let pct = m.fatPercent else { return nil }
        let goal: Double = p.sex == .male ? 12 : 20
        guard pct > goal else { return nil }
        let target = lean / (1 - goal / 100), lose = m.weight - target, deficit = t.expenditure - t.kcal
        return SixpackEstimate(targetWeight: target, fatToLose: lose,
                               weeks: deficit >= 100 ? max(1, Int((lose * 7700 / deficit / 7).rounded())) : nil)
    }
}
