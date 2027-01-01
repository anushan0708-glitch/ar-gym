import SwiftUI
import FormKit

/// Dansk tekst, danske datoer og tal.
let da = Locale(identifier: "da_DK")

func num(_ v: Double, _ decimals: Int = 0) -> String {
    v.formatted(.number.precision(.fractionLength(0...decimals)).locale(da))
}
/// Til talfelter: uden tusindtalspunktum, så 1998 ikke bliver til 1.998.
func plain(_ v: Double, _ decimals: Int) -> String {
    v.formatted(.number.precision(.fractionLength(0...decimals)).grouping(.never).locale(da))
}
/// Flertal af enheder: "skive" bliver til "skiver". Stk, dl, spsk, fed, glas og lignende er ens i ental og flertal.
func pieces(_ n: Double, _ name: String) -> String {
    let plural = ["dåse": "dåser", "skive": "skiver", "tyndt lag": "tynde lag", "terning": "terninger", "portion": "portioner", "håndfuld": "håndfulde",
                  "filet": "fileter", "måleske": "måleskeer", "scoop": "scoops", "flaske": "flasker", "kop": "kopper", "pakke": "pakker", "pose": "poser"]
    return n > 0 && n <= 1 ? name : plural[name] ?? name
}
func counted(_ n: Double, _ one: String, _ many: String) -> String { "\(num(n, 1)) \(n > 0 && n <= 1 ? one : many)" }
func dayTitle(_ d: Date) -> String { d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(da)) }
/// Som dayTitle, men med stort begyndelsesbogstav.
func dayHeading(_ d: Date) -> String { let s = dayTitle(d); return s.prefix(1).uppercased() + s.dropFirst() }
func shortDate(_ d: Date) -> String { d.formatted(.dateTime.day().month(.abbreviated).locale(da)) }
/// Minutter og sekunder med kolon, fx 1:59. Dansk opsætning giver ellers punktum, som ligner et decimaltal.
func clockText(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}
func sameDay(_ a: Date, _ b: Date) -> Bool { Calendar.current.isDate(a, inSameDayAs: b) }
func weekdayName(_ weekday: Int) -> String {
    var c = Calendar.current; c.locale = da
    return c.weekdaySymbols[(weekday - 1) % 7]
}

extension Color {
    /// Én farve til lyst udseende og én til mørkt. Appen følger telefonens indstilling.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Rolig bund og ét stærkt signal: det gule fra et målebånd. De øvrige farver er dæmpede og bruges kun til at skelne.
/// Hver farve har en lys og en mørk udgave.
enum Theme {
    static let bg = Color(light: 0xF4F2EC, dark: 0x0F1211)
    static let card = Color(light: 0xFFFFFF, dark: 0x1A1E1C)
    static let ink = Color(light: 0x151918, dark: 0xF3F1EA)
    static let steel = Color(light: 0x666D69, dark: 0x8B938E)
    static let rail = Color(light: 0xE2DFD7, dark: 0x2B302D)
    /// Valgmulighed, der ikke er valgt.
    static let chip = Color(light: 0xE2DFD7, dark: 0x3A403C)
    /// Gul flade: knapper og bjælker. Ens i lyst og mørkt.
    static let signal = Color(hex: 0xFFD23F)
    /// Tekst oven på signalfarven.
    static let onSignal = Color(hex: 0x0F1211)
    /// Tekst, ikoner og links, der kan trykkes på. Sort i lyst udseende, fordi gul ikke kan læses på hvid.
    static let accent = Color(light: 0x151918, dark: 0xFFD23F)
    /// Kun til at slette og til "over målet".
    static let red = Color(light: 0xD4483B, dark: 0xFF6B5E)
    static let blue = Color(light: 0x2F7BD0, dark: 0x7DB7FF)
    static let yellow = signal
    static let green = Color(light: 0x2C9A60, dark: 0x6FD39A)
    /// Samme hjørne som systemets lister, så kort, knapper og lister passer sammen.
    static let radius: CGFloat = if #available(iOS 26, *) { 26 } else { 10 }
    /// Små flader inde i et kort: talfelter, billeder og tegninger.
    static let smallRadius: CGFloat = 10
}

extension Font {
    /// Bred skrift til tal og overskrifter.
    static func wide(_ style: Font.TextStyle, _ weight: Font.Weight = .heavy) -> Font {
        .system(style, weight: weight).width(.expanded)
    }
}

extension View {
    func card() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }
    func screen() -> some View { scrollContentBackground(.hidden).background(Theme.bg) }
    /// Tastaturet til tal har ingen retur-tast, så det lukkes ved at rulle.
    func keyboardDone() -> some View { scrollDismissesKeyboard(.immediately) }
    /// "Næste" og "Færdig" over taltastaturet. Felterne står i den rækkefølge, de har på skærmen.
    func numberKeyboard(_ focus: FocusState<InputField?>.Binding, order: [InputField]) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if let now = focus.wrappedValue {
                let i = order.firstIndex(of: now)
                KeyboardBar(next: i.flatMap { $0 + 1 < order.count ? order[$0 + 1] : nil }.map { n in { focus.wrappedValue = n } })
            }
        }
    }
}

