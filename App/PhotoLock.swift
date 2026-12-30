import SwiftUI
import LocalAuthentication

/// Låser fremskridtsfotos bag Face ID eller telefonens kode. Låser igen, når appen forlades.
struct PhotoLock<Content: View>: View {
    /// Sættes, når låsen vises uden en tilbage-pil øverst. Ellers er pilen den eneste vej tilbage.
    var closable = false
    @ViewBuilder var content: () -> Content
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var open = false
    @State private var problem: String?

    var body: some View {
        Group {
            if open { content() } else { locked }
        }
        .task { if !open { await unlock() } }
        .onChange(of: phase) { _, p in if p == .background { open = false } }
    }

    private var locked: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(Theme.steel)
            Text("Dine billeder er låst").font(.headline).foregroundStyle(Theme.ink)
            if let problem { Text(problem).font(.subheadline).foregroundStyle(Theme.steel).multilineTextAlignment(.center) }
            Button("Lås op") { Task { await unlock() } }.buttonStyle(BigButton())
            if closable {
                Button { dismiss() } label: { Text("Luk").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
            }
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.bg)
    }

    private func unlock() async {
        let ctx = LAContext()
        var err: NSError?
        // Face ID, og telefonens kode hvis Face ID ikke virker.
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            // Telefonen har ingen kode: der er intet at låse med.
            if (err as? LAError)?.code == .passcodeNotSet { open = true }
            else { problem = "Telefonen kan ikke låse op lige nu. Prøv igen." }
            return
        }
        do {
            if try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Lås dine fremskridtsfotos op") { open = true; problem = nil }
        } catch {
            problem = "Det lykkedes ikke at låse op."
        }
    }
}
