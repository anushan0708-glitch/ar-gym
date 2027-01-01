import Charts
import SwiftUI
import FormKit

enum Metric: String, CaseIterable, Identifiable {
    case weight, fat, fatKg, muscle, waist
    var id: String { rawValue }
    var title: String {
        switch self {
        case .weight: "Vægt"
        case .fat: "Fedtprocent"
        case .fatKg: "Fedtmasse"
        case .muscle: "Muskelmasse"
        case .waist: "Livvidde"
        }
    }
    var unit: String { self == .fat ? "%" : self == .waist ? "cm" : "kg" }
    func value(_ m: Measurement) -> Double? {
        switch self {
        case .weight: m.weight
        case .fat: m.fatPercent
        case .fatKg: m.fatKg
        case .muscle: m.muscleKg
        case .waist: m.waistCm
        }
    }
}

struct Point: Identifiable { let id = UUID(); let date: Date; let value: Double }

struct TrendChart: View {
    let points: [Point]
    let unit: String
    let color: Color
    var body: some View {
        if points.count < 2 {
            Text(points.isEmpty ? "Ingen tal endnu." : "Grafen kommer, når der er to målinger.").foregroundStyle(Theme.steel).frame(maxWidth: .infinity, minHeight: 80)
        } else {
            let vs = points.map(\.value), lo = vs.min()!, hi = vs.max()!, pad = max(0.5, (hi - lo) * 0.25)
            Chart(points) { p in
                LineMark(x: .value("Dato", p.date), y: .value(unit, p.value)).foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                PointMark(x: .value("Dato", p.date), y: .value(unit, p.value)).foregroundStyle(color).symbolSize(60)
            }
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisGridLine().foregroundStyle(Theme.steel.opacity(0.4))
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(da)).foregroundStyle(Theme.steel)
                }
            }
            .chartYAxis {
                AxisMarks { AxisGridLine().foregroundStyle(Theme.steel.opacity(0.4)); AxisValueLabel().foregroundStyle(Theme.steel) }
            }
            .frame(height: 190)
            .accessibilityLabel("Graf fra \(num(vs.first!, 1)) til \(num(vs.last!, 1)) \(unit)")
        }
    }
}

struct ProgressScreen: View {
    @Environment(Store.self) private var store
    @State private var metric = Metric.weight
    @State private var adding = false
    @State private var exerciseID = ""

    private var sorted: [Measurement] { store.data.measurements.sorted { $0.date < $1.date } }
    private func change(_ m: Metric) -> String? {
        let vs = sorted.compactMap { x in m.value(x).map { (x.date, $0) } }
        guard vs.count > 1, let a = vs.first, let b = vs.last else { return nil }
        let d = b.1 - a.1
        return "\(d > 0 ? "+" : "")\(num(d, 1)) \(m == .fat ? "point" : m.unit) siden \(shortDate(a.0))"
    }

    private func latestStats(_ m: Measurement) -> [(value: String, label: String, note: String?)] {
        [("\(num(m.weight, 1)) kg", "Vægt", change(.weight)),
         m.fatPercent.map { ("\(num($0, 1)) %", "Fedt", change(.fat)) },
         m.muscleKg.map { ("\(num($0, 1)) kg", "Muskler", change(.muscle)) },
         m.waistCm.map { ("\(num($0, 1)) cm", "Talje", change(.waist)) }].compactMap { $0 }
    }

