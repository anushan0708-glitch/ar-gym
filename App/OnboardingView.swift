import SwiftUI
import FormKit

/// Felterne til en måling. Bruges ved start og under Fremgang.
struct MeasurementFields: View {
    @Binding var date: Date
    @Binding var weight: Double?
    @Binding var fat: Double?
    @Binding var muscle: Double?
    @Binding var waist: Double?
    var widest: Binding<Double?>? = nil
    @Binding var visceral: Double?
    var focus: FocusState<InputField?>.Binding
    /// Står under vægten, så længe der ikke er en fejl.
    let help: String
    /// Tidligere målinger. Det seneste tal vises gråt i feltet.
    var previous: [Measurement] = []
    static let order: [InputField] = [.weight, .fat, .muscle, .waist, .widest, .visceral]

    private func last(_ value: (Measurement) -> Double?) -> String {
        previous.sorted { $0.date > $1.date }.lazy.compactMap(value).first.map { plain($0, 1) } ?? "0"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NumberField(title: "Vægt", value: $weight, unit: "kg", prompt: last(\.weight), focus: focus, field: .weight)
            if let e = Self.weightError(weight) { FieldError(text: e, typing: focus.wrappedValue == .weight) }
            else { Text(weight == nil ? "Skriv vægten. " + help : help).font(.footnote).foregroundStyle(Theme.steel) }
        }
        VStack(alignment: .leading, spacing: 6) {
            NumberField(title: "Fedtprocent", value: $fat, unit: "%", prompt: last(\.fatPercent), focus: focus, field: .fat)
            if let e = Self.fatError(fat) { FieldError(text: e, typing: focus.wrappedValue == .fat) }
        }
        VStack(alignment: .leading, spacing: 6) {
            NumberField(title: "Muskelmasse", value: $muscle, unit: "kg", prompt: last(\.muscleKg), focus: focus, field: .muscle)
            if let e = Self.muscleError(muscle, weight: weight) { FieldError(text: e, typing: focus.wrappedValue == .muscle) }
        }
        NumberField(title: "Livvidde ved navlen", value: $waist, unit: "cm", prompt: last(\.waistCm), focus: focus, field: .waist)
        if let widest {
            NumberField(title: "Bredeste sted om maven", value: widest, unit: "cm", prompt: last(\.widestCm), focus: focus, field: .widest)
        }
        NumberField(title: "Visceralt fedt", value: $visceral, unit: "niveau", prompt: last(\.visceralFat), focus: focus, field: .visceral)
        DatePicker("Dato", selection: $date, in: ...Date.now, displayedComponents: .date)
    }
    private static func weightError(_ w: Double?) -> String? {
        w.flatMap { (30...300).contains($0) ? nil : "Vægten skal være mellem 30 og 300 kg." }
    }
    private static func fatError(_ f: Double?) -> String? {
        f.flatMap { (3...60).contains($0) ? nil : "Fedtprocenten skal være mellem 3 og 60." }
    }
    private static func muscleError(_ m: Double?, weight: Double?) -> String? {
        guard let m, let w = weight, m >= w else { return nil }
        return "Muskelmassen kan ikke være højere end vægten."
    }
    static func problem(weight: Double?, fat: Double?, muscle: Double?) -> String? {
        weight == nil ? "Skriv vægten." : weightError(weight) ?? fatError(fat) ?? muscleError(muscle, weight: weight)
    }
}

/// Fejl lige under feltet. Bliver først rød, når man er færdig med at skrive i feltet.
struct FieldError: View {
    let text: String
    let typing: Bool
    var body: some View { Text(text).font(.footnote).foregroundStyle(typing ? Theme.steel : Theme.red) }
}

struct OnboardingView: View {
    @Environment(Store.self) private var store
    @State private var p = Profile.standard
    @State private var height: Double? = 180
    @State private var birthYear: Double? = 1995
    @State private var date = Date.now
    @State private var weight: Double?
    @State private var fat: Double?
    @State private var muscle: Double?
    @State private var waist: Double?
    @State private var visceral: Double?
    @State private var showResult = false
    @FocusState private var focus: InputField?

