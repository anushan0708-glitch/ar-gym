import SwiftUI
import FormKit

func amountText(_ i: Ingredient, _ grams: Double) -> String {
    let g = grams < 10 ? max(1, grams.rounded()) : (grams / 5).rounded() * 5
    var s = "\(num(g)) g"
    if let p = i.pieceGrams, let n = i.pieceName, grams >= p * 0.4 {
        let c = (grams / p * 2).rounded() / 2
        s += " (ca. \(num(c, 1)) \(pieces(c, n)))"
    }
    return s
}

struct PlanView: View {
    @Environment(Store.self) private var store
    @State private var mode = 0
    @State private var confirmNew = false

    private var days: [(day: Date, meals: [PlannedMeal])] {
        let start = Calendar.current.startOfDay(for: store.today)
        return Dictionary(grouping: store.data.plan.filter { $0.day >= start }, by: \.day)
            .map { ($0.key, $0.value.sorted { MealSlot.allCases.firstIndex(of: $0.slot)! < MealSlot.allCases.firstIndex(of: $1.slot)! }) }
            .sorted { $0.day < $1.day }
    }

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Group {
                switch mode {
                case 0: plan
                case 1: ShoppingList()
                default: RecipeBrowser()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Visning", selection: $mode) {
                        Text("Madplan").tag(0); Text("Indkøb").tag(1); Text("Retter").tag(2)
                    }
                    .pickerStyle(.segmented).frame(width: 270)
                }
            }
        }
    }

    private var plan: some View {
        @Bindable var store = store
        let days = days
        return List {
            if days.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ingen madplan endnu").font(.wide(.title3))
                        Text("Appen vælger retter, der passer til dit kaloriemål og det, du kan lide, og laver indkøbslisten.")
                            .foregroundStyle(Theme.steel)
                        Button("Lav madplan for 7 dage") { store.makePlan() }.buttonStyle(BigButton())
                    }
                    .padding(.vertical, 6)
                }
            }
            ForEach(days, id: \.day) { d in
                Section {
                    ForEach(d.meals) { m in
                        if let r = store.catalog.recipe(m.recipeID) {
                            NavigationLink { RecipeView(recipe: r, mealID: m.id) } label: { row(m, r, in: days) }
                        }
                    }
                    Toggle("Vegetardag", isOn: Binding(get: { store.isVegDay(d.day) }, set: { store.setVegDay(d.day, $0) }))
                } header: {
                    HStack {
                        Text(sameDay(d.day, store.today) ? "I dag" : dayHeading(d.day))
                        Spacer()
                        Text("\(num(d.meals.reduce(0) { $0 + (store.catalog.recipe($1.recipeID)?.macros(for: store.data.profile, scale: $1.scale).kcal ?? 0) })) kcal").monospacedDigit()
                    }
                } footer: {
                    if store.isVegDay(d.day) {
                        let meat = d.meals.contains { store.catalog.recipe($0.recipeID)?.isVegetarian(for: store.data.profile) == false }
                        Text(meat ? "Vegetardag. En ret har stadig kød, fisk eller æg, fordi du allerede har spist den, eller fordi der ikke var en ret uden." : "Vegetardag: uden kød, fisk og æg.")
                    }
                    if store.isCheatDay(d.day) { Text("Cheat meal denne dag: \(num(store.goal(on: d.day) - (store.targets?.kcal ?? 0))) kcal er holdt fri.") }
                }
            }
            Section {
                Toggle("Meal prep til frokost", isOn: $store.data.mealPrep)
                if !days.isEmpty { Button("Lav ny madplan") { confirmNew = true } }
            } footer: {
                Text("Med meal prep laver du samme frokost til flere dage ad gangen. Ændringen gælder fra næste madplan.")
            }
        }
        .screen()
        .confirmationDialog("Den nuværende plan fra i dag og frem bliver erstattet.", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Lav ny madplan") { store.makePlan() }
            Button("Annuller", role: .cancel) {}
        }
    }

    private func row(_ m: PlannedMeal, _ r: Recipe, in days: [(day: Date, meals: [PlannedMeal])]) -> some View {
        let mac = r.macros(for: store.data.profile, scale: m.scale)
        // Frokost og aftensmad laves til flere dage ad gangen.
        let lunches = days.compactMap { d in d.meals.first { $0.slot == m.slot } }
        var batch = 0
        if m.slot == .lunch || m.slot == .dinner, let i = lunches.firstIndex(where: { $0.id == m.id }) {
            var first = i
            while first > 0, lunches[first - 1].recipeID == m.recipeID { first -= 1 }
            let cap = min(3, max(1, r.keepsDays)) // aldrig flere portioner, end retten kan holde sig
            if (i - first) % cap == 0 { batch = min(cap, lunches[i...].prefix { $0.recipeID == m.recipeID }.count) }
        }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(m.slot.title).font(.caption).foregroundStyle(Theme.steel)
                Text(r.name)
                Text("\(num(mac.protein)) g protein, \(r.minutes) min").font(.caption).foregroundStyle(Theme.steel).monospacedDigit()
                if batch > 1 { Text("Lav \(batch) portioner på én gang").font(.caption).foregroundStyle(Theme.steel) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(num(mac.kcal)) kcal").monospacedDigit()
                Text("din portion").font(.caption).foregroundStyle(Theme.steel)
            }
            if store.isLogged(m) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green).accessibilityLabel("Spist") }
        }
    }
}

