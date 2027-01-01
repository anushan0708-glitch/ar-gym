import SwiftUI
import AppIntents
import FormKit

/// Madbilleder gennem Claude-appen i stedet for en API-nøgle: Claude svarer i et fast format, og appen læser svaret.
enum ClaudeReply {
    /// Teksten, Claude skal have sammen med billedet.
    static let prompt = """
    Du vurderer mad på et billede til en dansk kalorietæller. Find hver del af måltidet, skøn vægten i gram ud fra \
    tallerkenens størrelse, bestik og almindelige portioner, og regn kalorier, protein, kulhydrat og fedt for hver del. \
    Vær realistisk frem for forsigtig: mad lavet af andre indeholder ofte mere fedt, end man kan se. \
    Svar KUN med JSON i præcis dette format, uden tekst før eller efter: \
    {"name": "kort dansk navn for hele måltidet", "items": [{"name": "del af måltidet", "grams": 0, "kcal": 0, "protein": 0, "carbs": 0, "fat": 0}], \
    "confidence": "lav, middel eller høj", "note": "én kort sætning om det, der gør skønnet usikkert"}
    """

    private struct Loose: Decodable {
        struct Item: Decodable {
            let name: String
            let grams, kcal, protein, carbs, fat: Double?
        }
        let name: String?
        let items: [Item]
        let confidence, note: String?
    }

    /// Finder JSON i svaret, også når Claude har skrevet tekst eller kodeblok rundt om.
    static func parse(_ text: String) -> PhotoEstimate? {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b,
              let loose = try? JSONDecoder().decode(Loose.self, from: Data(text[a...b].utf8)) else { return nil }
        let items = loose.items.filter { ($0.kcal ?? 0) > 0 }.map {
            PhotoEstimate.Item(name: $0.name, grams: $0.grams ?? 0, kcal: $0.kcal ?? 0, protein: $0.protein ?? 0, carbs: $0.carbs ?? 0, fat: $0.fat ?? 0)
        }
        guard !items.isEmpty else { return nil }
        let name = (loose.name ?? "").trimmingCharacters(in: .whitespaces)
        return PhotoEstimate(name: name.isEmpty ? "Måltid fra billede" : name, items: items, confidence: loose.confidence ?? "middel", note: loose.note ?? "")
    }
}

extension PhotoEstimate: Identifiable {
    var id: String { name + "\(items.count)" + "\(macros.kcal)" }
}

/// Et svar fra en genvej, der venter på, at du godkender det i appen.
@MainActor @Observable final class ReplyInbox {
    static let shared = ReplyInbox()
    var estimate: PhotoEstimate?
}

struct FoodPromptIntent: AppIntent {
    static let title: LocalizedStringResource = "Hent prompt til madbillede"
    static let description = IntentDescription("Giver teksten, som Claude skal have sammen med et billede af maden.")
    func perform() async throws -> some IntentResult & ReturnsValue<String> { .result(value: ClaudeReply.prompt) }
}

struct LogFoodReplyIntent: AppIntent {
    static let title: LocalizedStringResource = "Log mad fra Claudes svar"
    static let description = IntentDescription("Læser Claudes svar om et madbillede og åbner AR Gym, så du kan godkende og logge det.")
    static let openAppWhenRun = true
    @Parameter(title: "Claudes svar") var reply: String

    @MainActor func perform() async throws -> some IntentResult {
        guard let e = ClaudeReply.parse(reply) else { throw ReplyError.unreadable }
        ReplyInbox.shared.estimate = e
        return .result()
    }
    enum ReplyError: Error, CustomLocalizedStringResourceConvertible {
        case unreadable
        var localizedStringResource: LocalizedStringResource { "AR Gym kunne ikke læse svaret. Claude skal svare med JSON i formatet fra prompten." }
    }
}

