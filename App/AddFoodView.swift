import SwiftUI
import FormKit
import VisionKit

/// Noget, der logges i gram.
struct GramFood {
    var name: String
    /// Råvarens id i kataloget, hvis den kommer derfra.
    var ingredientID: String? = nil
    var per100: Macros
    var grams: Double
    var piece: String? = nil
    var note: String? = nil
    var source: CustomFood? = nil
    var units: [FoodUnit] = []
    /// Starter i varens første enhed frem for gram.
    var startInUnit = true
}

enum Pick: Identifiable {
    case ready(ReadyFood)
    case grams(GramFood)
    case recipe(Recipe)
    case again(FoodEntry)
    case quick
    var id: String {
        switch self {
        case .ready(let f): "r" + f.id
        case .grams(let f): "g" + f.name
        case .recipe(let r): "o" + r.id
        case .again(let e): "a" + e.id.uuidString
        case .quick: "quick"
        }
    }
}

/// En vare, der er tjekket og holdes fast, mens man finder en at sammenligne med.
struct Checked {
    var name: String
    var amount: String
    var macros: Macros
    var per100: Macros?
    /// Gram protein for hver 100 kcal. Jo højere, jo mere protein for kalorierne.
    var proteinPer100Kcal: Double { macros.kcal > 0 ? macros.protein / macros.kcal * 100 : 0 }
}

struct AddFoodView: View {
    let slot: MealSlot
    let day: Date
    /// Tjek en vare: viser tallene uden at logge noget.
    var check = false
    @State private var held: Checked?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var pick: Pick?
    @State private var kind = "hverdag"
    @State private var scanning = false
    @State private var creating = false
    @State private var photographing = false
    static let allKinds = [("alkohol", "Øl og drinks"), ("drikke", "Drikke"), ("takeaway", "Takeaway"), ("tamilsk", "Tamilsk"), ("hverdag", "Hverdag"), ("frugt", "Frugt"), ("snack", "Snacks")]

    /// Uden alkohol i profilen vises øl og drinks ikke.
    private var kinds: [(String, String)] { Self.allKinds.filter { $0.0 != "alkohol" || store.data.profile.drinksAlcohol == true } }

