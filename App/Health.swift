import Charts
import HealthKit
import SwiftUI
import FormKit

struct HealthWorkout: Identifiable {
    let id: UUID
    let name: String
    let start: Date
    let minutes: Int
    let kcal: Double?
}

struct HealthDay: Identifiable {
    let date: Date
    let steps: Double
    var id: Date { date }
}

struct HealthBody {
    let date: Date
    let kg: Double
    var fatPercent: Double?
    var waistCm: Double?
}

/// Læser fra Apple Health. Appen skriver aldrig noget tilbage.
@MainActor @Observable final class Health {
    static var available: Bool { HKHealthStore.isHealthDataAvailable() }
    @ObservationIgnored private let store = HKHealthStore()

    var loaded = false
    var steps: Double?
    var activeKcal: Double?
    var restingKcal: Double?
    var distanceKm: Double?
    var flights: Double?
    var exerciseMinutes: Double?
    var sleepHours: Double?
    var restingHR: Double?
    var hrv: Double?
    var vo2max: Double?
    var week: [HealthDay] = []
    var workouts: [HealthWorkout] = []
    var body: [HealthBody] = []

    /// Gennemsnit over de seneste hele dage med skridt. Kræver mindst 5 dage.
    var averageSteps: Double? {
        let days = week.filter { !Calendar.current.isDateInToday($0.date) && $0.steps > 0 }
        return days.count >= 5 ? days.reduce(0) { $0 + $1.steps } / Double(days.count) : nil
    }

    static let quantities: [HKQuantityTypeIdentifier] = [
        .stepCount, .activeEnergyBurned, .basalEnergyBurned, .distanceWalkingRunning, .flightsClimbed, .appleExerciseTime,
        .bodyMass, .bodyFatPercentage, .leanBodyMass, .waistCircumference, .height,
        .restingHeartRate, .heartRate, .heartRateVariabilitySDNN, .vo2Max,
    ]
    static var readTypes: Set<HKObjectType> {
        var s = Set<HKObjectType>(quantities.map { HKQuantityType($0) })
        s.insert(HKCategoryType(.sleepAnalysis))
        s.insert(HKObjectType.workoutType())
        return s
    }

