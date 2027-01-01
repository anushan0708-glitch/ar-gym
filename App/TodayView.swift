import SwiftUI
import FormKit

struct TodayView: View {
    @Environment(Store.self) private var store
    @Binding var tab: AppTab
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var adding: MealSlot?
    @State private var showProfile = false
    @State private var takingPhotos = false
    @State private var checking = false
    /// Mellemmåltidet står efter morgenmaden, så det er nemt at finde midt på dagen.
    static let slotOrder: [MealSlot] = [.breakfast, .snack, .lunch, .dinner]

    /// Dagens mål for fibre i gram.
    static let fiberGoal = 30.0

    private var isToday: Bool { sameDay(day, store.today) }
    private func move(_ by: Int) { day = Calendar.current.date(byAdding: .day, value: by, to: day) ?? day }

    var body: some View {
        let entries = store.entries(on: day)
        let eaten = store.eaten(on: day)
        let goal = store.goal(on: day)
        NavigationStack {
            List {
                Section {
                    summary(eaten: eaten, goal: goal, entries: entries)
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                if isToday, let steps = shownSteps {
                    Section {
                        StepsBar(steps: steps, goal: store.data.profile.stepGoal ?? 10_000)
                            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                    }
                }
                if isToday { trainingRow; photoRow; HealthToday() }
                Section {
                    Button { checking = true } label: {
                        HStack {
                            BadgeIcon(systemName: "magnifyingglass")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tjek en vare").foregroundStyle(Theme.ink)
                                Text("Se kalorier og protein, før du køber eller spiser.").font(.caption).foregroundStyle(Theme.steel)
                            }
                        }
                    }
                }
                ForEach(Self.slotOrder) { slot in
                    let mine = entries.filter { $0.slot == slot }
                    Section {
                        ForEach(mine) { e in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.name)
                                    if !e.amount.isEmpty { Text(e.amount).font(.caption).foregroundStyle(Theme.steel) }
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(num(e.macros.kcal)) kcal").monospacedDigit()
                                    Text("\(num(e.macros.protein)) g protein").font(.caption).foregroundStyle(Theme.steel)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                        .onDelete { idx in
                            let ids = Set(idx.map { mine[$0].id })
                            store.data.entries.removeAll { ids.contains($0.id) }
                        }
                        if let m = store.planned(on: day, slot), !store.isLogged(m), let r = store.catalog.recipe(m.recipeID) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Fra madplanen").font(.caption).foregroundStyle(Theme.steel)
                                    Text(r.name)
                                    Text("\(num(r.macros(for: store.data.profile, scale: m.scale).kcal)) kcal").font(.caption).foregroundStyle(Theme.steel)
                                }
                                Spacer()
                                Button("Spist") { store.log(m) }.buttonStyle(.bordered).tint(Theme.accent)
                            }
                        }
                        Button { adding = slot } label: { Label { Text("Tilføj mad") } icon: { BadgeIcon(systemName: "plus") } }
                    } header: {
                        HStack {
                            Text(slot.title)
                            Spacer()
                            Text("\(num(mine.reduce(0) { $0 + $1.macros.kcal })) kcal").monospacedDigit()
                        }
                    }
                }
            }
            .screen().refreshable { await store.refreshHealth() }
            .navigationTitle(isToday ? "I dag" : dayHeading(day)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { move(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Dagen før")
                    Button { move(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Dagen efter").disabled(isToday)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !isToday { Button("I dag") { day = Calendar.current.startOfDay(for: store.today) } }
                    Button { showProfile = true } label: { Image(systemName: "person.crop.circle") }.accessibilityLabel("Profil")
                }
            }
            .sheet(item: $adding) { slot in AddFoodView(slot: slot, day: day) }
            .sheet(isPresented: $checking) { AddFoodView(slot: MealSlot.suggested(at: store.stamp(for: day)), day: day, check: true) }
            .sheet(isPresented: $showProfile) { ProfileView() }
            .onChange(of: store.today) { old, new in
                if sameDay(day, old), !sameDay(old, new) { day = Calendar.current.startOfDay(for: new) }
            }
        }
    }

    /// Dagens skridt fra Apple Health. Med -demo vises et prøvetal, fordi simulatoren ingen skridt har.
    private var shownSteps: Double? {
        if ProcessInfo.processInfo.arguments.contains("-demo") { return 6420 }
        return store.data.profile.healthConnected == true ? store.health.steps : nil
    }
    private func summary(eaten: Macros, goal: Double, entries: [FoodEntry]) -> some View {
        let left = goal - eaten.kcal
        let t = store.targets
        let units = store.units(on: day), week = store.weekUnits(day)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(num(abs(left))).font(.system(size: 54, weight: .black)).fontWidth(.expanded).monospacedDigit()
                    .foregroundStyle(left < -50 ? Theme.red : Theme.ink).contentTransition(.numericText()).minimumScaleFactor(0.6).lineLimit(1)
                Text(left >= 0 ? "kalorier tilbage" : "kalorier over målet").font(.headline)
            }
            .accessibilityElement(children: .combine)
            Tape(plates: MealSlot.allCases.map { s in (s, entries.filter { $0.slot == s }.reduce(0) { $0 + $1.macros.kcal }) }, goal: goal)
            HStack {
                Text("Spist \(num(eaten.kcal)) kcal"); Spacer(); Text("Dagens mål \(num(goal)) kcal")
            }
            .font(.footnote).foregroundStyle(Theme.steel).monospacedDigit()
            if let t {
                // Ved stor tekst står de tre under hinanden.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { macroBars(eaten, t) }
                    VStack(spacing: 12) { macroBars(eaten, t) }
                }
                MacroBar(title: "Fibre", value: eaten.fiber, goal: Self.fiberGoal, color: Theme.ink)
            }
            if store.isCheatDay(day) {
                Label("Cheat meal i dag. Kalorierne er sat af i ugens budget.", systemImage: "star.fill")
                    .font(.footnote).foregroundStyle(Theme.ink)
            }
            if store.data.profile.drinksAlcohol == true, units > 0 || week > 0 {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Genstande: \(num(units, 1)) i dag, \(num(week, 1)) i denne uge").font(.footnote.weight(.semibold))
                    if week > 10 || units > 4 {
                        Text("Sundhedsstyrelsen anbefaler højst 10 om ugen og højst 4 på samme dag (12 g alkohol pr. genstand).").font(.footnote).foregroundStyle(Theme.steel)
                    }
                }
            }
        }
        .card()
    }

    @ViewBuilder private func macroBars(_ eaten: Macros, _ t: Targets) -> some View {
        MacroBar(title: "Protein", value: eaten.protein, goal: t.protein, color: Theme.blue)
        MacroBar(title: "Kulhydrat", value: eaten.carbs, goal: t.carbs, color: Theme.yellow)
        MacroBar(title: "Fedt", value: eaten.fat, goal: t.fat, color: Theme.green)
    }

    /// Vises kun, når der er gået 14 dage siden sidste billeder (eller der ingen er).
    @ViewBuilder private var photoRow: some View {
        if PhotoStore.shared.isDue {
            Section {
                Button { takingPhotos = true } label: {
                    HStack {
                        BadgeIcon(systemName: "camera.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tid til nye billeder").foregroundStyle(Theme.ink)
                            Text("Forfra, fra siden og bagfra. Samme lys og sted som sidst.").font(.caption).foregroundStyle(Theme.steel)
                        }
                    }
                }
            }
            .fullScreenCover(isPresented: $takingPhotos) { PhotoLock(closable: true) { PhotoCaptureFlow() } }
        }
    }

    @ViewBuilder private var trainingRow: some View {
        let done = store.data.workouts.last { sameDay($0.start, store.today) }
        let next = Training.nextTemplate(store.catalog.program(named: Training.defaultProgram), workouts: store.data.workouts)
        Section {
            Button { tab = .training } label: {
                HStack {
                    Image(systemName: done != nil ? "checkmark.circle.fill" : "dumbbell.fill").foregroundStyle(done != nil ? Theme.green : Theme.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        if store.data.activeWorkout != nil {
                            Text("Træning i gang").foregroundStyle(Theme.ink)
                            Text("Fortsæt, hvor du slap").font(.caption).foregroundStyle(Theme.steel)
                        } else if let done {
                            Text("Trænet i dag: \(done.name)").foregroundStyle(Theme.ink)
                            Text("\(done.doneSets) sæt").font(.caption).foregroundStyle(Theme.steel)
                        } else {
                            Text("Næste træning: \(next?.name ?? "Vælg selv")").foregroundStyle(Theme.ink)
                            Text("Tryk for at starte").font(.caption).foregroundStyle(Theme.steel)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
            }
        }
    }
}
