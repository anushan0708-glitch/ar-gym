import AVFoundation
import PhotosUI
import SwiftUI

/// Vejledning først, derefter de tre stillinger efter hinanden.
struct PhotoCaptureFlow: View {
    @Environment(\.dismiss) private var dismiss
    @State private var ready = false
    /// Dagen ligger fast, også hvis klokken passerer midnat undervejs.
    @State private var day = Date.now
    private let store = PhotoStore.shared

    var body: some View {
        NavigationStack {
            Group {
                if ready { PhotoCaptureView(day: day) } else { intro }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } } }
        }
    }

    private var intro: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Før du tager billeder").font(.title2.bold()).foregroundStyle(Theme.ink)
                row("sun.max", "Samme lys", "Stå samme sted, og tænd det samme lys.")
                row("clock", "Samme tidspunkt", "Om morgenen, før du spiser.")
                row("ruler", "Samme afstand", "Hele kroppen skal være med.")
                row("iphone", "Telefonen i navlehøjde", "Stil den lodret op ad noget fast.")
                if let s = store.session(on: day) {
                    Text(s.poses.count == PhotoPose.allCases.count ? "Du har allerede billeder fra i dag. Nye billeder erstatter dem." : "Du mangler nogle billeder fra i dag. Vi fortsætter med dem.")
                        .font(.subheadline).foregroundStyle(Theme.ink).card()
                }
                Button("Start") { ready = true }.buttonStyle(BigButton())
            }
            .padding(20)
        }
    }
    private func row(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.title3).frame(width: 30).foregroundStyle(Theme.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(text).font(.subheadline).foregroundStyle(Theme.steel)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct PhotoCaptureView: View {
    let day: Date
    private enum Access { case waiting, ready, denied, missing }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AppStorage("photoFront") private var front = true
    @AppStorage("photoTimer") private var seconds = 10
    @AppStorage("photoGhost") private var showGhost = true
    @State private var camera = PhotoCamera()
    @State private var access = Access.waiting
    @State private var poses: [PhotoPose]
    @State private var index = 0
    @State private var ghost: UIImage?
    @State private var countdown: Int?
    @State private var shot: Task<Void, Never>?
    @State private var taken: (jpeg: Data, image: UIImage)?
    @State private var picked: PhotosPickerItem?
    @State private var problem: String?
    private let store = PhotoStore.shared

    init(day: Date) {
        self.day = day
        let have = PhotoStore.shared.session(on: day)?.poses ?? []
        let missing = PhotoPose.allCases.filter { !have.contains($0) }
        _poses = State(initialValue: missing.isEmpty ? PhotoPose.allCases : missing)
    }
    private var pose: PhotoPose { poses[index] }

    var body: some View {
        VStack(spacing: 16) {
            picture
            if taken != nil { review } else if access == .ready { controls } else if access != .waiting { importControls }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.top, 8)
        .navigationTitle("\(pose.title) (\(index + 1) af \(poses.count))")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Spring over", action: next).disabled(shot != nil) }
        }
        .task(id: front) { await open() }
        .task(id: pose) {
            ghost = nil
            if let s = store.latest(pose) { ghost = await store.image(s, pose, maxPixel: 1400) }
        }
        .task(id: picked) { await load() }
        .onChange(of: phase) { _, p in if p != .active { cancelShot() } }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            cancelShot()
            camera.stop()
        }
        .alert("Det lykkedes ikke", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {} message: { Text(problem ?? "") }
    }

    private var picture: some View {
        Theme.rail.aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let taken {
                    Image(uiImage: taken.image).resizable().scaledToFit()
                } else if access == .ready {
                    PhotoPreview(session: camera.session)
                    if showGhost, let ghost {
                        // Det forreste kamera vises som et spejl, så omridset vendes også.
                        Color.clear.overlay { Image(uiImage: ghost).resizable().scaledToFill() }.clipped()
                            .scaleEffect(x: front ? -1 : 1).opacity(0.35).allowsHitTesting(false).accessibilityHidden(true)
                    }
                    if let countdown {
                        Text("\(countdown)").font(.system(size: 120, weight: .heavy)).monospacedDigit().foregroundStyle(Theme.ink)
                            .frame(width: 200, height: 200).background(.regularMaterial, in: Circle())
                            .accessibilityLabel("\(countdown) sekunder")
                    }
                } else if access == .waiting {
                    ProgressView()
                } else {
                    ContentUnavailableView(access == .denied ? "Appen må ikke bruge kameraet" : "Intet kamera her", systemImage: "camera",
                                           description: Text(access == .denied ? "Giv adgang i Indstillinger, eller vælg et billede, du allerede har." : "Vælg et billede, du allerede har."))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }

    private var controls: some View {
        VStack(spacing: 14) {
            Picker("Selvudløser", selection: $seconds) {
                Text("Uden tid").tag(0)
                Text("3 sek.").tag(3)
                Text("10 sek.").tag(10)
            }
            .pickerStyle(.segmented).disabled(shot != nil)
            HStack {
                side("arrow.triangle.2.circlepath.camera", front ? "Bagkamera" : "Selfiekamera") { front.toggle() }.disabled(shot != nil)
                Button { shot == nil ? shoot() : cancelShot() } label: {
                    Image(systemName: countdown == nil ? "camera.fill" : "xmark").font(.title).foregroundStyle(Theme.bg)
                        .frame(width: 76, height: 76).background(Theme.ink, in: Circle())
                }
                .disabled(shot != nil && countdown == nil)
                .accessibilityLabel(countdown == nil ? "Tag billede" : "Stop nedtælling")
                side(showGhost ? "person.fill" : "person", showGhost ? "Skjul omrids" : "Vis omrids") { showGhost.toggle() }.disabled(ghost == nil)
            }
        }
    }
    private func side(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) { Image(systemName: icon).font(.title2); Text(title).font(.caption) }
                .frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
        }
        .tint(Theme.ink)
    }

    private var importControls: some View {
        VStack(spacing: 12) {
            PhotosPicker("Vælg billede", selection: $picked, matching: .images).buttonStyle(BigButton())
            if access == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Åbn Indstillinger", destination: url).tint(Theme.ink)
            }
        }
    }

    private var review: some View {
        VStack(spacing: 12) {
            Button("Brug billedet", action: use).buttonStyle(BigButton())
            Button(access == .ready ? "Tag om" : "Vælg et andet") { taken = nil; picked = nil }
                .tint(Theme.ink).frame(minHeight: 44)
        }
    }

    private func open() async {
        guard PhotoCamera.isAvailable else { access = .missing; return }
        guard await AVCaptureDevice.requestAccess(for: .video) else { access = .denied; return }
        // Skærmen kan være lukket, mens der blev spurgt om lov.
        guard !Task.isCancelled else { return }
        let ok = await camera.start(front: front)
        if !Task.isCancelled { access = ok ? .ready : .missing }
    }
    private func shoot() {
        shot = Task {
            for left in stride(from: seconds, to: 0, by: -1) {
                countdown = left
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            countdown = nil
            let data = await camera.take()
            var result: (jpeg: Data, image: UIImage)?
            if let data { result = await photoPrepare(data) }
            if Task.isCancelled { return }
            shot = nil
            if let result { taken = result } else { problem = "Kameraet tog ikke noget billede. Prøv igen." }
        }
    }
    private func cancelShot() {
        shot?.cancel()
        shot = nil
        countdown = nil
    }
    private func load() async {
        guard let item = picked else { return }
        var result: (jpeg: Data, image: UIImage)?
        if let data = try? await item.loadTransferable(type: Data.self) { result = await photoPrepare(data) }
        if Task.isCancelled { return }
        if let result { taken = result } else { problem = "Billedet kunne ikke læses. Vælg et andet."; picked = nil }
    }
    private func use() {
        guard let taken else { return }
        do {
            try store.save(taken.jpeg, pose: pose, on: day)
            next()
        } catch { problem = "Billedet blev ikke gemt: \(error.localizedDescription)" }
    }
    private func next() {
        guard index + 1 < poses.count else { dismiss(); return }
        taken = nil
        picked = nil
        index += 1
    }
}

