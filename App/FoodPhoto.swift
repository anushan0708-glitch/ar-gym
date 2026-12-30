import SwiftUI
import PhotosUI
import Security
import FormKit

/// API-nøglen til Claude ligger kun i telefonens nøglering. Den kommer aldrig i appens data eller i en backup.
enum ClaudeKey {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.example.argym.claude", kSecAttrAccount as String: "api-key"]
    }
    static func load() -> String? {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func save(_ key: String) {
        SecItemDelete(query as CFDictionary)
        var q = query
        q[kSecValueData as String] = Data(key.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
    static func delete() { SecItemDelete(query as CFDictionary) }
}

/// Claudes skøn over et måltid på et billede.
struct PhotoEstimate: Decodable {
    struct Item: Decodable, Identifiable {
        let name: String
        let grams, kcal, protein, carbs, fat: Double
        var id: String { name + "\(grams)" }
    }
    let name: String
    let items: [Item]
    let confidence: String
    let note: String
    var macros: Macros {
        items.reduce(Macros()) { $0 + Macros(kcal: $1.kcal, protein: $1.protein, carbs: $1.carbs, fat: $1.fat) }
    }
}

enum FoodVision {
    struct Failure: Error { let message: String }

    private static let system = """
    Du vurderer mad på et billede til en dansk kalorietæller. Find hver del af måltidet, skøn vægten i gram ud fra \
    tallerkenens størrelse, bestik og almindelige portioner, og regn kalorier, protein, kulhydrat og fedt for hver del. \
    Vær realistisk frem for forsigtig: mad lavet af andre indeholder ofte mere fedt, end man kan se. \
    Brugerens note fortæller, hvad du ikke kan se, og den vinder over dit eget gæt. \
    name er et kort dansk navn for hele måltidet. confidence er lav, middel eller høj. \
    note er én kort sætning om det, der gør skønnet usikkert. Viser billedet ikke mad, er items tom, og note forklarer hvorfor. Svar på dansk.
    """

    private static var schema: [String: Any] {
        let number: [String: Any] = ["type": "number"], string: [String: Any] = ["type": "string"]
        let item: [String: Any] = ["type": "object", "additionalProperties": false,
                                   "properties": ["name": string, "grams": number, "kcal": number, "protein": number, "carbs": number, "fat": number],
                                   "required": ["name", "grams", "kcal", "protein", "carbs", "fat"]]
        return ["type": "object", "additionalProperties": false,
                "properties": ["name": string, "items": ["type": "array", "items": item],
                               "confidence": ["type": "string", "enum": ["lav", "middel", "høj"]], "note": string],
                "required": ["name", "items", "confidence", "note"]]
    }

    /// Sender billedet til Claude og får et skøn tilbage. Billedet gemmes ikke i appen.
    static func estimate(jpeg: Data, hint: String, key: String) async throws -> PhotoEstimate {
        let text = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: [String: Any] = [
            "model": "claude-opus-5-6",
            "max_tokens": 8000,
            "system": system,
            "output_config": ["effort": "medium", "format": ["type": "json_schema", "schema": schema]],
            "fallbacks": "default",
            "messages": [["role": "user", "content": [
                ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]],
                ["type": "text", "text": text.isEmpty ? "Hvad er der i dette måltid?" : "Hvad er der i dette måltid? Note: \(text)"],
            ]]],
        ]
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: req) }
        catch { throw Failure(message: "Ingen forbindelse til Claude. Tjek nettet og prøv igen.") }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let detail = ((json["error"] as? [String: Any])?["message"] as? String) ?? ""
            switch status {
            case 401, 403: throw Failure(message: "API-nøglen virker ikke. Tjek den, eller læg en ny ind.")
            case 429: throw Failure(message: "For mange forespørgsler lige nu. Vent lidt og prøv igen.")
            case 500...: throw Failure(message: "Claude er overbelastet lige nu. Prøv igen om lidt.")
            default:
                throw Failure(message: detail.localizedCaseInsensitiveContains("credit")
                              ? "Der er ingen penge på API-kontoen. Fyld op under Billing i Claude Console."
                              : "Claude afviste forespørgslen (\(status)). \(detail)")
            }
        }
        // Kun et færdigt svar må læses. Alt andet kan være afbrudt eller ufuldstændigt.
        let stop = json["stop_reason"] as? String
        guard stop == "end_turn" else {
            throw Failure(message: stop == "refusal" ? "Claude ville ikke vurdere billedet. Prøv et andet billede."
                          : "Svaret blev ikke færdigt. Prøv igen.")
        }
        let texts = (json["content"] as? [[String: Any]] ?? []).filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }
        guard let last = texts.last, let estimate = try? JSONDecoder().decode(PhotoEstimate.self, from: Data(last.utf8)) else {
            throw Failure(message: "Svaret kunne ikke læses. Prøv igen.")
        }
        return estimate
    }

    /// Skaleret ned, så billedet er hurtigt at sende og billigt at læse.
    static func jpeg(_ image: UIImage, side: CGFloat = 1568) -> Data? {
        let scale = min(1, side / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return small.jpegData(compressionQuality: 0.75)
    }
}

/// Tag et billede af maden, få et skøn, ret det til og log det.
struct PhotoFoodView: View {
    let slot: MealSlot
    let day: Date
    let done: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var key = ClaudeKey.load()
    @State private var newKey = ""
    @State private var image: UIImage?
    @State private var picked: PhotosPickerItem?
    @State private var camera = false
    @State private var hint = ""
    @State private var loading = false
    @State private var problem: String?
    @State private var estimate: PhotoEstimate?
    @State private var portions = 1.0
    @State private var mealSlot: MealSlot