    /// Hvor tit hver vare er logget. Det, du bruger mest, står øverst.
    private var uses: [String: Int] { store.data.entries.reduce(into: [:]) { $0[$1.name, default: 0] += 1 } }
    private func byUse<T>(_ items: [T], _ name: (T) -> String) -> [T] {
        let u = uses
        return items.enumerated().sorted { a, b in
            let x = u[name(a.element)] ?? 0, y = u[name(b.element)] ?? 0
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)
    }
    private var recents: [FoodEntry] {
        var seen = Set<String>(), out: [FoodEntry] = []
        for e in store.data.entries.sorted(by: { $0.date > $1.date }) where seen.insert(e.name + e.amount).inserted {
            out.append(e)
            if out.count == 8 { break }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            List {
                if let h = held {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.name)
                                Text("\(h.amount.isEmpty ? "" : h.amount + ", ")\(num(h.macros.kcal)) kcal, \(num(h.macros.protein)) g protein").font(.caption).foregroundStyle(Theme.steel)
                            }
                            Spacer()
                            Button("Fjern") { held = nil }.buttonStyle(.borderless)
                        }
                    } header: { Text("Sammenligner med") } footer: { Text("Find den anden vare herunder.") }
                }
                if query.isEmpty { browse } else { results }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Søg mad, drikke eller ret")
            .screen().navigationTitle(check ? "Tjek en vare" : slot.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { scanning = true } label: { Label("Scan stregkode", systemImage: "barcode.viewfinder") }
                        if !check {
                            Button { photographing = true } label: { Label("Billede af maden", systemImage: "camera.fill") }
                            Button { pick = .quick } label: { Label("Skriv kun kalorier", systemImage: "number") }
                        }
                        Button { creating = true } label: { Label("Opret egen fødevare", systemImage: "square.and.pencil") }
                    } label: { Image(systemName: "plus.circle.fill") }.accessibilityLabel("Flere måder at tilføje")
                }
            }
            .sheet(item: $pick) { p in AmountSheet(pick: p, slot: slot, day: day, check: check, held: $held) { dismiss() } }
            .sheet(isPresented: $scanning) { BarcodeView { food in scanning = false; pick = grams(food) } }
            .sheet(isPresented: $photographing) { PhotoFoodView(slot: slot, day: day) { dismiss() } }
            .sheet(isPresented: $creating) { CustomFoodForm { food in creating = false; pick = grams(food) } }
        }
    }

    private func grams(_ f: CustomFood) -> Pick {
        // Egne enheder først, så portionen fra pakken, og til sidst skefulde, der passer nogenlunde til det meste.
        let own = (f.measures ?? [:]).sorted { $0.key < $1.key }.map { FoodUnit(name: $0.key, grams: $0.value) }
        var units = own
        // Et almindeligt skøn ud fra navnet, fx skiver til pålægschokolade og et tyndt lag til smør.
        let rest = FoodGuess.units(for: f.name) + (f.portionGrams != 100 ? [FoodUnit(name: "portion", grams: f.portionGrams)] : [])
        for u in rest where !units.contains(where: { $0.name == u.name }) { units.append(u) }
        let start = !units.isEmpty
        for u in [FoodUnit(name: "spsk", grams: 15), FoodUnit(name: "tsk", grams: 5)] where !units.contains(where: { $0.name == u.name }) { units.append(u) }
        return .grams(GramFood(name: f.name, per100: f.per100, grams: f.portionGrams, source: f, units: units, startInUnit: start))
    }
    private func grams(_ i: Ingredient) -> Pick {
        .grams(GramFood(name: i.name, ingredientID: i.id, per100: i.per100, grams: i.pieceGrams ?? 100, piece: i.pieceName,
                        note: Self.isRaw(i) ? "Vej varen rå. Tilberedt vejer den mindre, så tallet bliver for lavt, hvis du vejer bagefter." : nil,
                        units: store.catalog.units(for: i)))
    }
    static func isRaw(_ i: Ingredient) -> Bool { ["Kød", "Fisk"].contains(i.aisle) && !["skinke", "kalkun", "roeget_laks", "tun", "makrel"].contains(i.id) }

    @ViewBuilder private var browse: some View {
        Section {
            Button { scanning = true } label: { Label { Text("Scan stregkode") } icon: { BadgeIcon(systemName: "barcode.viewfinder") } }
            if !check {
                Button { photographing = true } label: { Label { Text("Billede af maden") } icon: { BadgeIcon(systemName: "camera.fill") } }
                NavigationLink { ClaudeAppView(slot: slot, day: day) { dismiss() } } label: { Label { Text("Billede via Claude-appen") } icon: { BadgeIcon(systemName: "bubble.left.and.text.bubble.right") } }
            }
            if !store.catalog.chains.isEmpty {
                NavigationLink { FastFoodList { f in pick = .ready(f) } } label: { Label { Text("Fastfoodkæder") } icon: { BadgeIcon(systemName: "takeoutbag.and.cup.and.straw") } }
            }
        }
        if !recents.isEmpty {
            Section("Senest") {
                ForEach(recents) { e in
                    row(e.name, e.amount, e.macros) { pick = .again(e) }
                }
            }
        }
        Section {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        // Den valgte står først, så den altid kan ses.
                        ForEach(kinds.filter { $0.0 == kind } + kinds.filter { $0.0 != kind }, id: \.0) { k in
                            Button { withAnimation(.snappy) { kind = k.0; scroll.scrollTo(k.0, anchor: .leading) } } label: {
                                Text(k.1).font(.subheadline.weight(.semibold)).foregroundStyle(kind == k.0 ? Theme.onSignal : Theme.ink)
                                    .padding(.horizontal, 14).frame(minHeight: 44)
                                    .glass(kind == k.0 ? Theme.signal : nil, fallback: kind == k.0 ? Theme.signal : Theme.chip, in: Capsule())
                            }
                            .buttonStyle(.plain).accessibilityAddTraits(kind == k.0 ? .isSelected : [])
                        }
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 0))
            ForEach(byUse(store.catalog.unique(store.catalog.foods.filter { $0.kind == kind }), \.name)) { f in row(f.name, sizeText(f), f.macros) { pick = .ready(f) } }
        } header: { Text("Hurtige valg") } footer: { Text("Tallene er omtrentlige.") }
    }

    @ViewBuilder private var results: some View {
        let mine = byUse(store.data.customFoods.filter { $0.name.localizedStandardContains(query) }, \.name)
        let ready = byUse(store.catalog.unique(store.catalog.foods.filter { $0.name.localizedStandardContains(query) || ($0.chain?.localizedStandardContains(query) ?? false) }), \.name)
        let recipes = byUse(store.catalog.recipes.filter { $0.name.localizedStandardContains(query) }, \.name)
        let raw = byUse(store.catalog.ingredients.filter { $0.name.localizedStandardContains(query) }, \.name)
        if !mine.isEmpty { Section("Dine egne") { ForEach(mine) { f in row(f.name, "pr. 100 g", f.per100) { pick = grams(f) } } } }
        if !ready.isEmpty { Section("Mad og drikke") { ForEach(ready) { f in row(f.name, (f.chain.map { $0 + ", " } ?? "") + sizeText(f), f.macros) { pick = .ready(f) } } } }
        if !recipes.isEmpty {
            Section("Retter") { ForEach(recipes) { r in row(r.name, "1 portion", r.macros(for: store.data.profile)) { pick = .recipe(r) } } }
        }
        if !raw.isEmpty { Section("Råvarer") { ForEach(raw) { i in row(i.name, Self.isRaw(i) ? "pr. 100 g rå vare" : "pr. 100 g", i.per100) { pick = grams(i) } } } }
        if mine.isEmpty && ready.isEmpty && recipes.isEmpty && raw.isEmpty {
            Section {
                Text("Ingen resultater for \"\(query)\".").foregroundStyle(Theme.steel)
                Button("Scan stregkode") { scanning = true }
                Button("Opret egen fødevare") { creating = true }
                if !check { Button("Skriv kun kalorier") { pick = .quick } }
            }
        }
    }

    private func sizeText(_ f: ReadyFood) -> String {
        let n = store.catalog.sizes(of: f).count
        return n > 1 ? "\(f.portion), \(n) størrelser" : f.portion
    }
    private func row(_ name: String, _ detail: String, _ m: Macros, action: @escaping () -> Void) -> some View {
        Button(action: action) { FoodLine(name: name, detail: detail, kcal: m.kcal) }
    }
}