struct RecipeView: View {
    let recipe: Recipe
    var mealID: UUID?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var swapping = false
    @State private var logging: Pick?

    private var meal: PlannedMeal? { mealID.flatMap { id in store.data.plan.first { $0.id == id } } }

    var body: some View {
        let scale = meal?.scale ?? 1
        let p = store.data.profile
        let mac = recipe.macros(for: p, scale: scale)
        let fitting = recipe.items(for: p)
        let items = fitting ?? recipe.items
        List {
            if fitting == nil {
                Section {
                    Label("Retten indeholder noget, du har valgt fra eller er allergisk over for.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.ink)
                }
            }
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(recipe.name).font(.wide(.title2)).foregroundStyle(Theme.ink)
                    Text("\(recipe.cuisine.title), \(recipe.minutes) min, " + (recipe.keepsDays > 0 ? "holder \(recipe.keepsDays) \(recipe.keepsDays == 1 ? "dag" : "dage") på køl" : "spises frisk"))
                        .font(.subheadline).foregroundStyle(Theme.steel)
                    HStack(alignment: .top) {
                        Stat(value: num(mac.kcal), label: "kcal", note: meal == nil ? nil : "din portion")
                        Stat(value: "\(num(mac.protein)) g", label: "Protein")
                        Stat(value: "\(num(mac.carbs)) g", label: "Kulhydrat")
                        Stat(value: "\(num(mac.fat)) g", label: "Fedt")
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                ForEach(items, id: \.ingredientID) { i in
                    let ing = store.catalog.ingredient(i.ingredientID)
                    LabeledContent(ing.name, value: amountText(ing, i.grams * scale))
                }
            } header: { Text("Til din portion") } footer: {
                if scale != 1 { Text("Mængderne er tilpasset dit kaloriemål (\(num(scale, 2)) x grundopskriften). Næringen er regnet ud fra råvarerne og er omtrentlig.") }
                else { Text("Næringen er regnet ud fra råvarerne og er omtrentlig.") }
            }
            Section("Sådan gør du") {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { n, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(n + 1)").font(.wide(.headline)).foregroundStyle(Theme.accent).frame(width: 22, alignment: .leading)
                        Text(step)
                    }
                }
            }
            Section {
                if let m = meal {
                    if store.isLogged(m) {
                        Label("Logget som spist", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.green)
                    } else {
                        Button("Spist") { store.log(m) }.buttonStyle(BigButton()).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    }
                } else {
                    Button("Log som spist") { logging = .recipe(recipe) }.buttonStyle(BigButton()).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
            }
            if let m = meal, !store.isLogged(m) { Section { Button("Skift til en anden ret") { swapping = true } } }
        }
        .screen().navigationBarTitleDisplayMode(.inline)
        .sheet(item: $logging) { pk in AmountSheet(pick: pk, slot: MealSlot.suggested(at: .now), day: store.today) {} }
        .sheet(isPresented: $swapping) {
            if let m = meal, let planner = store.planner {
                NavigationStack {
                    List(planner.alternatives(to: m).filter { !store.isVegDay(m.day) || $0.isVegetarian(for: store.data.profile) }) { r in
                        Button {
                            if let i = store.data.plan.firstIndex(where: { $0.id == m.id }) { store.data.plan[i] = planner.swapped(m, to: r) }
                            swapping = false
                            dismiss()
                        } label: {
                            let s = planner.swapped(m, to: r), mm = r.macros(for: store.data.profile, scale: s.scale)
                            FoodLine(name: r.name, detail: "\(r.cuisine.title), \(num(mm.protein)) g protein, \(r.minutes) min", kcal: mm.kcal)
                        }
                    }
                    .navigationTitle("Vælg en anden ret").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuller") { swapping = false } } }
                }
            }
        }
    }
}

struct ShoppingList: View {
    @Environment(Store.self) private var store
    @State private var extra = ""
    static let aisles = ["Grønt", "Frugt", "Kød", "Fisk", "Mejeri og æg", "Brød", "Kolonial", "Frost"]

