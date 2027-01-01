import Foundation

/// Ugens tal som ren tekst til at sætte ind i chatten med coachen. Ingen navne på personer og ingen fotos.
public enum WeekSummary {
    /// Dækker de seneste 7 dage inklusive i dag.
    public static func text(data: AppData, now: Date = .now, stepsPerDay: Double? = nil, sleepHours: Double? = nil,
                            catalog: Catalog = .shared, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let from = calendar.date(byAdding: .day, value: -6, to: today)!
        func date(_ d: Date) -> String {
            let c = calendar.dateComponents([.day, .month, .year], from: d)
            return String(format: "%02d.%02d.%d", c.day!, c.month!, c.year!)
        }
        var out = ["Uge: \(date(from)) - \(date(now))"]

        func series(_ title: String, _ unit: String, _ value: (Measurement) -> Double?) -> String {
            let all = data.measurements.filter { $0.date <= now }.sorted { $0.date < $1.date }.compactMap { m in value(m).map { (date: m.date, v: $0) } }
            guard let last = all.last, let first = all.first else { return "\(title): ingen målinger" }
            var line = "\(title): \(number(last.v, 1)) \(unit) (\(date(last.date)))"
            let lastDay = calendar.startOfDay(for: last.date)
            func gap(_ d: Date) -> Int { calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: lastDay).day ?? 0 }
            if lastDay < from {
                line += ", ingen ny måling i denne uge"
            } else if let base = all.filter({ (4...10).contains(gap($0.date)) }).min(by: { abs(gap($0.date) - 7) < abs(gap($1.date) - 7) }) {
                // Målingen tættest på 7 dage før. Det rigtige antal dage skrives, så tallet ikke lover for meget.
                line += ", \(signed(last.v - base.v)) \(unit) på \(gap(base.date)) dage"
            }
            if gap(first.date) > 0 { line += ", \(signed(last.v - first.v)) \(unit) siden \(date(first.date))" }
            return line
        }
        out.append(series("Vægt", "kg", \.weight))
        out.append(series("Fedtprocent", "%", \.fatPercent))
        out.append(series("Talje", "cm", \.waistCm))
        out.append(series("Bredeste sted", "cm", \.widestCm))

        let target = data.energyBasis.map { Energy.targets($0, data.profile, year: calendar.component(.year, from: now)) }
        var perDay: [Date: Macros] = [:]
        for e in data.entries where e.date >= from && e.date <= now {
            let d = calendar.startOfDay(for: e.date)
            perDay[d] = (perDay[d] ?? Macros()) + e.macros
        }
        // I dag er sjældent logget færdig og ville trække snittet ned.
        if perDay.count > 1, let t = perDay[today], t.kcal < (target?.kcal ?? 0) * 0.6 { perDay[today] = nil }
        if perDay.isEmpty {
            out.append("Mad: intet logget")
        } else {
            let sum = perDay.values.reduce(Macros(), +), n = Double(perDay.count)
            out.append("Mad: \(number(sum.kcal / n)) kcal og \(number(sum.protein / n)) g protein i snit pr. dag (\(perDay.count) \(perDay.count == 1 ? "dag" : "dage") logget)")
        }
        if let t = target { out.append("Mål: \(number(t.kcal)) kcal og \(number(t.protein)) g protein pr. dag") }

        let workouts = data.workouts.filter { $0.start >= from && $0.start <= now }.sorted { $0.start < $1.start }
        out.append(workouts.isEmpty ? "Træninger: 0" : "Træninger: \(workouts.count) (\(workouts.map(\.name).joined(separator: ", ")))")
        func cardio(_ ids: Set<String>) -> (times: Int, minutes: Int) {
            let perWorkout = workouts.map { w in w.exercises.filter { ids.contains($0.exerciseID) }.flatMap(\.sets).filter(\.done).reduce(0) { $0 + $1.reps } }.filter { $0 > 0 }
            return (perWorkout.count, perWorkout.reduce(0, +))
        }
        let runs: Set<String> = ["loeb", "loeb_ude"], r = cardio(runs)
        out.append(r.times == 0 ? "Løb: 0 ture" : "Løb: \(r.times) \(r.times == 1 ? "tur" : "ture"), \(r.minutes) minutter")
        for e in catalog.exercises where e.kind == .minutes && !runs.contains(e.id) {
            let c = cardio([e.id])
            if c.times > 0 { out.append("\(e.name): \(c.times) \(c.times == 1 ? "gang" : "gange"), \(c.minutes) minutter") }
        }
        if let s = stepsPerDay { out.append("Skridt: \(number(s)) pr. dag") }
        if let h = sleepHours { out.append("Søvn: \(number(h, 1)) timer pr. nat") }

        // Selve træningsloggen: kun sæt med flueben, og noten som den er skrevet.
        func exercise(_ id: String) -> Exercise? { catalog.exercises.first { $0.id == id } ?? data.customExercises.first { $0.id == id } }
        func setText(_ s: SetLog, _ kind: Exercise.Kind) -> String {
            switch kind {
            case .weight: "\(number(s.weight, s.weight == s.weight.rounded() ? 0 : 1)) kg x \(s.reps)"
            case .body: s.weight > 0 ? "+\(number(s.weight, s.weight == s.weight.rounded() ? 0 : 1)) kg x \(s.reps)" : "\(s.reps)"
            case .seconds: "\(s.reps) sek"
            case .minutes: "\(s.reps) min"
            }
        }
        for w in workouts {
            var head = "\(date(w.start)) \(w.name)"
            if let end = w.end, end > w.start { head += ", \(Int((end.timeIntervalSince(w.start) / 60).rounded())) min" }
            out.append(""); out.append(head)
            for ex in w.exercises {
                let done = ex.sets.filter(\.done)
                guard !done.isEmpty else { continue }
                let e = exercise(ex.exerciseID)
                out.append("- \(e?.name ?? "Slettet øvelse"): " + done.map { setText($0, e?.kind ?? .weight) }.joined(separator: ", "))
            }
            let note = w.note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !note.isEmpty { out.append("Note: \(note)") }
        }
        return out.joined(separator: "\n")
    }

    /// Dansk komma og ingen tusindtalsseparator.
    private static func number(_ v: Double, _ decimals: Int = 0) -> String {
        let f = pow(10, Double(decimals)), r = (v * f).rounded() / f
        return String(format: "%.\(decimals)f", r == 0 ? 0 : r).replacingOccurrences(of: ".", with: ",")
    }
    private static func signed(_ v: Double) -> String { ((v * 10).rounded() > 0 ? "+" : "") + number(v, 1) }
}