/// Fastfood pr. kæde med kædens egne næringstal.
struct FastFoodList: View {
    let onPick: (ReadyFood) -> Void
    @Environment(Store.self) private var store
    @State private var query = ""
    var body: some View {
        List {
            ForEach(store.catalog.chains, id: \.self) { chain in
                let items = store.catalog.unique(store.catalog.foods.filter { $0.chain == chain && (query.isEmpty || $0.name.localizedStandardContains(query) || chain.localizedStandardContains(query)) })
                if !items.isEmpty {
                    if query.isEmpty {
                        NavigationLink {
                            List(items) { f in item(f) }.screen().navigationTitle(chain).navigationBarTitleDisplayMode(.inline)
                        } label: { LabeledContent(chain, value: "\(items.count) \(items.count == 1 ? "vare" : "varer")") }
                    } else {
                        Section(chain) { ForEach(items) { f in item(f) } }
                    }
                }
            }
            Section {} footer: { Text("Tallene er kædernes egne næringstal for Danmark. Opskrifter og størrelser ændrer sig, så tjek kædens hjemmeside, hvis et tal ser forkert ud.") }
        }
        .screen().searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Søg kæde eller vare")
        .navigationTitle("Fastfood").navigationBarTitleDisplayMode(.inline)
    }
    private func item(_ f: ReadyFood) -> some View {
        Button { onPick(f) } label: {
            FoodLine(name: f.name, detail: (store.catalog.sizes(of: f).count > 1 ? "\(store.catalog.sizes(of: f).count) størrelser" : f.portion) + ", \(num(f.macros.protein)) g protein",
                     kcal: f.macros.kcal)
        }
    }
}

