import SwiftUI
import FormKit

func setText(_ s: SetLog, _ kind: Exercise.Kind) -> String {
    switch kind {
    case .weight: "\(num(s.weight, 2)) kg x \(s.reps)"
    case .body: s.weight > 0 ? "+\(num(s.weight, 2)) kg x \(s.reps)" : "\(s.reps)"
    case .seconds: "\(s.reps) sek"
    case .minutes: "\(s.reps) min"
    }
}

struct TrainingView: View {
    @Environment(Store.self) private var store
    @State private var showActive = false

    private func begin(_ w: Workout) { store.start(w); showActive = true }

    var body: some View {
        let program = store.catalog.program(named: Training.defaultProgram)
        let next = Training.nextTemplate(program, workouts: store.data.workouts)
        let active = store.data.activeWorkout != nil
        NavigationStack {
            List {
                if active {
                    Section {
                        Button("Fortsæt træningen") { showActive = true }.buttonStyle(BigButton())
                            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    }
                } else if let next {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(next.name).font(.wide(.title2)).foregroundStyle(Theme.ink)
                            ForEach(next.items, id: \.exerciseID) { i in
                                let e = store.exercise(i.exerciseID)
                                HStack {
                                    Text(e.name)
                                    Spacer()
                                    Text("\(i.sets) x \(i.low)-\(i.high)" + (e.kind == .seconds ? " sek" : e.isDistance ? " længder" : "")).foregroundStyle(Theme.steel).monospacedDigit()
                                }
                                .font(.subheadline)
                            }
                            Button("Start træning") { begin(Training.workout(from: next, data: store.data)) }.buttonStyle(BigButton())
                        }
                        .padding(.vertical, 6)
                    } header: { Text("Næste i dit program") } footer: {
                        Text("Vægtene er sat ud fra sidste gang. Når du rammer det højeste antal gentagelser i alle sæt, lægger appen lidt på næste gang.")
                    }
                }
                if !active {
                    Section {
                        ForEach(program.filter { $0.id != next?.id }) { t in
                            Button(t.name) { begin(Training.workout(from: t, data: store.data)) }
                        }
                        Button("Egen træning uden program") { begin(Workout(name: "Egen træning")) }
                    } header: { Text("Eller vælg selv") } footer: {
                        Text("Programmet \(Training.defaultProgram): tre gange styrke og én løbetur om ugen. Pres, skulder og knæ stiger langsomt i vægt, så start let.")
                    }
                }
                if !active {
                    Section {
                        ForEach(store.catalog.program(named: Training.mobilityProgram)) { t in
                            Button { begin(Training.workout(from: t, data: store.data)) } label: { Label(t.name, systemImage: "figure.flexibility") }
                        }
                    } header: { Text("Bevægelighed") } footer: { Text("Ca. 15 minutter. God på hviledage og efter løb.") }
                }
                Section {
                    NavigationLink { ExerciseGuide() } label: { Label("Øvelsesguide", systemImage: "figure.strengthtraining.traditional") }
                } footer: { Text("Animerede tegninger af alle øvelser med et teknikråd.") }
                Section("Historik") {
                    let done = store.data.workouts.sorted { $0.start > $1.start }
                    if done.isEmpty { Text("Dine træninger kommer her.").foregroundStyle(Theme.steel) }
                    ForEach(done) { w in
                        NavigationLink { WorkoutDetail(workout: w) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.name)
                                Text("\(dayHeading(w.start)) · \(w.doneSets) sæt" + (w.end.map { " · \(Int($0.timeIntervalSince(w.start) / 60)) min" } ?? ""))
                                    .font(.caption).foregroundStyle(Theme.steel)
                            }
                        }
                    }
                    .onDelete { idx in
                        let ids = Set(idx.map { done[$0].id })
                        store.data.workouts.removeAll { ids.contains($0.id) }
                    }
                }
            }
            .screen().navigationTitle("Træning")
            .fullScreenCover(isPresented: $showActive) { ActiveWorkoutView(initial: store.data.activeWorkout ?? Workout(name: "Egen træning")) }
        }
    }
}