    private var lines: [ShoppingLine] {
        let start = Calendar.current.startOfDay(for: store.today)
        return Planner.shopping(store.data.plan.filter { $0.day >= start && !store.isLogged($0) }, profile: store.data.profile)
    }
    static func buy(_ l: ShoppingLine) -> String {
        let g = l.grams
        if let p = l.ingredient.pieceGrams, let n = l.ingredient.pieceName { return "\(num((g / p).rounded(.up))) \(pieces((g / p).rounded(.up), n))" }
        return g >= 1000 ? "\(num(g / 1000, 1)) kg" : "\(num(max(10, (g / 10).rounded(.up) * 10))) g"
    }
    private func text(_ lines: [ShoppingLine]) -> String {
        var out = ["Indkøbsliste fra AR Gym"]
        for a in Self.aisles {
            let ls = lines.filter { $0.ingredient.aisle == a && !$0.ingredient.pantry }
            if !ls.isEmpty { out.append("\n\(a)"); out += ls.map { "- \($0.ingredient.name): \(Self.buy($0))" } }
        }
        if !store.data.shoppingExtras.isEmpty { out.append("\nAndet"); out += store.data.shoppingExtras.map { "- \($0.name)" } }
        return out.joined(separator: "\n")
    }
    private func check(_ key: String) -> Binding<Bool> {
        Binding(get: { store.data.checkedItems.contains(key) },
                set: { if $0 { store.data.checkedItems.insert(key) } else { store.data.checkedItems.remove(key) } })
    }
    private func item(_ title: String, _ detail: String, key: String) -> some View {
        let on = check(key)
        return Button { on.wrappedValue.toggle() } label: {
            HStack {
                Image(systemName: on.wrappedValue ? "checkmark.circle.fill" : "circle").foregroundStyle(on.wrappedValue ? Theme.green : Theme.steel)
                Text(title).strikethrough(on.wrappedValue).foregroundStyle(on.wrappedValue ? Color.secondary : Theme.ink)
                Spacer()
                Text(detail).foregroundStyle(Theme.steel).monospacedDigit()
            }
        }
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }

    var body: some View {
        let lines = lines
        let pantry = lines.filter { $0.ingredient.pantry }
        List {
            if lines.isEmpty {
                Section { Text("Lav en madplan først. Så kommer indkøbslisten her.").foregroundStyle(Theme.steel) }
            } else {
                Section {
                    ShareLink(item: text(lines)) { Label("Del listen", systemImage: "square.and.arrow.up") }
                    if !store.data.checkedItems.isEmpty { Button("Fjern alle flueben") { store.data.checkedItems = [] } }
                } footer: { Text("Til de måltider i planen, du ikke har spist endnu. Mængderne er rundet op.") }
            }
            ForEach(Self.aisles, id: \.self) { a in
                let ls = lines.filter { $0.ingredient.aisle == a && !$0.ingredient.pantry }
                if !ls.isEmpty { Section(a) { ForEach(ls) { l in item(l.ingredient.name, Self.buy(l), key: l.id) } } }
            }
            if !pantry.isEmpty {
                Section { ForEach(pantry) { l in item(l.ingredient.name, "", key: l.id) } } header: { Text("Tjek, at du har") }
            }
            Section("Andet") {
                ForEach(store.data.shoppingExtras) { e in item(e.name, "", key: e.id.uuidString) }
                    .onDelete { store.data.shoppingExtras.remove(atOffsets: $0) }
                HStack {
                    TextField("Tilføj vare", text: $extra).onSubmit(add)
                    Button("Tilføj", action: add).disabled(extra.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .screen().scrollDismissesKeyboard(.immediately)
    }
    private func add() {
        let t = extra.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        store.data.shoppingExtras.append(ShoppingExtra(name: t)); extra = ""
    }
}

struct RecipeBrowser: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    var body: some View {
        let all = store.fittingRecipes.filter { query.isEmpty || $0.name.localizedStandardContains(query) }
        List {
            ForEach(Cuisine.allCases) { c in
                let rs = all.filter { $0.cuisine == c }
                if !rs.isEmpty {
                    Section(c.title) {
                        ForEach(rs) { r in
                            NavigationLink { RecipeView(recipe: r) } label: {
                                let m = r.macros(for: store.data.profile)
                                FoodLine(name: r.name, detail: "\(num(m.protein)) g protein, \(r.minutes) min", kcal: m.kcal)
                            }
                        }
                    }
                }
            }
            if all.isEmpty { Text("Ingen retter passer. Fjern et fravalg under Profil.").foregroundStyle(Theme.steel) }
        }
        .screen().searchable(text: $query, prompt: "Søg ret")
    }
}
