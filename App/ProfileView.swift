import SwiftUI
import UniformTypeIdentifiers
import FormKit

struct ProfileView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var importing = false
    @State private var pending: AppData?
    @State private var deleting = false

    var body: some View {
        @Bindable var store = store
        let year = Calendar.current.component(.year, from: .now)
        NavigationStack {
            Form {
                if let t = store.targets, let m = store.data.energyBasis {
                    Section {
                        TargetExplanation(t: t, profile: store.data.profile, measurement: m)
                        if store.data.profile.expenditureOffset != 0 {
                            LabeledContent("Rettet efter din vægtudvikling", value: "\(store.data.profile.expenditureOffset > 0 ? "+" : "")\(num(store.data.profile.expenditureOffset)) kcal")
                            Button("Fjern rettelsen") { store.data.profile.expenditureOffset = 0 }
                        }
                    } header: { Text("Dit mål: \(num(t.kcal)) kcal") }
                }
                Section("Om dig") {
                    TextField("Navn", text: $store.data.profile.name)
                    Picker("Køn", selection: $store.data.profile.sex) { ForEach(Sex.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Stepper("Født \(String(store.data.profile.birthYear))", value: $store.data.profile.birthYear, in: 1930...(year - 13))
                    NumberField(title: "Højde", value: Binding(get: { store.data.profile.heightCm },
                                                               set: { if let h = $0, (120...230).contains(h) { store.data.profile.heightCm = h } }), unit: "cm")
                }
                Section {
                    Picker("Arbejde", selection: $store.data.profile.job) { ForEach(Job.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Stepper("Træner \(store.data.profile.trainingDays) \(store.data.profile.trainingDays == 1 ? "dag" : "dage") om ugen", value: $store.data.profile.trainingDays, in: 0...7)
                    Picker("Mål", selection: $store.data.profile.goal) { ForEach(Goal.allCases, id: \.self) { Text($0.title).tag($0) } }
                } header: { Text("Hverdag og mål") } footer: { Text(store.data.profile.goal.detail) }
                Section {
                    Toggle("Ugentligt cheat meal", isOn: Binding(get: { store.data.profile.cheatWeekday != nil },
                                                                 set: { store.data.profile.cheatWeekday = $0 ? 7 : nil }))
                    if store.data.profile.cheatWeekday != nil {
                        Picker("Dag", selection: Binding(get: { store.data.profile.cheatWeekday ?? 7 }, set: { store.data.profile.cheatWeekday = $0 })) {
                            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { Text(weekdayName($0).capitalized).tag($0) }
                        }
                        Stepper("\(num(store.data.profile.cheatExtra)) kcal ekstra", value: $store.data.profile.cheatExtra, in: 200...1200, step: 100)
                    }
                } header: { Text("Cheat meal") } footer: {
                    Text("De ekstra kalorier bliver taget lidt fra hver af ugens andre dage, så ugen stadig går op.")
                }
                Section {
                    Toggle("Jeg drikker alkohol", isOn: Binding(get: { store.data.profile.drinksAlcohol == true }, set: { store.data.profile.drinksAlcohol = $0 }))
                    Toggle("Mad der støtter håret", isOn: Binding(get: { store.data.profile.hairFocus != false }, set: { store.data.profile.hairFocus = $0; store.repairPlan() }))
                } footer: {
                    Text("Uden alkohol skjuler appen øl, drinks og genstande. Hår-valget lader madplanen vælge flere retter med æg, fisk, linser, spinat og nødder. Maden hjælper kun, hvis kroppen mangler noget. Den stopper ikke arveligt hårtab.")
                }
                HealthSettings()
                FoodWishes(profile: $store.data.profile)
                Section {
                    if let exportURL { ShareLink(item: exportURL) { Label("Gem en kopi af mine data", systemImage: "square.and.arrow.up") } }
                    Button { importing = true } label: { Label("Hent data fra en kopi", systemImage: "square.and.arrow.down") }
                    Button(role: .destructive) { deleting = true } label: { Label("Slet alt", systemImage: "trash") }
                } header: { Text("Dine data") } footer: {
                    Text("Alt ligger kun på denne telefon. Gem en kopi en gang imellem, og før du skifter telefon. Kopien er ikke krypteret.")
                }
                Section("Om AR Gym") {
                    Text("Kalorier og næring er vejledende og ikke lægelig rådgivning. Tal med din læge, hvis du har en sygdom, tager medicin eller har haft en spiseforstyrrelse.")
                    Text("Når du scanner en stregkode, bliver kun stregkoden sendt til Open Food Facts. Intet andet forlader telefonen.")
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }
                .font(.footnote)
            }
            .screen().keyboardDone()
            .navigationTitle("Profil").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Færdig") { dismiss() } } }
            .onAppear { exportURL = store.exportFile() }
            .onChange(of: store.data.profile) { store.repairPlan() }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                if let d = try? Data(contentsOf: url), let a = try? Storage.decode(d) { pending = a }
                else { store.notice = "Filen kunne ikke læses som AR Gym-data." }
            }
            .confirmationDialog("Erstat alt i appen med kopien?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                Button("Erstat mine data", role: .destructive) { if let p = pending { store.data = p }; pending = nil }
                Button("Annuller", role: .cancel) { pending = nil }
            }
            .confirmationDialog("Alle målinger, mad og træninger bliver slettet. Det kan ikke fortrydes.", isPresented: $deleting, titleVisibility: .visible) {
                Button("Slet alt", role: .destructive) { store.data = AppData(); dismiss() }
                Button("Annuller", role: .cancel) {}
            }
        }
    }
}