struct AmountSheet: View {
    let pick: Pick
    let day: Date
    let done: () -> Void
    let check: Bool
    @Binding var held: Checked?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var slot: MealSlot
    @State private var portions = 1.0
    @State private var count: Double?
    @State private var unit = 0
    @State private var sizeID = ""
    @State private var name = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var extra: [FoodUnit] = []
    @State private var adding = false
    @State private var skipConvert = false
    @State private var newName = "skive"
    @State private var newGrams: Double?
    static let unitNames = ["skive", "stk", "portion", "håndfuld", "glas", "kop", "dåse", "pakke"]

    init(pick: Pick, slot: MealSlot, day: Date, check: Bool = false, held: Binding<Checked?> = .constant(nil), done: @escaping () -> Void) {
        self.pick = pick; self.day = day; self.done = done; self.check = check; _held = held
        _slot = State(initialValue: slot)
        if case .grams(let f) = pick {
            // Har varen en naturlig enhed, starter vi med 1 af den. Ellers gram.
            let inUnit = !f.units.isEmpty && f.startInUnit
            _unit = State(initialValue: inUnit ? 1 : 0)
            _count = State(initialValue: inUnit ? 1 : f.grams)
        }
        if case .ready(let f) = pick { _sizeID = State(initialValue: f.id) }
    }

    private func options(_ f: GramFood) -> [FoodUnit] {
        [FoodUnit(name: "g", grams: 1)] + extra + f.units.filter { u in !extra.contains { $0.name == u.name } }
    }
    /// Gemmer enheden på varen, så den er der næste gang, og vælger den med det samme.
    private func saveUnit(for food: CustomFood) {
        guard let g = newGrams, g > 0 else { return }
        if let i = store.data.customFoods.firstIndex(where: { $0.id == food.id }) {
            var m = store.data.customFoods[i].measures ?? [:]; m[newName] = g
            store.data.customFoods[i].measures = m
        }
        extra.removeAll { $0.name == newName }
        extra.insert(FoodUnit(name: newName, grams: g), at: 0)
        adding = false; newGrams = nil
        skipConvert = unit != 1
        unit = 1; count = 1
    }
    private func chosen(_ f: ReadyFood) -> ReadyFood { store.catalog.sizes(of: f).first { $0.id == sizeID } ?? f }