/// Link til en instruktionsvideo på YouTube, hvis øvelsen har en.
struct VideoLink: View {
    let exerciseID: String
    @Environment(Store.self) private var store
    var body: some View {
        if let url = store.catalog.videos[exerciseID] {
            Link(destination: url) { Label("Se video", systemImage: "play.rectangle.fill").font(.footnote.weight(.semibold)) }
                .buttonStyle(.borderless).tint(Theme.red)
                .accessibilityHint("Åbner YouTube")
        }
    }
}

/// Alle øvelser med animation og teknik.
struct ExerciseGuide: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    var body: some View {
        List {
            ForEach(ExercisePicker.muscles, id: \.self) { m in
                let ex = store.catalog.exercises.filter { $0.muscle == m && (query.isEmpty || $0.name.localizedStandardContains(query)) }
                if !ex.isEmpty {
                    Section(m) {
                        ForEach(ex) { e in
                            HStack(alignment: .center, spacing: 14) {
                                FigureView(exerciseID: e.id).frame(width: 104)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(e.name).font(.headline).foregroundStyle(Theme.ink)
                                    Text(e.cue).font(.footnote).foregroundStyle(Theme.steel)
                                    VideoLink(exerciseID: e.id)
                                }
                            }
                        }
                    }
                }
            }
        }
        .screen().searchable(text: $query, prompt: "Søg øvelse")
        .navigationTitle("Øvelsesguide").navigationBarTitleDisplayMode(.inline)
    }
}

struct WorkoutDetail: View {
    let workout: Workout
    @Environment(Store.self) private var store
    var body: some View {
        List {
            ForEach(workout.exercises) { ex in
                let e = store.exercise(ex.exerciseID)
                Section(e.name) {
                    ForEach(Array(ex.sets.enumerated()), id: \.element.id) { n, s in
                        LabeledContent("Sæt \(n + 1)", value: setText(s, e.kind))
                    }
                }
            }
        }
        .screen().navigationTitle(workout.name).navigationBarTitleDisplayMode(.inline)
    }
}

