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

/// Sæt i kort form, fx "4 x 8, 65 kg". Sæt, der ikke er ens, står hver for sig.
func groupText(_ g: (count: Int, set: SetLog), _ kind: Exercise.Kind) -> String {
    guard g.count > 1 else { return setText(g.set, kind) }
    return switch kind {
    case .weight, .body: "\(g.count) x \(g.set.reps)" + (g.set.weight > 0 ? ", \(kind == .body ? "+" : "")\(num(g.set.weight, 2)) kg" : "")
    case .seconds: "\(g.count) x \(g.set.reps) sek"
    case .minutes: "\(g.count) x \(g.set.reps) min"
    }
}
/// Hele minutter fra start til slut, mindst 1.
func minutes(_ w: Workout) -> Int? { w.end.map { max(1, Int(($0.timeIntervalSince(w.start) / 60).rounded())) } }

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
                        Text(next.name).font(.wide(.title2)).foregroundStyle(Theme.ink)
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        Button("Start træning") { begin(Training.workout(from: next, data: store.data)) }.buttonStyle(BigButton())
                            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    } header: { Text("Næste i dit program") }
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(next.items, id: \.exerciseID) { i in
                                let e = store.exercise(i.exerciseID)
                                HStack {
                                    Text(e.name)
                                    Spacer()
                                    Text("\(i.sets) x \(i.low)-\(i.high)" + (e.kind == .seconds ? " sek" : e.isDistance ? " længder" : "")).foregroundStyle(Theme.steel).monospacedDigit()
                                }
                                .font(.subheadline)
                            }
                        }
                        .padding(.vertical, 6)
                    } footer: {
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
                    } footer: { Text("Ca. 15 minutter. God på hviledage og efter løb.") }
                }
                Section {
                    NavigationLink { ExerciseGuide() } label: { Label("Øvelsesguide", systemImage: "figure.strengthtraining.traditional") }
                } footer: { Text("Animerede tegninger af alle øvelser med et teknikråd.") }
                Section("Historik") {
                    let done = store.data.workouts.sorted { $0.start > $1.start }
                    if done.isEmpty { Text("Dine træninger kommer her.").foregroundStyle(Theme.steel) }
                    ForEach(done) { w in
                        NavigationLink { WorkoutDetail(workout: w) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(w.name)
                                    Text(dayHeading(w.start)).font(.caption).foregroundStyle(Theme.steel)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(w.doneSets) sæt").monospacedDigit()
                                    if let m = minutes(w) { Text("\(m) min").font(.caption).foregroundStyle(Theme.steel) }
                                }
                            }
                        }
                    }
                    .onDelete { idx in
                        let ids = Set(idx.map { done[$0].id })
                        store.data.workouts.removeAll { ids.contains($0.id) }
                    }
                }
            }
            .screen().navigationTitle("Træning").navigationBarTitleDisplayMode(.inline)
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
            Link(destination: url) {
                Label("Se video", systemImage: "play.rectangle.fill").font(.footnote.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle())
            }
                .buttonStyle(.borderless).tint(Theme.accent)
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
            Section {
                LabeledContent("Dato", value: dayHeading(workout.start))
                if let m = minutes(workout) { LabeledContent("Varighed", value: "\(m) min") }
            }
            ForEach(workout.exercises) { ex in
                let e = store.exercise(ex.exerciseID)
                let groups = Training.grouped(ex.sets)
                Section(e.name) {
                    ForEach(groups.indices, id: \.self) { i in
                        let first = groups[..<i].reduce(1) { $0 + $1.count }, n = groups[i].count
                        LabeledContent(n > 1 ? "Sæt \(first)-\(first + n - 1)" : "Sæt \(first)", value: groupText(groups[i], e.kind))
                    }
                }
            }
        }
        .screen().navigationTitle(workout.name).navigationBarTitleDisplayMode(.inline)
    }
}

/// Vises, når en træning er gemt: hvad der blev lavet, og hvor vægten stiger næste gang.
struct WorkoutSummary: View {
    let workout: Workout
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Øvelser fra programmet, hvor vægten stiger næste gang. Den gemte træning er allerede med i loggen.
    private var heavier: [(name: String, weight: Double)] {
        (store.catalog.templates.first { $0.name == workout.name }?.items ?? []).compactMap { item in
            let e = store.exercise(item.exerciseID)
            let next = Training.nextSets(item, kind: e.kind, workouts: store.data.workouts)
            guard next.progressed, let kg = next.sets.map(\.weight).max() else { return nil }
            return (e.name, kg)
        }
    }