    private var entry: FoodEntry? {
        let date = store.stamp(for: day)
        switch pick {
        case .ready(let first):
            let f = chosen(first)
            return FoodEntry(date: date, slot: slot, name: f.name, amount: portions == 1 ? f.portion : "\(num(portions, 1)) x \(f.portion)",
                             macros: f.macros * portions, units: f.units * portions)
        case .grams(let f):
            let opts = options(f), u = opts[min(unit, opts.count - 1)]
            guard let c = count, c > 0 else { return nil }
            let g = c * u.grams
            let amount = u.name == "g" ? "\(num(g)) g" : "\(num(c, 1)) \(pieces(c, u.name)) (\(num(g)) g)"
            return FoodEntry(date: date, slot: slot, name: f.name, amount: amount, macros: f.per100 * (g / 100), units: f.source?.units(grams: g) ?? 0)
        case .recipe(let r):
            return FoodEntry(date: date, slot: slot, name: r.name, amount: counted(portions, "portion", "portioner"), macros: r.macros(for: store.data.profile, scale: portions))
        case .again(let e):
            return FoodEntry(date: date, slot: slot, name: e.name, amount: portions == 1 ? e.amount : "\(num(portions, 1)) x \(e.amount)", macros: e.macros * portions, units: e.units * portions)
        case .quick:
            guard let k = kcal, k > 0 else { return nil }
            return FoodEntry(date: date, slot: slot, name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Hurtig tilføjelse" : name, macros: Macros(kcal: k, protein: protein ?? 0))
        }
    }
    private var info: NutrientInfo? {
        switch pick {
        case .ready(let f): f.chain == nil ? store.catalog.nutrients(name: f.name) : nil
        case .grams(let f): store.catalog.nutrients(id: f.ingredientID, name: f.name)
        case .again(let e): store.catalog.nutrients(name: e.name)
        case .recipe, .quick: nil
        }
    }
    private var per100: Macros? { if case .grams(let f) = pick { f.per100 } else { nil } }
    private func checked(_ e: FoodEntry) -> Checked { Checked(name: e.name, amount: e.amount, macros: e.macros, per100: per100) }
    /// Hvor meget af dagens rest varen bruger.
    private func restText(_ kcal: Double) -> String? {
        let goal = store.goal(on: day)
        guard goal > 0 else { return nil }
        let left = goal - store.eaten(on: day).kcal
        if left <= 0 { return "Du har ingen kalorier tilbage i dag." }
        return kcal <= left ? "Bruger \(num(kcal)) af dine \(num(left)) kcal tilbage i dag." : "Det er \(num(kcal - left)) kcal mere, end du har tilbage i dag."
    }
    private func verdict(_ a: Checked, _ b: Checked) -> String {
        var out = abs(a.proteinPer100Kcal - b.proteinPer100Kcal) < 0.5 ? "De to giver omtrent lige meget protein for kalorierne."
            : "\((a.proteinPer100Kcal > b.proteinPer100Kcal ? a : b).name) giver mest protein for kalorierne."
        if let x = a.per100?.kcal, let y = b.per100?.kcal, abs(x - y) >= 5 { out += " \((x < y ? a : b).name) har færrest kalorier pr. 100 g." }
        return out
    }
    @ViewBuilder private func compareRow(_ label: String, _ a: String, _ b: String) -> some View {
        GridRow {
            Text(label).font(.caption).foregroundStyle(Theme.steel)
            Text(a).monospacedDigit()
            Text(b).monospacedDigit()
        }
    }
    private func infoLine(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Theme.steel)
            Text(text).font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
    private var title: String {
        switch pick {
        case .ready(let f): f.name
        case .grams(let f): f.name
        case .recipe(let r): r.name
        case .again(let e): e.name
        case .quick: "Kun kalorier"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    switch pick {
                    case .ready(let f):
                        let sizes = store.catalog.sizes(of: f)
                        if sizes.count > 1 {
                            Picker("Størrelse", selection: $sizeID) { ForEach(sizes) { Text($0.portion).tag($0.id) } }
                        }
                        Stepper("\(num(portions, 1)) x \(chosen(f).portion)", value: $portions, in: 0.5...20, step: 0.5)
                    case .recipe, .again:
                        Stepper(counted(portions, "portion", "portioner"), value: $portions, in: 0.5...10, step: 0.5)
                    case .grams(let f):
                        let opts = options(f)
                        if opts.count > 1 {
                            Picker("Enhed", selection: $unit) {
                                ForEach(Array(opts.enumerated()), id: \.offset) { i, u in
                                    Text(u.name == "g" ? "gram" : "\(u.name) (\(num(u.grams, 1)) g)").tag(i)
                                }
                            }
                            .onChange(of: unit) { old, new in
                                if skipConvert { skipConvert = false; return }
                                // Samme mængde i den nye enhed, afrundet til noget, man kan tælle.
                                let g = (count ?? 0) * opts[min(old, opts.count - 1)].grams, u = opts[min(new, opts.count - 1)]
                                count = u.name == "g" ? g.rounded() : max(0.5, (g / u.grams * 2).rounded() / 2)
                            }
                        }
                        NumberField(title: "Mængde", value: $count, unit: pieces(count ?? 2, opts[min(unit, opts.count - 1)].name), decimals: 1)
                        if let note = f.note { Text(note).font(.footnote).foregroundStyle(Theme.steel) }
                        if f.source != nil, !adding {
                            Button { adding = true } label: { Label("Tilføj skive, stk eller anden enhed", systemImage: "plus") }
                        }
                    case .quick:
                        TextField("Hvad var det? (valgfrit)", text: $name)
                        NumberField(title: "Kalorier", value: $kcal, unit: "kcal", decimals: 0)
                        NumberField(title: "Protein", value: $protein, unit: "g", decimals: 0)
                    }
                    Picker("Måltid", selection: $slot) { ForEach(MealSlot.allCases) { Text($0.title).tag($0) } }
                }
                if case .grams(let f) = pick, let food = f.source, adding {
                    Section {
                        Picker("Enhedens navn", selection: $newName) { ForEach(Self.unitNames, id: \.self) { Text($0).tag($0) } }
                        NumberField(title: "1 \(newName) vejer", value: $newGrams, unit: "g", decimals: 1)
                        Button("Gem og brug 1 \(newName)") { saveUnit(for: food) }.fontWeight(.semibold).disabled((newGrams ?? 0) <= 0)
                        Button("Fortryd", role: .cancel) { adding = false }
                    } header: { Text("Ny enhed til denne vare") } footer: {
                        Text("Når du gemmer, skifter mængden ovenfor til 1 \(newName), og appen husker enheden til næste gang.")
                    }
                }
                if let e = entry {
                    Section {
                        HStack {
                            Stat(value: num(e.macros.kcal), label: "kcal")
                            Stat(value: "\(num(e.macros.protein)) g", label: "Protein")
                            Stat(value: "\(num(e.macros.carbs)) g", label: "Kulhydrat")
                            Stat(value: "\(num(e.macros.fat)) g", label: "Fedt")
                        }
                        Text("Fibre: \(num(e.macros.fiber, 1)) g").font(.footnote).foregroundStyle(Theme.steel)
                        if e.units > 0 { Text(counted((e.units * 10).rounded() / 10, "genstand", "genstande")).font(.footnote).foregroundStyle(Theme.steel) }
                        if check {
                            let c = checked(e)
                            if let p = per100 { Text("Pr. 100 g: \(num(p.kcal)) kcal og \(num(p.protein, 1)) g protein").font(.footnote).foregroundStyle(Theme.steel) }
                            Text("\(num(c.proteinPer100Kcal, 1)) g protein pr. 100 kcal").font(.footnote).foregroundStyle(Theme.steel)
                            if let rest = restText(e.macros.kcal) { Text(rest).font(.footnote.weight(.semibold)) }
                        }
                    }
                    if check, let a = held {
                        let b = checked(e)
                        Section {
                            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                                GridRow {
                                    Text("")
                                    Text(a.name).font(.footnote.weight(.semibold)).lineLimit(2)
                                    Text(b.name).font(.footnote.weight(.semibold)).lineLimit(2)
                                }
                                compareRow("Mængde", a.amount.isEmpty ? "1 stk" : a.amount, b.amount.isEmpty ? "1 stk" : b.amount)
                                compareRow("Kalorier", num(a.macros.kcal), num(b.macros.kcal))
                                compareRow("Protein", "\(num(a.macros.protein, 1)) g", "\(num(b.macros.protein, 1)) g")
                                compareRow("Fibre", "\(num(a.macros.fiber, 1)) g", "\(num(b.macros.fiber, 1)) g")
                                compareRow("Protein pr. 100 kcal", "\(num(a.proteinPer100Kcal, 1)) g", "\(num(b.proteinPer100Kcal, 1)) g")
                                if let x = a.per100, let y = b.per100 { compareRow("Kalorier pr. 100 g", num(x.kcal), num(y.kcal)) }
                            }
                            Text(verdict(a, b)).font(.footnote.weight(.semibold))
                        } header: { Text("Sammenligning") }
                    }
                }
                if let info {
                    Section("Om varen") {
                        infoLine("Vitaminer og mineraler", info.contains)
                        infoLine("Godt for", info.goodFor)
                    }
                }
                Section {
                    Button(check ? "Log den" : "Tilføj") {
                        if let e = entry { store.data.entries.append(e); dismiss(); done() }
                    }
                    .buttonStyle(BigButton()).disabled(entry == nil).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                if check {
                    Section {
                        if held == nil {
                            Button("Sammenlign med en til") {
                                if let e = entry { held = checked(e); dismiss() }
                            }
                            .frame(maxWidth: .infinity).disabled(entry == nil)
                        }
                    } footer: { Text("Intet bliver logget, før du trykker Log den.") }
                }
            }
            .screen().keyboardDone()
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(check ? "Luk" : "Annuller") { dismiss() } } }
        }
        .presentationDetents(check ? [.large] : [.medium, .large])
    }
}

