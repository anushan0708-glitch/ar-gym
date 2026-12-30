import ActivityKit
import SwiftUI
import WidgetKit

@main struct ARGymWidgets: WidgetBundle {
    var body: some Widget { WorkoutLiveActivity() }
}

private let bg = Color(red: 0x0F / 255, green: 0x12 / 255, blue: 0x11 / 255)
private let signal = Color(red: 1, green: 0xD2 / 255, blue: 0x3F / 255)
private let steel = Color(red: 0x8B / 255, green: 0x93 / 255, blue: 0x8E / 255)

/// Tid som m:ss. Dansk opsætning skriver tiden med punktum, så tallene får en opsætning med kolon.
/// Tiden skrives altid med kolon (1:59). Dansk sprog på et ur giver punktum, så uret bruger britisk format.
/// Når skærmen er dæmpet, skriver systemet den forløbne tid med engelske ord ("< 1 minute"), så den skjules dér.
private struct Clock: View {
    let range: ClosedRange<Date>
    let down: Bool
    var hideWhenDimmed = false
    @Environment(\.isLuminanceReduced) private var dimmed
    var body: some View {
        if !(dimmed && hideWhenDimmed) {
            Text(timerInterval: range, countsDown: down).monospacedDigit()
                .environment(\.locale, Locale(identifier: "en_GB"))
        }
    }
}
private let danish = Locale(identifier: "da_DK")

/// Pausen tæller ned af sig selv. Når den er slut, tegner systemet visningen igen (isStale), og den skifter til "Klar".
private func resting(_ c: ActivityViewContext<WorkoutActivityAttributes>) -> Date? {
    guard let end = c.state.restEnd, !c.isStale, end > .now else { return nil }
    return end
}

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { c in
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.state.exercise).font(.headline).foregroundStyle(.white).lineLimit(1)
                    Text(c.state.detail).font(.subheadline).foregroundStyle(steel).lineLimit(1)
                    HStack(spacing: 4) {
                        Text(c.attributes.workoutName)
                        Clock(range: c.attributes.start...c.attributes.start.addingTimeInterval(12 * 3600), down: false, hideWhenDimmed: true)
                    }
                    .font(.caption).foregroundStyle(steel).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    if let end = resting(c) {
                        Text("Pause").font(.caption.weight(.semibold)).foregroundStyle(steel)
                        Clock(range: Date.now...end, down: true)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(signal).multilineTextAlignment(.trailing).frame(width: 96, alignment: .trailing)
                    } else {
                        Text("Klar").font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(signal)
                        Text("næste sæt").font(.caption.weight(.semibold)).foregroundStyle(steel)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .environment(\.locale, danish)
            .activityBackgroundTint(bg).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading) {
                        Text(c.state.exercise).font(.headline).lineLimit(1)
                        Text(c.state.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .environment(\.locale, danish)
                }
                DynamicIslandExpandedRegion(.trailing) { clock(c).font(.title2.weight(.bold)).environment(\.locale, danish) }
            } compactLeading: {
                Image(systemName: "dumbbell.fill").foregroundStyle(signal)
            } compactTrailing: {
                clock(c).frame(width: 48).environment(\.locale, danish)
            } minimal: {
                Image(systemName: "dumbbell.fill").foregroundStyle(signal)
            }
        }
    }

    @ViewBuilder private func clock(_ c: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
        if let end = resting(c) {
            Clock(range: Date.now...end, down: true).foregroundStyle(signal).multilineTextAlignment(.trailing)
        } else {
            Text("Klar").foregroundStyle(signal)
        }
    }
}