    var body: some View {
        NavigationStack {
            List {
                if let m = store.data.latest {
                    let stats = latestStats(m)
                    Section {
                        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 14) {
                            ForEach(Array(stride(from: 0, to: stats.count, by: 2)), id: \.self) { i in
                                GridRow {
                                    ForEach(i..<min(i + 2, stats.count), id: \.self) { Stat(value: stats[$0].value, label: stats[$0].label, note: stats[$0].note) }
                                }
                            }
                        }
                        .padding(.vertical, 6)
                    } header: { Text("Seneste måling, \(shortDate(m.date))") }
                    Section {
                        Button("Ny måling") { adding = true }.buttonStyle(BigButton())
                            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    }
                }
                Section {
                    NavigationLink { PhotoLock { PhotosScreen() } } label: {
                        HStack {
                            BadgeIcon(systemName: "camera.fill")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Fremskridtsfotos")
                                Text(PhotoStore.shared.latestDate.map { "Senest \(shortDate($0))" + (PhotoStore.shared.isDue ? ". Tid til nye billeder." : "") } ?? "Tag de første billeder")
                                    .font(.caption).foregroundStyle(Theme.steel)
                            }
                        }
                    }
                }
                Section {
                    Picker("Vis", selection: $metric) { ForEach(Metric.allCases) { Text($0.title).tag($0) } }
                }
                Section {
                    TrendChart(points: sorted.compactMap { x in metric.value(x).map { Point(date: x.date, value: $0) } }, unit: metric.unit,
                               color: Theme.accent)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                if let m = store.data.energyBasis, let t = store.targets, let s = Energy.sixpack(m, store.data.profile, t) {
                    let goal: Double = store.data.profile.sex == .male ? 12 : 20
                    let now = m.fatPercent ?? goal
                    Section {
                        VStack(alignment: .leading, spacing: 12) {
                            GoalBar(start: sorted.compactMap(\.fatPercent).first ?? now, now: now, goal: goal, unit: "%")
                            Text(s.weeks.map { "Groft skøn: \(num(s.fatToLose, 1)) kg fedt og \($0) \($0 == 1 ? "uge" : "uger") tilbage." }
                                 ?? "\(num(s.fatToLose, 1)) kg fedt tilbage. Vælg et mål med underskud under Profil.")
                                .font(.footnote).foregroundStyle(Theme.steel)
                        }
                        .padding(.vertical, 6)
                    } header: { Text("Vejen til \(num(goal)) % fedt") }
                }
                if let a = Energy.adjustment(store.data) {
                    Section {
                        Text("Din vægt har ændret sig \(num(a.kgPerWeek, 2)) kg om ugen. Ud fra det, du har spist, forbrænder du ca. \(num(a.observed)) kcal om dagen.")
                        Button("Opdater mit kaloriemål") { store.data.profile.expenditureOffset = a.newOffset; store.repairPlan() }
                    } header: { Text("Dit mål kan gøres mere præcist") }
                }
                weekSection
                Section {
                    Button {
                        UIPasteboard.general.string = WeekSummary.text(data: store.data, now: store.today, stepsPerDay: store.data.profile.stepsPerDay, sleepHours: store.health.sleepHours)
                        store.notice = "Ugens tal er kopieret. Sæt dem ind i chatten med din coach."
                    } label: { Label("Kopiér ugens tal til coachen", systemImage: "doc.on.doc") }
                } footer: { Text("Vægt, fedtprocent, talje, kalorier, protein, træning, skridt og søvn som tekst. Billeder er ikke med.") }
                strengthSection
                HealthProgress()
                Section("Alle målinger") {
                    let list = sorted.reversed() as [Measurement]
                    ForEach(list) { m in
                        let more = [m.fatPercent.map { "\(num($0, 1)) % fedt" }, m.muscleKg.map { "\(num($0, 1)) kg muskler" }, m.waistCm.map { "\(num($0, 1)) cm talje" }, m.widestCm.map { "\(num($0, 1)) cm bredest" },
                                    m.fromHealth == true ? "fra Apple Health" : nil].compactMap { $0 }
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(dayHeading(m.date))
                                if !more.isEmpty { Text(more.joined(separator: ", ")).font(.caption).foregroundStyle(Theme.steel) }
                            }
                            Spacer()
                            Text("\(num(m.weight, 1)) kg").monospacedDigit()
                        }
                        .deleteDisabled(list.count < 2)
                    }
                    .onDelete { idx in
                        let ids = Set(idx.map { list[$0].id })
                        if store.data.measurements.count - ids.count >= 1 { store.data.measurements.removeAll { ids.contains($0.id) } }
                    }
                }
            }
            .screen().navigationTitle("Fremgang").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $adding) { NewMeasurement() }
        }
    }

    @ViewBuilder private var weekSection: some View {
        let cal = Calendar.current
        let days = (1...7).compactMap { cal.date(byAdding: .day, value: -$0, to: store.today) }
        let logged = days.map { store.eaten(on: $0) }.filter { $0.kcal > 0 }
        if !logged.isEmpty {
            Section {
                HStack {
                    Stat(value: num(logged.reduce(0) { $0 + $1.kcal } / Double(logged.count)), label: "kcal i snit")
                    Stat(value: "\(num(logged.reduce(0) { $0 + $1.protein } / Double(logged.count))) g", label: "protein i snit")
                    Stat(value: "\(logged.count) af 7", label: "dage logget")
                }
            } header: { Text("De sidste 7 dage") }
        }
    }

    @ViewBuilder private var strengthSection: some View {
        let ids = Set(store.data.workouts.flatMap { $0.exercises.map(\.exerciseID) })
        let options = store.allExercises.filter { ids.contains($0.id) && $0.kind == .weight && !$0.isDistance }
        if !options.isEmpty {
            let current = options.first { $0.id == exerciseID } ?? options[0]
            let hist = Training.history(current.id, in: store.data.workouts)
            Section {
                Picker("Øvelse", selection: Binding(get: { current.id }, set: { exerciseID = $0 })) {
                    ForEach(options) { Text($0.name).tag($0.id) }
                }
                TrendChart(points: hist.map { Point(date: $0.date, value: Training.oneRepMax($0.best)) }, unit: "kg", color: Theme.accent)
                if let last = hist.last { LabeledContent("Bedste sæt sidst", value: setText(last.best, .weight)) }
            } header: { Text("Styrke") } footer: { Text("Grafen viser din anslåede maks. for én gentagelse, regnet ud fra dit bedste sæt.") }
        }
    }
}

struct NewMeasurement: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now
    @State private var weight: Double?
    @State private var fat: Double?
    @State private var muscle: Double?
    @State private var waist: Double?
    @State private var widest: Double?
    @State private var visceral: Double?
    @FocusState private var focus: InputField?
    var body: some View {
        let problem = MeasurementFields.problem(weight: weight, fat: fat, muscle: muscle)
        NavigationStack {
            Form {
                Section {
                    MeasurementFields(date: $date, weight: $weight, fat: $fat, muscle: $muscle, waist: $waist, widest: $widest, visceral: $visceral, focus: $focus,
                                      help: "Mål på samme vægt, på samme tidspunkt og fastende. Så kan tallene sammenlignes.", previous: store.data.measurements)
                } footer: {
                    Text("De grå tal er fra sidste måling. Dem, du ikke skriver, bliver ikke gemt.")
                }
            }
            .screen().keyboardDone().numberKeyboard($focus, order: MeasurementFields.order)
            .navigationTitle("Ny måling").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuller") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gem") {
                        if let w = weight {
                            var m = Measurement(date: date, weight: w, fatPercent: fat, muscleKg: muscle, waistCm: waist, visceralFat: visceral)
                            m.widestCm = widest
                            store.data.measurements.append(m)
                            store.repairPlan()
                            dismiss()
                        }
                    }
                    .disabled(problem != nil)
                }
            }
        }
    }
}