struct CustomFoodForm: View {
    var barcode: String?
    let done: (CustomFood) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var portion: Double? = 100
    @State private var alcohol: Double?
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Navn", text: $name) }
                Section {
                    NumberField(title: "Kalorier", value: $kcal, unit: "kcal", decimals: 0)
                    NumberField(title: "Protein", value: $protein, unit: "g")
                    NumberField(title: "Kulhydrat", value: $carbs, unit: "g")
                    NumberField(title: "Fedt", value: $fat, unit: "g")
                } header: { Text("Pr. 100 g") } footer: { Text("Tallene står i næringsindholdet på pakken.") }
                Section { NumberField(title: "En portion", value: $portion, unit: "g", decimals: 0) }
                if store.data.profile.drinksAlcohol == true {
                    Section { NumberField(title: "Alkohol", value: $alcohol, unit: "%") } footer: { Text("Kun for øl, vin og anden alkohol. Så tæller appen genstande.") }
                }
            }
            .screen().keyboardDone()
            .navigationTitle("Egen fødevare").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuller") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gem") {
                        let f = CustomFood(name: name.trimmingCharacters(in: .whitespaces),
                                           per100: Macros(kcal: kcal ?? 0, protein: protein ?? 0, carbs: carbs ?? 0, fat: fat ?? 0),
                                           portionGrams: max(1, portion ?? 100), barcode: barcode,
                                           alcoholPercent: alcohol.flatMap { $0 > 0 && $0 < 100 ? $0 : nil })
                        store.data.customFoods.append(f)
                        done(f)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || kcal == nil)
                }
            }
        }
    }
}