/// Fast bjælke lige over taltastaturet. Den er en del af skærmen, så feltet, man skriver i, bliver stående over den.
struct KeyboardBar: View {
    var next: (() -> Void)?
    var body: some View {
        HStack(spacing: 12) {
            if let next {
                Button("Næste felt", action: next)
                    .font(.headline).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .glass(nil, fallback: Theme.chip, in: Capsule())
            }
            Button("Færdig") { hideKeyboard() }
                .font(.headline).foregroundStyle(Theme.onSignal)
                .frame(maxWidth: .infinity, minHeight: 44)
                .glass(Theme.signal, fallback: Theme.signal, in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background { if #unavailable(iOS 26) { Theme.card } }
    }
}

@MainActor func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Lille gult mærke bag ikonet i de vigtigste rækker.
struct BadgeIcon: View {
    let systemName: String
    var body: some View {
        Image(systemName: systemName).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.onSignal)
            .frame(width: 30, height: 30).background(Theme.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// En række med navn og detaljer til venstre og kalorier til højre.
struct FoodLine: View {
    let name, detail: String
    let kcal: Double
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).foregroundStyle(Theme.ink)
                Text(detail).font(.caption).foregroundStyle(Theme.steel)
            }
            Spacer()
            Text("\(num(kcal)) kcal").monospacedDigit().foregroundStyle(Theme.steel)
        }
    }
}

struct BigButton: ButtonStyle {
    var color = Theme.signal
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        let fill = color.opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35)
        configuration.label.font(.headline).foregroundStyle(Theme.onSignal.opacity(enabled ? 1 : 0.5))
            .frame(maxWidth: .infinity, minHeight: 52)
            .glass(fill, fallback: fill, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }
}

extension View {
    /// Glas til det, der svæver over indholdet: knapper og bjælker. På iOS 26 og nyere er det systemets glas,
    /// på ældre iOS en ensfarvet flade. tint = nil giver klart glas.
    @ViewBuilder func glass(_ tint: Color?, fallback: Color, in shape: some Shape) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            background(fallback, in: shape)
        }
    }
}

/// Dagens skridt mod målet, i samme stil som kalorie-bjælken.
struct StepsBar: View {
    let steps: Double
    let goal: Double
    var body: some View {
        let left = goal - steps
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(num(steps)).font(.wide(.title2)).monospacedDigit().contentTransition(.numericText())
                Text("skridt").font(.headline)
                Spacer()
                Text(left > 0 ? "\(num(left)) tilbage" : "Målet er nået").font(.subheadline.weight(.semibold))
                    .monospacedDigit().foregroundStyle(left > 0 ? Theme.steel : Theme.green)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.rail)
                    Capsule().fill(left > 0 ? Theme.signal : Theme.green)
                        .frame(width: steps > 0 ? max(16, geo.size.width * min(1, steps / max(goal, 1))) : 0)
                        .animation(.snappy(duration: 0.35), value: steps)
                }
            }
            .frame(height: 16)
            Text("Mål \(num(goal)) skridt om dagen").font(.footnote).foregroundStyle(Theme.steel).monospacedDigit()
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(num(steps)) af \(num(goal)) skridt")
    }
}