/// Henter et billede, han allerede har, til en valgt dag og stilling.
struct PhotoImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pose = PhotoPose.front
    @State private var date = Date.now
    @State private var picked: PhotosPickerItem?
    @State private var ready: (jpeg: Data, image: UIImage)?
    @State private var problem: String?
    private let store = PhotoStore.shared

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Stilling", selection: $pose) { ForEach(PhotoPose.allCases) { Text($0.title).tag($0) } }
                    DatePicker("Dato", selection: $date, in: ...Date.now, displayedComponents: .date).environment(\.locale, photoLocale)
                } footer: {
                    if store.session(on: date)?.poses.contains(pose) == true {
                        Text("Der er allerede et billede fra den dag i samme stilling. Det bliver erstattet.")
                    }
                }
                Section {
                    PhotosPicker(ready == nil ? "Vælg billede" : "Vælg et andet billede", selection: $picked, matching: .images).tint(Theme.ink)
                    if let ready {
                        Image(uiImage: ready.image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 360)
                            .accessibilityLabel("Det valgte billede")
                    }
                } footer: { Text(problem ?? "Appen gemmer sin egen kopi. Originalen i Fotos bliver ikke ændret.") }
            }
            .screen()
            .navigationTitle("Hent billede").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuller") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Gem", action: save).disabled(ready == nil) }
            }
            .task(id: picked) { await load() }
        }
    }
    private func load() async {
        guard let item = picked else { return }
        ready = nil
        problem = nil
        var result: (jpeg: Data, image: UIImage)?
        if let data = try? await item.loadTransferable(type: Data.self) { result = await photoPrepare(data) }
        if Task.isCancelled { return }
        ready = result
        if result == nil { problem = "Billedet kunne ikke læses. Vælg et andet." }
    }
    private func save() {
        guard let ready else { return }
        do {
            try store.save(ready.jpeg, pose: pose, on: date)
            dismiss()
        } catch { problem = "Billedet blev ikke gemt: \(error.localizedDescription)" }
    }
}