struct ActiveWorkoutView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var restEnd: Date?
    @State private var lastExercise: String?
    @State private var picking = false
    @State private var ending = false
    @State private var nothingDone = false

    /// Skærmen arbejder på sin egen kopi, så rækkerne ikke forsvinder under den, når træningen gemmes eller slettes.
    @State private var current: Workout
    init(initial: Workout) { _current = State(initialValue: initial) }
    private var workout: Binding<Workout> { $current }
    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    private func range(_ id: String) -> String? {
        store.catalog.templates.first { $0.name == workout.wrappedValue.name }?.items.first { $0.exerciseID == id }
            .map { "\($0.low)-\($0.high)" }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(workout.exercises) { $ex in
                    let e = store.exercise(ex.exerciseID)
                    Section {
                        if FigureView.has(e.id) {
                            HStack(alignment: .center, spacing: 14) {
                                FigureView(exerciseID: e.id).frame(width: 96)
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(e.cue).font(.footnote).foregroundStyle(Theme.steel)
                                    VideoLink(exerciseID: e.id)
                                }
                            }
                        }
                        ForEach($ex.sets) { $set in
                            SetRow(number: (ex.sets.firstIndex { $0.id == set.id } ?? 0) + 1, set: $set, kind: e.kind) {
                                // Samme vægt i de næste sæt, så den kun skal skrives én gang.
                                if let i = ex.sets.firstIndex(where: { $0.id == set.id }) {
                                    for j in ex.sets.indices where j > i && ex.sets[j].weight == 0 && !ex.sets[j].done { ex.sets[j].weight = set.weight }
                                }
                                lastExercise = e.id
                                restEnd = e.restSeconds > 0 ? .now.addingTimeInterval(Double(e.restSeconds)) : nil
                            }
                        }
                        .onDelete { ex.sets.remove(atOffsets: $0) }
                        Button { ex.sets.append(ex.sets.last.map { SetLog(weight: $0.weight, reps: $0.reps) } ?? SetLog()) } label: {
                            Label("Tilføj sæt", systemImage: "plus")
                        }
                    } header: {
                        HStack {
                            Text(e.name).font(.headline).foregroundStyle(Theme.ink).textCase(nil)
                            Spacer()
                            Button(role: .destructive) { hideKeyboard(); let id = ex.id; current.exercises.removeAll { $0.id == id } } label: { Image(systemName: "trash") }
                                .accessibilityLabel("Fjern \(e.name)")
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: 3) {
                            if let last = Training.lastLog(ex.exerciseID, in: store.data.workouts) {
                                Text("Sidst: " + last.sets.filter(\.done).map { setText($0, e.kind) }.joined(separator: ", "))
                            }
                            if let r = range(ex.exerciseID) { Text("Mål: \(r) \(e.repUnit) pr. sæt") }
                            if !e.cue.isEmpty, !FigureView.has(e.id) { Text(e.cue) }
                        }
                    }
                }
                Section {
                    Button { picking = true } label: { Label("Tilføj øvelse", systemImage: "plus.circle.fill") }
                }
                Section("Note") {
                    TextField("Hvordan gik det?", text: workout.note, axis: .vertical)
                }
            }
            .screen().keyboardDone()
            .navigationTitle(workout.wrappedValue.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Skjul") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(workout.wrappedValue.name).font(.headline)
                        Text(workout.wrappedValue.start, style: .timer).font(.caption).monospacedDigit().foregroundStyle(Theme.steel)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Afslut") { ending = true }.fontWeight(.bold) }
            }
            .safeAreaInset(edge: .bottom) { restBar }
            .onChange(of: current) { _, new in if store.data.activeWorkout != nil { store.data.activeWorkout = new; showOnLockScreen() } }
            .onChange(of: restEnd) { showOnLockScreen() }
            .onAppear { showOnLockScreen() }
            .sheet(isPresented: $picking) {
                ExercisePicker { e in
                    workout.wrappedValue.exercises.append(ExerciseLog(exerciseID: e.id, sets: Training.freeSets(e.id, kind: e.kind, workouts: store.data.workouts)))
                    picking = false
                }
            }
            .confirmationDialog("Afslut træningen?", isPresented: $ending, titleVisibility: .visible) {
                Button("Gem træningen") {
                    hideKeyboard()
                    store.data.activeWorkout = current
                    if store.finishWorkout() { LiveWorkout.end(); dismiss() } else { nothingDone = true }
                }
                Button("Slet træningen", role: .destructive) { store.data.activeWorkout = nil; LiveWorkout.end(); dismiss() }
                Button("Fortsæt", role: .cancel) {}
            } message: { Text("Kun sæt med flueben bliver gemt.") }
            .alert("Sæt flueben ved mindst ét sæt, før du gemmer.", isPresented: $nothingDone) { Button("OK") {} }
        }
    }

    /// Låseskærmen viser det næste sæt, der mangler: først i den øvelse du er i gang med, ellers den første med sæt tilbage.
    private func showOnLockScreen() {
        guard store.data.activeWorkout != nil else { return }
        let open = current.exercises.filter { $0.sets.contains { !$0.done } }
        let rest = restEnd.flatMap { $0 > .now ? $0 : nil }
        guard let ex = open.first(where: { $0.exerciseID == lastExercise }) ?? open.first,
              let i = ex.sets.firstIndex(where: { !$0.done }) else {
            LiveWorkout.show(workout: current.name, start: current.start, exercise: "Alle sæt er lavet", detail: "Afslut træningen i appen", restEnd: rest)
            return
        }
        let e = store.exercise(ex.exerciseID)
        LiveWorkout.show(workout: current.name, start: current.start, exercise: e.name,
                         detail: "Sæt \(i + 1) af \(ex.sets.count) · " + setText(ex.sets[i], e.kind), restEnd: rest)
    }

    @ViewBuilder private var restBar: some View {
        if let end = restEnd {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                if end > ctx.date {
                    HStack {
                        Text("Pause").font(.headline)
                        Text(timerInterval: ctx.date...end, countsDown: true).font(.wide(.title3)).monospacedDigit()
                        Spacer()
                        Button("Spring over") { restEnd = nil }
                    }
                    .foregroundStyle(Theme.ink).tint(Theme.ink)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Theme.rail, in: RoundedRectangle(cornerRadius: 14)).padding(.horizontal, 14).padding(.bottom, 6)
                }
            }
        }
    }
}