    private var year: Int { Calendar.current.component(.year, from: .now) }
    private var heightError: String? {
        if let h = height, (120...230).contains(h) { nil } else { "Skriv højden i cm." }
    }
    private var birthYearError: String? {
        if let b = birthYear, (1930...Double(year - 13)).contains(b) { nil } else { "Skriv fødselsåret med fire cifre." }
    }
    private var problem: String? {
        birthYearError ?? heightError ?? MeasurementFields.problem(weight: weight, fat: fat, muscle: muscle)
    }
    private var measurement: Measurement? {
        weight.map { Measurement(date: date, weight: $0, fatPercent: fat, muscleKg: muscle, waistCm: waist, visceralFat: visceral) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("AR Gym").font(.wide(.largeTitle, .black)).foregroundStyle(Theme.ink)
                        Text("Skriv dagens måling ind. Så regner appen dit kaloriemål ud og laver en madplan.")
                            .foregroundStyle(Theme.steel)
                    }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 12, trailing: 16))
                }
                Section("Om dig") {
                    TextField("Navn", text: $p.name)
                    Picker("Køn", selection: $p.sex) { ForEach(Sex.allCases, id: \.self) { Text($0.title).tag($0) } }
                    VStack(alignment: .leading, spacing: 6) {
                        NumberField(title: "Fødselsår", value: $birthYear, decimals: 0, focus: $focus, field: .birthYear)
                        if let birthYearError { FieldError(text: birthYearError, typing: focus == .birthYear) }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        NumberField(title: "Højde", value: $height, unit: "cm", focus: $focus, field: .height)
                        if let heightError { FieldError(text: heightError, typing: focus == .height) }
                    }
                }
                Section("Måling") {
                    MeasurementFields(date: $date, weight: $weight, fat: $fat, muscle: $muscle, waist: $waist, visceral: $visceral, focus: $focus,
                                      help: "Kun vægten er nødvendig. Med fedtprocent bliver kaloriemålet mere præcist.")
                }
                Section("Hverdag og træning") {
                    Picker("Arbejde", selection: $p.job) { ForEach(Job.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Stepper("Træner \(p.trainingDays) \(p.trainingDays == 1 ? "dag" : "dage") om ugen", value: $p.trainingDays, in: 0...7)
                }
                Section {
                    Picker("Mål", selection: $p.goal) { ForEach(Goal.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.inline).labelsHidden()
                } header: { Text("Mål") } footer: { Text(p.goal.detail) }
                FoodWishes(profile: $p)
                Section {
                    Button("Beregn mit mål") { showResult = true }.buttonStyle(BigButton()).disabled(problem != nil)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                } footer: { if let problem { Text(problem) } }
            }
            .screen().keyboardDone().numberKeyboard($focus, order: [.birthYear, .height] + MeasurementFields.order)
            .navigationTitle("Kom i gang").navigationBarTitleDisplayMode(.inline)
            .onChange(of: height) { _, h in if let h { p.heightCm = h } }
            .onChange(of: birthYear) { _, b in if let b { p.birthYear = Int(b) } }
            .navigationDestination(isPresented: $showResult) {
                if let m = measurement {
                    ResultView(profile: p, measurement: m) {
                        store.data.profile = p
                        store.data.measurements.append(m)
                        store.data.onboarded = true
                        store.makePlan()
                    }
                }
            }
        }
    }
}

struct ResultView: View {
    let profile: Profile
    let measurement: Measurement
    let start: () -> Void
    var body: some View {
        let t = Energy.targets(measurement, profile)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(num(t.kcal)).font(.system(size: 64, weight: .black)).fontWidth(.expanded).foregroundStyle(Theme.ink)
                    Text("kalorier om dagen").font(.headline)
                }
                .card()
                TargetExplanation(t: t, profile: profile, measurement: measurement).card()
                Text("Tallene er vejledende og ikke lægelig rådgivning. Tal med din læge først, hvis du har en sygdom, tager medicin eller har haft en spiseforstyrrelse.")
                    .font(.footnote).foregroundStyle(Theme.steel)
                Button("Kom i gang", action: start).buttonStyle(BigButton())
            }
            .padding(16)
        }
        .background(Theme.bg).navigationTitle("Dit mål").navigationBarTitleDisplayMode(.inline)
    }
}

struct TargetExplanation: View {
    let t: Targets
    let profile: Profile
    let measurement: Measurement
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Stat(value: "\(num(t.protein)) g", label: "Protein")
                Stat(value: "\(num(t.carbs)) g", label: "Kulhydrat")
                Stat(value: "\(num(t.fat)) g", label: "Fedt")
            }
            Divider()
            row("Hvilestofskifte", "\(num(t.restingKcal)) kcal")
            row("Forbrug med arbejde og træning", "\(num(t.expenditure)) kcal")
            row(profile.goal.title, "\(num(t.kcal)) kcal")
            Text(t.usesFatPercent
                 ? "Regnet ud fra din fedtfri masse på \(num(measurement.leanKg ?? 0, 1)) kg."
                 : "Regnet ud fra vægt, højde og alder. Tilføj fedtprocent for et mere præcist tal.")
                .font(.footnote).foregroundStyle(Theme.steel)
            if profile.useSteps ?? true, let s = profile.stepsPerDay {
                Text("Din daglige aktivitet er regnet ud fra dit gennemsnit på \(num(s)) skridt om dagen i Apple Health.").font(.footnote).foregroundStyle(Theme.steel)
            }
            if let note = t.safetyNote { Text(note).font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink) }
            if let w = profile.cheatWeekday, profile.cheatExtra > 0 {
                Text("Cheat meal om \(weekdayName(w))en: \(num(Energy.dayKcal(t, profile, on: nextDate(weekday: w)))) kcal den dag og lidt mindre de andre dage. Ugen går op.")
                    .font(.footnote).foregroundStyle(Theme.steel)
            }
        }
    }
    private func row(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).monospacedDigit().fontWeight(.semibold) }.font(.subheadline)
    }
    private func nextDate(weekday: Int) -> Date {
        Calendar.current.nextDate(after: .now, matching: DateComponents(weekday: weekday), matchingPolicy: .nextTime) ?? .now
    }
}