    init(slot: MealSlot, day: Date, done: @escaping () -> Void) {
        self.slot = slot; self.day = day; self.done = done
        _mealSlot = State(initialValue: slot)
    }

    var body: some View {
        NavigationStack {
            Form {
                if key == nil { keySection } else { photoSection; resultSection }
            }
            .screen().keyboardDone()
            .navigationTitle("Billede af maden").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } }
                if key != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button("Fjern API-nøglen", role: .destructive) { ClaudeKey.delete(); key = nil; estimate = nil; image = nil }
                        } label: { Image(systemName: "key.fill") }.accessibilityLabel("API-nøgle")
                    }
                }
            }
            .fullScreenCover(isPresented: $camera) { CameraPicker { image = $0; estimate = nil; problem = nil }.ignoresSafeArea() }
            .onChange(of: picked) { _, item in
                guard let item else { return }
                Task {
                    if let d = try? await item.loadTransferable(type: Data.self), let i = UIImage(data: d) { image = i; estimate = nil; problem = nil }
                    picked = nil
                }
            }
        }
    }

    @ViewBuilder private var keySection: some View {
        Section {
            SecureField("API-nøgle (sk-ant-…)", text: $newKey).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Gem nøglen") {
                let k = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
                ClaudeKey.save(k); key = k; newKey = ""
            }
            .disabled(newKey.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
        } header: { Text("Første gang") } footer: {
            Text("Appen sender billedet til Claude hos Anthropic for at få et skøn. Det kræver din egen API-nøgle fra Claude Console (platform.claude.com) og koster lidt pr. billede. Nøglen gemmes kun i telefonens nøglering. Anthropic gemmer forespørgsler i op til 30 dage.")
        }
    }

    @ViewBuilder private var photoSection: some View {
        Section {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 240).frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radius)).listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { camera = true } label: { Label(image == nil ? "Tag billede" : "Tag et nyt billede", systemImage: "camera.fill") }
            }
            PhotosPicker(selection: $picked, matching: .images) { Label("Vælg fra Billeder", systemImage: "photo.on.rectangle") }
            TextField("Note, fx \"stor portion\" eller \"stegt i smør\" (valgfrit)", text: $hint, axis: .vertical)
        } footer: { Text("Hele tallerkenen skal være med, gerne lidt skråt oppefra. Billedet gemmes ikke i appen.") }
        if image != nil, estimate == nil {
            Section {
                if loading {
                    HStack { ProgressView(); Text("Claude kigger på billedet …").foregroundStyle(Theme.steel) }
                } else {
                    Button("Beregn et skøn") { run() }.buttonStyle(BigButton()).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                if let problem { Text(problem).font(.footnote).foregroundStyle(Theme.ink) }
            }
        }
    }

    @ViewBuilder private var resultSection: some View {
        if let e = estimate {
            if e.items.isEmpty {
                Section { Text(e.note.isEmpty ? "Der blev ikke fundet mad på billedet." : e.note) }
            } else {
                let total = e.macros * portions
                Section {
                    ForEach(e.items) { i in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(i.name)
                                Text("ca. \(num(i.grams * portions)) g, \(num(i.protein * portions)) g protein").font(.caption).foregroundStyle(Theme.steel)
                            }
                            Spacer()
                            Text("\(num(i.kcal * portions)) kcal").monospacedDigit().foregroundStyle(Theme.steel)
                        }
                    }
                } header: { Text(e.name) } footer: {
                    Text("Skøn med \(e.confidence) sikkerhed. \(e.note)")
                }
                Section {
                    HStack {
                        Stat(value: num(total.kcal), label: "kcal")
                        Stat(value: "\(num(total.protein)) g", label: "Protein")
                        Stat(value: "\(num(total.carbs)) g", label: "Kulhydrat")
                        Stat(value: "\(num(total.fat)) g", label: "Fedt")
                    }
                    Stepper("Jeg spiste \(num(portions * 100)) % af det", value: $portions, in: 0.25...3, step: 0.25)
                    Picker("Måltid", selection: $mealSlot) { ForEach(MealSlot.allCases) { Text($0.title).tag($0) } }
                }
                Section {
                    Button("Tilføj") {
                        store.data.entries.append(FoodEntry(date: store.stamp(for: day), slot: mealSlot, name: e.name,
                                                            amount: portions == 1 ? "skøn fra billede" : "skøn fra billede, \(num(portions * 100)) %", macros: total))
                        dismiss(); done()
                    }
                    .buttonStyle(BigButton()).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    Button("Beregn igen") { estimate = nil; run() }
                }
            }
        }
    }

    private func run() {
        guard let image, let key, let data = FoodVision.jpeg(image) else { return }
        loading = true; problem = nil
        Task {
            do { estimate = try await FoodVision.estimate(jpeg: data, hint: hint, key: key); portions = 1 }
            catch let f as FoodVision.Failure { problem = f.message }
            catch { problem = "Noget gik galt. Prøv igen." }
            loading = false
        }
    }
}

/// Systemets kamera til ét billede.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let vc = UIImagePickerController()
        vc.sourceType = .camera
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    @MainActor final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let i = info[.originalImage] as? UIImage { parent.onImage(i) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