    var body: some View {
        let heavier = heavier
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(workout.name).font(.wide(.title2)).foregroundStyle(Theme.ink)
                        HStack(alignment: .top) {
                            Stat(value: "\(minutes(workout) ?? 1)", label: "min")
                            Stat(value: "\(workout.exercises.count)", label: workout.exercises.count == 1 ? "øvelse" : "øvelser")
                            Stat(value: "\(workout.doneSets)", label: "sæt")
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section("Næste gang") {
                    if heavier.isEmpty { Text("Vægtene er de samme næste gang.").foregroundStyle(Theme.steel) }
                    ForEach(heavier, id: \.name) { Text("\($0.name): \(num($0.weight, 2)) kg") }
                }
                Section("Det lavede du") {
                    ForEach(workout.exercises) { ex in
                        let kind = store.exercise(ex.exerciseID).kind
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.exercise(ex.exerciseID).name)
                            Text(Training.grouped(ex.sets).map { groupText($0, kind) }.joined(separator: "\n")).font(.subheadline).foregroundStyle(Theme.steel).monospacedDigit()
                        }
                    }
                }
            }
            .screen().navigationTitle("Træningen er gemt").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("Færdig") { dismiss() }.buttonStyle(BigButton()).padding(.horizontal, 16).padding(.vertical, 8).background(Theme.bg)
            }
        }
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
    @State private var finished: Workout?
    @FocusState private var focus: InputField?

    /// Skærmen arbejder på sin egen kopi, så rækkerne ikke forsvinder under den, når træningen gemmes eller slettes.
    @State private var current: Workout
    init(initial: Workout) { _current = State(initialValue: initial) }
    private var workout: Binding<Workout> { $current }
    /// Den øvelse, man er nået til: den første med sæt tilbage.
    private var progress: String? {
        guard !current.exercises.isEmpty else { return nil }
        guard let i = current.exercises.firstIndex(where: { $0.sets.contains { !$0.done } }) else { return "Alle sæt lavet" }
        return "Øvelse \(i + 1) af \(current.exercises.count)"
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
                            SetRow(number: (ex.sets.firstIndex { $0.id == set.id } ?? 0) + 1, set: $set, kind: e.kind, focus: $focus) {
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
                            Button(role: .destructive) { hideKeyboard(); let id = ex.id; current.exercises.removeAll { $0.id == id } } label: { Image(systemName: "trash").foregroundStyle(Theme.steel) }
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
                        HStack(spacing: 8) {
                            if let progress { Text(progress) }
                            TimelineView(.periodic(from: current.start, by: 1)) { ctx in Text(clockText(ctx.date.timeIntervalSince(current.start))) }
                        }
                        .font(.caption).monospacedDigit().foregroundStyle(Theme.steel).lineLimit(1)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Afslut") { ending = true }.fontWeight(.bold) }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Færdig") { hideKeyboard() }.fontWeight(.semibold)
                }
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
            .sheet(item: $finished, onDismiss: { dismiss() }) { WorkoutSummary(workout: $0) }
            .confirmationDialog("Afslut træningen?", isPresented: $ending, titleVisibility: .visible) {
                Button("Gem træningen") {
                    hideKeyboard()
                    store.data.activeWorkout = current
                    if let w = store.finishWorkout() { restEnd = nil; LiveWorkout.end(); finished = w } else { nothingDone = true }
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
                         detail: "Sæt \(i + 1) af \(ex.sets.count), " + setText(ex.sets[i], e.kind), restEnd: rest)
    }

    @ViewBuilder private var restBar: some View {
        if let end = restEnd {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                if end > ctx.date {
                    HStack {
                        Text("Pause").font(.headline)
                        Text(clockText(end.timeIntervalSince(ctx.date).rounded(.up))).font(.wide(.largeTitle)).monospacedDigit()
                        Spacer()
                        Button { restEnd = nil } label: {
                            Text("Spring over").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                                .background(Theme.onSignal.opacity(0.12), in: Capsule()).contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Theme.onSignal)
                    .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 8)
                    .background(Theme.signal, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)).padding(.horizontal, 14).padding(.bottom, 6)
                }
            }
        }
    }
}

struct SetRow: View {
    let number: Int
    @Binding var set: SetLog
    let kind: Exercise.Kind
    var focus: FocusState<InputField?>.Binding
    let onDone: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)").font(.wide(.subheadline)).foregroundStyle(Theme.steel).frame(minWidth: 22, alignment: .leading)
            if kind == .weight || kind == .body {
                box(NumberInput(value: Binding(get: { set.weight == 0 ? nil : set.weight }, set: { set.weight = $0 ?? 0 }), decimals: 2, focus: focus, field: .setWeight(set.id)), width: 72, field: .setWeight(set.id))
                    .accessibilityLabel("Vægt i kilo, sæt \(number)")
                Text(kind == .body ? "kg ekstra" : "kg").font(.footnote).foregroundStyle(Theme.steel)
                Text("x").foregroundStyle(Theme.steel)
            }
            box(NumberInput(value: Binding(get: { set.reps == 0 ? nil : Double(set.reps) }, set: { set.reps = Int($0 ?? 0) }), decimals: 0, focus: focus, field: .setReps(set.id)), width: 54, field: .setReps(set.id))
                .accessibilityLabel("\(kind == .seconds ? "Sekunder" : kind == .minutes ? "Minutter" : "Gentagelser"), sæt \(number)")
            if kind == .seconds { Text("sek").font(.footnote).foregroundStyle(Theme.steel) }
            if kind == .minutes { Text("min").font(.footnote).foregroundStyle(Theme.steel) }
            Spacer()
            Button {
                set.done.toggle()
                hideKeyboard()
                if set.done { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); onDone() }
            } label: {
                Image(systemName: set.done ? "checkmark.circle.fill" : "circle").font(.system(size: 30))
                    .foregroundStyle(set.done ? Theme.green : Theme.steel).frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless).accessibilityLabel(set.done ? "Sæt \(number) er lavet" : "Markér sæt \(number) som lavet")
        }
    }
    /// Feltet vokser med teksten, og hele kassen kan trykkes på.
    private func box(_ v: some View, width: CGFloat, field: InputField) -> some View {
        v.font(.body.weight(.semibold)).monospacedDigit().fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 8).frame(minWidth: width, minHeight: 44, alignment: .trailing)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .contentShape(Rectangle()).onTapGesture { focus.wrappedValue = field }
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