struct BarcodeView: View {
    let done: (CustomFood) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var loading = false
    @State private var message: String?
    @State private var createFor: String?
    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if canScan && !loading && message == nil {
                    ScannerView { lookup($0) }.clipShape(RoundedRectangle(cornerRadius: Theme.radius)).frame(maxHeight: 340)
                    Text("Hold stregkoden inden for billedet.").foregroundStyle(Theme.steel)
                } else if loading {
                    ProgressView("Slår varen op").frame(maxHeight: 200)
                } else {
                    if let message { Text(message).multilineTextAlignment(.center) }
                    else { Text("Kameraet kan ikke bruges her. Skriv tallene under stregkoden.").foregroundStyle(Theme.steel).multilineTextAlignment(.center) }
                    TextField("Stregkode", text: $code).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                    Button("Slå op") { lookup(code) }.buttonStyle(BigButton()).disabled(code.count < 8)
                    if message != nil {
                        if canScan { Button("Scan igen") { message = nil } }
                        Button("Opret varen selv") { createFor = code }
                    }
                }
                Spacer()
            }
            .padding(16).background(Theme.bg)
            .navigationTitle("Stregkode").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } } }
            .sheet(item: Binding(get: { createFor.map(Code.init) }, set: { createFor = $0?.id })) { c in
                CustomFoodForm(barcode: c.id.isEmpty ? nil : c.id) { f in createFor = nil; done(f) }
            }
        }
    }
    private struct Code: Identifiable { let id: String }

    private func lookup(_ raw: String) {
        let c = raw.filter(\.isNumber)
        code = c
        if let known = store.data.customFoods.first(where: { $0.barcode == c }) { done(known); return }
        loading = true
        Task {
            do {
                let f = try await FoodLookup.fetch(c)
                store.data.customFoods.append(f)
                done(f)
            } catch FoodLookup.Failure.network {
                message = "Ingen forbindelse til varedatabasen. Prøv igen, eller opret varen selv."
            } catch FoodLookup.Failure.noNutrition {
                message = "Varen findes, men der mangler næringsindhold. Opret den selv ud fra pakken."
            } catch {
                message = "Varen blev ikke fundet. Opret den selv ud fra pakken."
            }
            loading = false
        }
    }
}

struct ScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
                                           qualityLevel: .balanced, recognizesMultipleItems: false, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        if !vc.isScanning { try? vc.startScanning() }
    }
    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) { vc.stopScanning() }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        var sent = false
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !sent else { return }
            for item in addedItems {
                if case .barcode(let b) = item, let v = b.payloadStringValue { sent = true; onCode(v); return }
            }
        }
    }
}