struct SetRow: View {
    let number: Int
    @Binding var set: SetLog
    let kind: Exercise.Kind
    let onDone: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)").font(.wide(.subheadline)).foregroundStyle(Theme.steel).frame(width: 22, alignment: .leading)
            if kind == .weight || kind == .body {
                box(NumberInput(value: Binding(get: { set.weight == 0 ? nil : set.weight }, set: { set.weight = $0 ?? 0 }), decimals: 2), width: 72)
                    .accessibilityLabel("Vægt i kilo, sæt \(number)")
                Text(kind == .body ? "kg ekstra" : "kg").font(.footnote).foregroundStyle(Theme.steel)
                Text("x").foregroundStyle(Theme.steel)
            }
            box(NumberInput(value: Binding(get: { set.reps == 0 ? nil : Double(set.reps) }, set: { set.reps = Int($0 ?? 0) }), decimals: 0), width: 54)
                .accessibilityLabel("\(kind == .seconds ? "Sekunder" : kind == .minutes ? "Minutter" : "Gentagelser"), sæt \(number)")
            if kind == .seconds { Text("sek").font(.footnote).foregroundStyle(Theme.steel) }
            if kind == .minutes { Text("min").font(.footnote).foregroundStyle(Theme.steel) }
            Spacer()
            Button {
                set.done.toggle()
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                if set.done { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); onDone() }
            } label: {
                Image(systemName: set.done ? "checkmark.circle.fill" : "circle").font(.system(size: 30))
                    .foregroundStyle(set.done ? Theme.green : Theme.steel).frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless).accessibilityLabel(set.done ? "Sæt \(number) er lavet" : "Markér sæt \(number) som lavet")
        }
    }
    private func box(_ v: some View, width: CGFloat) -> some View {
        v.font(.body.weight(.semibold)).monospacedDigit().padding(.horizontal, 8).frame(width: width, height: 40)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct ExercisePicker: View {
    let onPick: (Exercise) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var creating = false
    @State private var name = ""
    @State private var muscle = "Bryst"
    @State private var kind = Exercise.Kind.weight
    static let muscles = ["Bryst", "Ryg", "Ben", "Skuldre", "Arme", "Mave", "Kondi", "Bevægelighed"]
    var body: some View {
        NavigationStack {
            List {
                ForEach(Self.muscles, id: \.self) { m in
                    let ex = store.allExercises.filter { $0.muscle == m && (query.isEmpty || $0.name.localizedStandardContains(query)) }
                    if !ex.isEmpty { Section(m) { ForEach(ex) { e in Button(e.name) { onPick(e) }.foregroundStyle(Theme.ink) } } }
                }
                Section { Button("Opret egen øvelse") { name = query; creating = true } }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Søg øvelse")
            .navigationTitle("Vælg øvelse").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuller") { dismiss() } } }
            .sheet(isPresented: $creating) {
                NavigationStack {
                    Form {
                        TextField("Navn", text: $name)
                        Picker("Muskelgruppe", selection: $muscle) { ForEach(Self.muscles, id: \.self) { Text($0) } }
                        Picker("Måles i", selection: $kind) {
                            Text("Kilo og gentagelser").tag(Exercise.Kind.weight)
                            Text("Gentagelser med kropsvægt").tag(Exercise.Kind.body)
                            Text("Sekunder").tag(Exercise.Kind.seconds)
                            Text("Minutter").tag(Exercise.Kind.minutes)
                        }
                    }
                    .navigationTitle("Egen øvelse").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Annuller") { creating = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Gem") {
                                let e = Exercise(id: "egen-" + UUID().uuidString, name: name.trimmingCharacters(in: .whitespaces), muscle: muscle, kind: kind)
                                store.data.customExercises.append(e)
                                creating = false
                                onPick(e)
                            }
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }
}
