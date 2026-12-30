import SwiftUI

let photoLocale = Locale(identifier: "da_DK")
/// Med årstal, fordi billeder sammenlignes over lang tid.
func photoDate(_ d: Date) -> String { d.formatted(.dateTime.day().month(.wide).year().locale(photoLocale)) }

/// Fremskridtsfotos: tag nye, sammenlign to datoer og se alle.
struct PhotosScreen: View {
    @State private var capturing = false
    @State private var importing = false
    @State private var removing: PhotoSession?
    @State private var problem: String?
    private let store = PhotoStore.shared

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(status).font(.headline).foregroundStyle(Theme.ink)
                    Text(PhotoStore.guide).font(.subheadline).foregroundStyle(Theme.steel)
                    Button("Tag billeder") { capturing = true }.buttonStyle(BigButton())
                    Button("Hent et billede, du allerede har") { importing = true }.tint(Theme.ink).frame(maxWidth: .infinity, minHeight: 44)
                }
                .card()
                if store.sessions.count > 1 { PhotoCompare() }
                ForEach(store.sessions) { card($0) }
                Text("Billederne ligger kun i appen på denne telefon. De er ikke med i backup, så de forsvinder, hvis du sletter appen.")
                    .font(.caption).foregroundStyle(Theme.steel)
            }
            .padding(16)
        }
        .background(Theme.bg)
        .navigationTitle("Fremskridtsfotos")
        .fullScreenCover(isPresented: $capturing) { PhotoCaptureFlow() }
        .sheet(isPresented: $importing) { PhotoImportView() }
        .alert("Billederne blev ikke slettet", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {} message: { Text(problem ?? "") }
    }

    private var status: String {
        guard let last = store.latestDate else { return "Tag de første billeder" }
        return store.isDue ? "Det er tid til nye billeder" : "Sidste billeder: \(photoDate(last))"
    }

    private func card(_ s: PhotoSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(photoDate(s.date)).font(.headline).foregroundStyle(Theme.ink)
                Spacer()
                Button { removing = s } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                    .tint(Theme.ink).accessibilityLabel("Slet billederne fra \(photoDate(s.date))")
                    .confirmationDialog("Slet alle billeder fra \(photoDate(s.date))?", isPresented: Binding(get: { removing == s }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                        Button("Slet billederne", role: .destructive) {
                            do { try store.delete(s) } catch { problem = error.localizedDescription }
                        }
                        Button("Annuller", role: .cancel) {}
                    } message: { Text("De kan ikke hentes tilbage.") }
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(PhotoPose.allCases) { pose in
                    VStack(spacing: 4) {
                        if s.poses.contains(pose) {
                            NavigationLink { PhotoDetail(session: s, pose: pose) } label: { PhotoTile(session: s, pose: pose, maxPixel: 500) }
                                .buttonStyle(.plain)
                        } else {
                            PhotoTile(session: s, pose: pose, maxPixel: 500)
                        }
                        Text(pose.title).font(.caption).foregroundStyle(Theme.steel)
                    }
                }
            }
        }
        .card()
    }
}

/// To datoer side om side i samme stilling. Starter med de første og de nyeste billeder.
struct PhotoCompare: View {
    @State private var pose = PhotoPose.front
    @State private var leftID: String?
    @State private var rightID: String?
    private let store = PhotoStore.shared

    var body: some View {
        if let first = store.sessions.last, let latest = store.sessions.first {
            let left = store.sessions.first { $0.id == leftID } ?? first
            let right = store.sessions.first { $0.id == rightID } ?? latest
            VStack(alignment: .leading, spacing: 12) {
                Text("Sammenlign").font(.headline).foregroundStyle(Theme.ink)
                Picker("Stilling", selection: $pose) { ForEach(PhotoPose.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                HStack(alignment: .top, spacing: 8) {
                    column(left, "Venstre dato") { leftID = $0 }
                    column(right, "Højre dato") { rightID = $0 }
                }
            }
            .card()
        }
    }
    private func column(_ s: PhotoSession, _ label: String, choose: @escaping @MainActor (String) -> Void) -> some View {
        VStack(spacing: 4) {
            PhotoTile(session: s, pose: pose, maxPixel: 1000)
            Menu {
                Picker(label, selection: Binding(get: { s.id }, set: choose)) {
                    ForEach(store.sessions) { Text(photoDate($0.date)).tag($0.id) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(photoDate(s.date)).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .tint(Theme.ink).accessibilityLabel("\(label): \(photoDate(s.date))")
        }
    }
}

struct PhotoDetail: View {
    let session: PhotoSession
    let pose: PhotoPose
    @Environment(\.dismiss) private var dismiss
    @State private var asking = false
    @State private var problem: String?

    var body: some View {
        PhotoTile(session: session, pose: pose, maxPixel: 2400, whole: true).padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
            .navigationTitle("\(pose.title), \(photoDate(session.date))").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { asking = true } label: { Image(systemName: "trash") }.accessibilityLabel("Slet billedet")
                        .confirmationDialog("Slet billedet?", isPresented: $asking, titleVisibility: .visible) {
                            Button("Slet billedet", role: .destructive) {
                                do { try PhotoStore.shared.delete(session, pose: pose); dismiss() } catch { problem = error.localizedDescription }
                            }
                            Button("Annuller", role: .cancel) {}
                        } message: { Text("Det kan ikke hentes tilbage.") }
                }
            }
            .alert("Billedet blev ikke slettet", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {} message: { Text(problem ?? "") }
    }
}

/// Et gemt billede. Beskæres til 3:4, medmindre `whole` er sat.
struct PhotoTile: View {
    let session: PhotoSession
    let pose: PhotoPose
    let maxPixel: Int
    var whole = false
    @State private var image: UIImage?
    private let store = PhotoStore.shared

    var body: some View {
        Group {
            if whole, let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Theme.rail.aspectRatio(3 / 4, contentMode: .fit)
                    .overlay {
                        if let image {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else if !session.poses.contains(pose) {
                            Text("Intet billede").font(.caption).foregroundStyle(Theme.steel)
                        }
                    }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement()
        .accessibilityLabel(session.poses.contains(pose) ? "\(pose.title), \(photoDate(session.date))" : "\(pose.title): intet billede")
        .task(id: "\(session.id) \(pose.rawValue) \(store.version)") {
            image = await store.image(session, pose, maxPixel: maxPixel)
        }
    }
}