/// Køkkener, allergier og fravalg.
struct FoodWishes: View {
    @Binding var profile: Profile
    @Environment(Store.self) private var store
    static let groups = [("beef", "Oksekød"), ("pork", "Svinekød"), ("lamb", "Lam"), ("chicken", "Kylling og kalkun"),
                         ("fish", "Fisk"), ("shellfish", "Skaldyr"), ("egg", "Æg"), ("nuts", "Nødder")]
    private var fitting: Int {
        store.catalog.recipes.filter { profile.cuisines.contains($0.cuisine) && $0.items(for: profile) != nil }.count
    }
    private var thinSlots: [MealSlot] {
        MealSlot.allCases.filter { s in
            store.catalog.recipes.filter { $0.slots.contains(s) && profile.cuisines.contains($0.cuisine) && $0.items(for: profile) != nil }.count < 3
        }
    }
    var body: some View {
        Section {
            ForEach(Cuisine.allCases) { c in
                Toggle(c.title, isOn: Binding(get: { profile.cuisines.contains(c) },
                                              set: { if $0 { profile.cuisines.insert(c) } else if profile.cuisines.count > 1 { profile.cuisines.remove(c) } }))
            }
        } header: { Text("Køkkener") }
        Section {
            NavigationLink {
                DislikeList(profile: $profile, liking: true)
            } label: {
                LabeledContent("Favoritter", value: (profile.liked ?? []).isEmpty ? "Ingen" : "\((profile.liked ?? []).count) valgt")
            }
        } footer: { Text("Retter med dine favoritter kommer oftere i madplanen.") }
        Section {
            NavigationLink {
                DislikeList(profile: $profile)
            } label: {
                LabeledContent("Kan ikke lide", value: profile.disliked.isEmpty ? "Ingen fravalg" : "\(profile.disliked.count) fravalgt")
            }
            NavigationLink {
                AllergenList(profile: $profile)
            } label: {
                LabeledContent("Allergier", value: profile.allergens.isEmpty ? "Ingen" : profile.allergens.sorted().joined(separator: ", "))
            }
        } header: { Text("Mad du undgår") } footer: {
            if thinSlots.isEmpty {
                Text("\(fitting) af \(store.catalog.recipes.count) retter passer til dig.")
            } else {
                Text("Der er for få retter til \(thinSlots.map { $0.title.lowercased() }.joined(separator: " og ")). Fjern et fravalg, eller vælg flere køkkener.")
                    .foregroundStyle(Theme.ink)
            }
        }
    }
}

struct DislikeList: View {
    @Binding var profile: Profile
    var liking = false
    @Environment(Store.self) private var store
    @State private var query = ""
    private func toggle(_ key: String) -> Binding<Bool> {
        liking
            ? Binding(get: { profile.liked?.contains(key) ?? false },
                      set: { var l = profile.liked ?? []; if $0 { l.insert(key); profile.disliked.remove(key) } else { l.remove(key) }; profile.liked = l })
            : Binding(get: { profile.disliked.contains(key) },
                      set: { if $0 { profile.disliked.insert(key); profile.liked?.remove(key) } else { profile.disliked.remove(key) } })
    }
    var body: some View {
        let items = store.catalog.ingredients.filter { !$0.pantry || $0.aisle == "Krydderier" }
            .filter { query.isEmpty || $0.name.localizedStandardContains(query) }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        List {
            if query.isEmpty {
                Section("Hele grupper") {
                    ForEach(FoodWishes.groups, id: \.0) { g in Toggle(g.1, isOn: toggle("gruppe:" + g.0)) }
                }
            }
            Section("Råvarer") { ForEach(items) { i in Toggle(i.name, isOn: toggle(i.id)) } }
        }
        .searchable(text: $query, prompt: "Søg råvare")
        .navigationTitle(liking ? "Favoritter" : "Kan ikke lide").navigationBarTitleDisplayMode(.inline)
    }
}

struct AllergenList: View {
    @Binding var profile: Profile
    var body: some View {
        List {
            Section {
                ForEach(Catalog.allergenNames, id: \.self) { a in
                    Toggle(a.capitalized, isOn: Binding(get: { profile.allergens.contains(a) },
                                                         set: { if $0 { profile.allergens.insert(a) } else { profile.allergens.remove(a) } }))
                }
            } footer: {
                Text("Retter med disse allergener kommer ikke i din madplan. Allergenerne er sat pr. råvare ud fra typiske varer, og mad, du selv logger eller scanner, bliver ikke tjekket. Læs altid varedeklarationen.")
            }
        }
        .navigationTitle("Allergier").navigationBarTitleDisplayMode(.inline)
    }
}