/// Talfelter, der kan hoppes imellem med "Næste".
enum InputField: Hashable {
    case birthYear, height, weight, fat, muscle, waist, widest, visceral
    case setWeight(UUID), setReps(UUID)
}

/// Talfelt, der virker med både komma og punktum og opdaterer, mens man skriver.
struct NumberInput: View {
    @Binding var value: Double?
    var decimals = 1
    var prompt = "0"
    /// Valgfri: lader skærmen styre, hvilket felt der skrives i.
    var focus: FocusState<InputField?>.Binding?
    var field: InputField?
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        if let focus, let field { input.focused(focus, equals: field) } else { input }
    }
    private var input: some View {
        TextField("", text: $text, prompt: Text(prompt))
            .keyboardType(decimals == 0 ? .numberPad : .decimalPad)
            .multilineTextAlignment(.trailing)
            .focused($focused)
            .onAppear { text = value.map { plain($0, decimals) } ?? "" }
            .onChange(of: text) { _, t in
                let d = Double(t.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
                value = d.flatMap { $0.isFinite && $0 >= 0 && $0 < 100_000 ? $0 : nil }
            }
            .onChange(of: value) { _, v in if !focused { text = v.map { plain($0, decimals) } ?? "" } }
    }
}

struct NumberField: View {
    let title: String
    @Binding var value: Double?
    var unit = ""
    var decimals = 1
    var prompt = "0"
    var focus: FocusState<InputField?>.Binding?
    var field: InputField?
    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                NumberInput(value: $value, decimals: decimals, prompt: prompt, focus: focus, field: field).frame(maxWidth: 110)
                if !unit.isEmpty { Text(unit).foregroundStyle(Theme.steel) }
            }
        }
    }
}

/// Dagens kalorier som én bjælke: hele bjælken er dagens mål, det gule er spist. Rød, når målet er overskredet.
struct Tape: View {
    var plates: [(slot: MealSlot, kcal: Double)]
    var goal: Double
    var body: some View {
        let eaten = plates.reduce(0) { $0 + $1.kcal }
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.rail)
                Capsule().fill(eaten > goal ? Theme.red : Theme.signal)
                    .frame(width: eaten > 0 ? max(16, geo.size.width * min(1, eaten / max(goal, 1))) : 0)
                    .animation(.snappy(duration: 0.35), value: eaten)
            }
        }
        .frame(height: 16)
        .accessibilityElement()
        .accessibilityLabel("Spist \(num(eaten)) af \(num(goal)) kalorier")
    }
}

/// Vejen fra start til mål, fx for fedtprocenten.
struct GoalBar: View {
    let start, now, goal: Double
    let unit: String
    var body: some View {
        let done = start > goal ? min(1, max(0, (start - now) / (start - goal))) : 0
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.rail)
                    Capsule().fill(Theme.signal).frame(width: done > 0 ? max(16, geo.size.width * done) : 0)
                }
            }
            .frame(height: 16)
            HStack(alignment: .top) {
                figure("Start", start, .leading)
                figure("Nu", now, .center)
                figure("Mål", goal, .trailing)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Start \(num(start, 1)) \(unit), nu \(num(now, 1)) \(unit), mål \(num(goal, 1)) \(unit)")
    }
    private func figure(_ title: String, _ v: Double, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 2) {
            Text("\(num(v, 1)) \(unit)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.ink)
            Text(title).font(.caption).foregroundStyle(Theme.steel)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: side, vertical: .top))
    }
}

struct MacroBar: View {
    let title: String
    let value, goal: Double
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(Theme.steel).lineLimit(1).minimumScaleFactor(0.8)
            Text("\(num(value)) / \(num(goal)) g").font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.rail)
                    Capsule().fill(color).frame(width: g.size.width * min(1, value / max(goal, 1)))
                }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(num(value)) af \(num(goal)) gram")
    }
}

struct Stat: View {
    let value, label: String
    var note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.wide(.title3)).monospacedDigit().foregroundStyle(Theme.ink)
            Text(label).font(.caption).foregroundStyle(Theme.steel)
            if let note { Text(note).font(.caption).foregroundStyle(Theme.steel) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Foundation har også en Measurement. I appen menes altid kropsmålingen.
typealias Measurement = FormKit.Measurement
