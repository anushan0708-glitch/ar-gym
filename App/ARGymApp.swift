import SwiftUI
import FormKit

@main struct ARGymApp: App {
    @State private var store = Store()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(\.locale, da)
                .tint(Theme.accent)
                .onChange(of: phase) { _, p in
                    if p == .active { store.today = .now; Task { await store.refreshHealth() } } else { store.saveNow() }
                }
                .task { if store.data.activeWorkout == nil { LiveWorkout.end() }; PhotoStore.fillDemo(); await store.refreshHealth() }
        }
    }
}

enum AppTab: Hashable { case today, food, training, progress }

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab = AppTab.today
    var body: some View {
        @Bindable var store = store
        Group {
            if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-figures") {
                FigureGallery(page: Int(ProcessInfo.processInfo.arguments.dropFirst(i + 1).first ?? "0") ?? 0)
            } else if !store.data.onboarded || store.data.latest == nil {
                OnboardingView()
            } else {
                TabView(selection: $tab) {
                    Tab("I dag", systemImage: "sun.max.fill", value: AppTab.today) { TodayView(tab: $tab) }
                    Tab("Mad", systemImage: "fork.knife", value: AppTab.food) { PlanView() }
                    Tab("Træning", systemImage: "dumbbell.fill", value: AppTab.training) { TrainingView() }
                    Tab("Fremgang", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) { ProgressScreen() }
                }
            }
        }
        .sheet(item: Binding(get: { ReplyInbox.shared.estimate }, set: { ReplyInbox.shared.estimate = $0 })) { e in
            EstimateReview(estimate: e, day: store.today)
        }
        .alert("Besked", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) {
            Button("OK") { store.notice = nil }
        } message: { Text(store.notice ?? "") }
    }
}
