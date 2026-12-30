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
    /// Gul flade: knapper og bjælker. Ens i lyst og mørkt.
    static let signal = Color(hex: 0xFFD23F)
    /// Tekst oven på signalfarven.
    static let onSignal = Color(hex: 0x0F1211)
    /// Gul til tekst, ikoner og links. Mørkere i lyst udseende, så den kan læses på hvid.
    static let accent = Color(light: 0x8A5F00, dark: 0xFFD23F)
    static let red = Color(light: 0xD4483B, dark: 0xFF6B5E)
    static let blue = Color(light: 0x2F7BD0, dark: 0x7DB7FF)
    static let yellow = signal
    static let green = Color(light: 0x2C9A60, dark: 0x6FD39A)
    static func plate(_ s: MealSlot) -> Color {
        switch s {
        case .breakfast: yellow
        case .lunch: blue
        case .dinner: red
        case .snack: green
        }
    }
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
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    func screen() -> some View { scrollContentBackground(.hidden).background(Theme.bg) }
    /// Tastaturet til tal har ingen retur-tast, så det lukkes ved at rulle.
    func keyboardDone() -> some View { scrollDismissesKeyboard(.immediately) }
}

struct BigButton: ButtonStyle {
    var color = Theme.signal
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(Theme.onSignal)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(color.opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Talfelt, der virker med både komma og punktum og opdaterer, mens man skriver.
struct NumberInput: View {
    @Binding var value: Double?
    var decimals = 1
    var prompt = "0"
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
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
    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                NumberInput(value: $value, decimals: decimals).frame(maxWidth: 110)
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

struct MacroBar: View {
    let title: String
    let value, goal: Double
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(Theme.steel)
            Text("\(num(value)) / \(num(goal)) g").font(.subheadline.weight(.semibold)).monospacedDigit()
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
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.wide(.title3)).monospacedDigit().foregroundStyle(Theme.ink)
            Text(label).font(.caption).foregroundStyle(Theme.steel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Foundation har også en Measurement. I appen menes altid kropsmålingen.
typealias Measurement = FormKit.Measurement