    func connect() async -> Bool {
        guard Self.available else { return false }
        do { try await store.requestAuthorization(toShare: [], read: Self.readTypes); return true } catch { return false }
    }

    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, from: Date, to: Date) async -> Double? {
        let d = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: from, end: to)),
            options: .cumulativeSum)
        return (try? await d.result(for: store))?.sumQuantity()?.doubleValue(for: unit)
    }

    private func samples(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, since: Date, limit: Int) async -> [(date: Date, value: Double)] {
        let d = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: since, end: nil))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: limit)
        return ((try? await d.result(for: store)) ?? []).map { ($0.endDate, $0.quantity.doubleValue(for: unit)) }
    }

    func refresh() async {
        guard Self.available else { return }
        let cal = Calendar.current, now = Date.now, start = cal.startOfDay(for: now)
        let kcal = HKUnit.kilocalorie()
        steps = await sum(.stepCount, .count(), from: start, to: now)
        activeKcal = await sum(.activeEnergyBurned, kcal, from: start, to: now)
        restingKcal = await sum(.basalEnergyBurned, kcal, from: start, to: now)
        distanceKm = await sum(.distanceWalkingRunning, .meterUnit(with: .kilo), from: start, to: now)
        flights = await sum(.flightsClimbed, .count(), from: start, to: now)
        exerciseMinutes = await sum(.appleExerciseTime, .minute(), from: start, to: now)

        let month = cal.date(byAdding: .day, value: -30, to: start)!
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        restingHR = await samples(.restingHeartRate, perMinute, since: month, limit: 1).first?.value
        hrv = await samples(.heartRateVariabilitySDNN, .secondUnit(with: .milli), since: month, limit: 1).first?.value
        vo2max = await samples(.vo2Max, HKUnit(from: "ml/kg*min"), since: cal.date(byAdding: .day, value: -180, to: start)!, limit: 1).first?.value

        // Skridt pr. dag de sidste 7 hele dage plus i dag.
        let weekStart = cal.date(byAdding: .day, value: -7, to: start)!
        let collection = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: HKQuery.predicateForSamples(withStart: weekStart, end: now)),
            options: .cumulativeSum, anchorDate: weekStart, intervalComponents: DateComponents(day: 1))
        if let c = try? await collection.result(for: store) {
            week = c.statistics().map { HealthDay(date: $0.startDate, steps: $0.sumQuantity()?.doubleValue(for: .count()) ?? 0) }
                .sorted { $0.date < $1.date }
        }

        // Søvn fra i går kl. 18 til nu. Overlap mellem ur og telefon tælles kun én gang.
        let evening = cal.date(byAdding: .hour, value: -6, to: start)!
        let sleepQuery = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: evening, end: now))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        let spans = ((try? await sleepQuery.result(for: store)) ?? []).filter { asleep.contains($0.value) }.map { ($0.startDate, $0.endDate) }
        var total = 0.0, cursor = Date.distantPast
        for (a, b) in spans.sorted(by: { $0.0 < $1.0 }) where b > cursor {
            total += b.timeIntervalSince(max(a, cursor)); cursor = b
        }
        sleepHours = total > 0 ? total / 3600 : nil

        let workoutQuery = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: month, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 15)
        workouts = ((try? await workoutQuery.result(for: store)) ?? []).map { w in
            HealthWorkout(id: w.uuid, name: Self.name(w.workoutActivityType), start: w.startDate, minutes: Int((w.duration / 60).rounded()),
                          kcal: w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: kcal))
        }

        // Vejninger: seneste pr. dag, med fedtprocent og livvidde fra samme dag, hvis de findes.
        let since = cal.date(byAdding: .day, value: -120, to: start)!
        let fats = await samples(.bodyFatPercentage, .percent(), since: since, limit: 300)
        let waists = await samples(.waistCircumference, .meterUnit(with: .centi), since: since, limit: 300)
        var days: [HealthBody] = []
        for m in await samples(.bodyMass, .gramUnit(with: .kilo), since: since, limit: 300) where !days.contains(where: { cal.isDate($0.date, inSameDayAs: m.date) }) {
            days.append(HealthBody(date: m.date, kg: m.value,
                                   fatPercent: fats.first { cal.isDate($0.date, inSameDayAs: m.date) }.map { $0.value * 100 },
                                   waistCm: waists.first { cal.isDate($0.date, inSameDayAs: m.date) }?.value))
        }
        body = days
        loaded = true
    }

    static func name(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Styrketræning"
        case .running: "Løb"
        case .walking: "Gang"
        case .hiking: "Vandring"
        case .cycling: "Cykling"
        case .swimming: "Svømning"
        case .highIntensityIntervalTraining: "HIIT"
        case .coreTraining: "Core-træning"
        case .yoga: "Yoga"
        case .rowing: "Roning"
        case .elliptical: "Crosstrainer"
        case .stairClimbing: "Trappetræning"
        case .soccer: "Fodbold"
        case .cricket: "Cricket"
        case .badminton: "Badminton"
        case .boxing, .kickboxing, .martialArts: "Kampsport"
        default: "Træning"
        }
    }
}

/// Dagens aktivitet på forsiden.
struct HealthToday: View {
    @Environment(Store.self) private var store
    @State private var connecting = false
    var body: some View {
        let h = store.health
        if store.data.profile.healthConnected == true {
            let stats: [(String, String)?] = [
                h.activeKcal.map { (num($0), "aktive kcal") },
                h.distanceKm.map { ("\(num($0, 1)) km", "distance") },
                h.sleepHours.map { ("\(num($0, 1)) t", "søvn") },
                h.restingHR.map { (num($0), "hvilepuls") },
                h.exerciseMinutes.map { ("\(num($0)) min", "motion") },
            ]
            let shown = stats.compactMap { $0 }
            Section {
                if shown.isEmpty {
                    Text(h.loaded ? "Ingen data fra Apple Health i dag. Tjek, at AR Gym har adgang under Indstillinger → Sundhed → Dataadgang og enheder."
                                  : "Læser Apple Health…").font(.footnote).foregroundStyle(Theme.steel)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 14) {
                        ForEach(shown, id: \.1) { s in Stat(value: s.0, label: s.1) }
                    }
                    .padding(.vertical, 4)
                }
            } header: { Text("Aktivitet i dag fra Apple Health") }
        } else if Health.available {
            Section {
                Button {
                    connecting = true
                    Task { await store.connectHealth(); connecting = false }
                } label: { Label { Text("Forbind Apple Health") } icon: { BadgeIcon(systemName: "heart.fill") } }
                    .disabled(connecting)
            } footer: { Text("Viser dine skridt, din aktivitet og din søvn her, og bruger skridtene til et mere præcist kaloriemål.") }
        }
    }
}