/// Viser skønnet og lader dig rette portion og måltid, før det bliver logget.
struct EstimateReview: View {
    let estimate: PhotoEstimate
    let day: Date
    let done: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var portions = 1.0
    @State private var slot: MealSlot

    init(estimate: PhotoEstimate, day: Date, slot: MealSlot = MealSlot.suggested(at: .now), done: @escaping () -> Void = {}) {
        self.estimate = estimate; self.day = day; self.done = done
        _slot = State(initialValue: slot)
    }

    var body: some View {
        let total = estimate.macros * portions
        NavigationStack {
            Form {
                Section {
                    ForEach(estimate.items) { i in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(i.name)
                                Text("ca. \(num(i.grams * portions)) g, \(num(i.protein * portions)) g protein").font(.caption).foregroundStyle(Theme.steel)
                            }
                            Spacer()
                            Text("\(num(i.kcal * portions)) kcal").monospacedDigit().foregroundStyle(Theme.steel)
                        }
                    }
                } header: { Text(estimate.name) } footer: {
                    Text("Skøn med \(estimate.confidence) sikkerhed. \(estimate.note)")
                }
                Section {
                    HStack {
                        Stat(value: num(total.kcal), label: "kcal")
                        Stat(value: "\(num(total.protein)) g", label: "Protein")
                        Stat(value: "\(num(total.carbs)) g", label: "Kulhydrat")
                        Stat(value: "\(num(total.fat)) g", label: "Fedt")
                    }
                    Stepper("Jeg spiste \(num(portions * 100)) % af det", value: $portions, in: 0.25...3, step: 0.25)
                    Picker("Måltid", selection: $slot) { ForEach(MealSlot.allCases) { Text($0.title).tag($0) } }
                }
                Section {
                    Button("Tilføj") {
                        store.data.entries.append(FoodEntry(date: store.stamp(for: day), slot: slot, name: estimate.name,
                                                            amount: portions == 1 ? "skøn fra billede" : "skøn fra billede, \(num(portions * 100)) %", macros: total))
                        dismiss(); done()
                    }
                    .buttonStyle(BigButton()).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
            }
            .screen().navigationTitle("Skøn fra Claude").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } } }
        }
    }
}

/// Den manuelle vej: kopiér prompten, send billedet til Claude-appen, og indsæt svaret her.
struct ClaudeAppView: View {
    let slot: MealSlot
    let day: Date
    let done: () -> Void
    @State private var pasted: PhotoEstimate?
    @State private var message: String?

    var body: some View {
        List {
            Section {
                Button {
                    UIPasteboard.general.string = ClaudeReply.prompt
                    message = "Prompten er kopieret. Åbn Claude, vedhæft billedet, og indsæt prompten."
                } label: { Label { Text("1. Kopiér prompten") } icon: { BadgeIcon(systemName: "doc.on.doc") } }
                HStack {
                    Label { Text("2. Indsæt svaret fra Claude") } icon: { BadgeIcon(systemName: "doc.on.clipboard") }
                    Spacer()
                    // Systemets egen indsæt-knap, så iOS ikke spørger om lov hver gang.
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in
                            if let e = strings.first.flatMap(ClaudeReply.parse) { pasted = e; message = nil }
                            else { message = "Det, du har kopieret, er ikke et svar fra Claude i det rigtige format. Kopiér hele svaret i Claude, og prøv igen." }
                        }
                    }
                    .labelStyle(.titleOnly).tint(Theme.signal).foregroundStyle(Theme.onSignal)
                }
                if let message { Text(message).font(.footnote).foregroundStyle(Theme.ink) }
            } footer: {
                Text("Bruger dit Claude-abonnement i stedet for en API-nøgle. Du kan også lave en genvej i Genveje med handlingerne \"Hent prompt til madbillede\" og \"Log mad fra Claudes svar\".")
            }
        }
        .screen().navigationTitle("Med Claude-appen").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $pasted) { e in EstimateReview(estimate: e, day: day, slot: slot, done: done) }
    }
}