/// Skridt, træninger og nøgletal under Fremgang.
struct HealthProgress: View {
    @Environment(Store.self) private var store
    var body: some View {
        let h = store.health
        if store.data.profile.healthConnected == true, h.loaded {
            if h.week.contains(where: { $0.steps > 0 }) {
                Section {
                    Chart(h.week) { d in
                        BarMark(x: .value("Dag", d.date, unit: .day), y: .value("Skridt", d.steps)).foregroundStyle(Theme.green).cornerRadius(4)
                    }
                    .chartXAxis { AxisMarks(values: .stride(by: .day)) { AxisValueLabel(format: .dateTime.weekday(.narrow).locale(da)).foregroundStyle(Theme.steel) } }
                    .chartYAxis { AxisMarks { AxisGridLine().foregroundStyle(Theme.steel.opacity(0.4)); AxisValueLabel().foregroundStyle(Theme.steel) } }
                    .frame(height: 150)
                    .accessibilityLabel("Skridt pr. dag den seneste uge")
                    if let avg = h.averageSteps { LabeledContent("Gennemsnit pr. dag", value: "\(num(avg)) skridt") }
                } header: { Text("Skridt fra Apple Health") }
            }
            let facts: [(String, String)] = [
                h.restingHR.map { ("Hvilepuls", "\(num($0)) slag/min") },
                h.hrv.map { ("Pulsvariation (HRV)", "\(num($0)) ms") },
                h.vo2max.map { ("Kondital (VO2 max)", num($0, 1)) },
                h.restingKcal.map { ("Hvileforbrug i dag", "\(num($0)) kcal") },
                h.flights.map { ("Etager op i dag", num($0)) },
            ].compactMap { $0 }
            if !facts.isEmpty {
                Section("Krop fra Apple Health") { ForEach(facts, id: \.0) { f in LabeledContent(f.0, value: f.1) } }
            }
            if !h.workouts.isEmpty {
                Section("Træninger fra Apple Health") {
                    ForEach(h.workouts) { w in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.name)
                                Text(dayHeading(w.start)).font(.caption).foregroundStyle(Theme.steel)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(w.minutes) min").monospacedDigit()
                                if let k = w.kcal { Text("\(num(k)) kcal").font(.caption).foregroundStyle(Theme.steel) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Apple Health under Profile.
struct HealthSettings: View {
    @Environment(Store.self) private var store
    @State private var connecting = false
    var body: some View {
        @Bindable var store = store
        if Health.available {
            Section {
                if store.data.profile.healthConnected == true {
                    Toggle("Brug mine skridt til kaloriemålet", isOn: Binding(get: { store.data.profile.useSteps ?? true }, set: { store.data.profile.useSteps = $0 }))
                    if let s = store.data.profile.stepsPerDay { LabeledContent("Skridt om dagen i snit", value: num(s)) }
                    Stepper("Skridtmål: \(num(store.data.profile.stepGoal ?? 10_000)) om dagen",
                            value: Binding(get: { store.data.profile.stepGoal ?? 10_000 }, set: { store.data.profile.stepGoal = $0 }), in: 2000...30000, step: 500)
                    Button("Stop med at bruge Apple Health") {
                        store.data.profile.healthConnected = false
                        store.data.profile.stepsPerDay = nil
                    }
                } else {
                    Button {
                        connecting = true
                        Task { await store.connectHealth(); connecting = false }
                    } label: { Label { Text("Forbind Apple Health") } icon: { BadgeIcon(systemName: "heart.fill") } }
                        .disabled(connecting)
                }
            } header: { Text("Apple Health") } footer: {
                Text("AR Gym læser skridt, distance, energi, motion, træninger, søvn, puls og kropsmål fra denne telefon. Appen skriver aldrig til Apple Health, og intet bliver sendt nogen steder hen. Nye vejninger i Apple Health bliver lagt til dine målinger. Du vælger selv, hvad du deler, under Indstillinger → Sundhed → Dataadgang og enheder.")
            }
        }
    }
}
