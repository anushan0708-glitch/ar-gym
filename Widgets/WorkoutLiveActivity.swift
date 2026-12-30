import ActivityKit
import SwiftUI
import WidgetKit

@main struct ARGymWidgets: WidgetBundle {
    var body: some Widget { WorkoutLiveActivity() }
}

private let bg = Color(red: 0x0F / 255, green: 0x12 / 255, blue: 0x11 / 255)
private let signal = Color(red: 1, green: 0xD2 / 255, blue: 0x3F / 255)
private let steel = Color(red: 0x8B / 255, green: 0x93 / 255, blue: 0x8E / 255)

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
                        Text(c.attributes.start, style: .timer).monospacedDigit()
                    }
                    .font(.caption).foregroundStyle(steel).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    if let end = resting(c) {
                        Text("Pause").font(.caption.weight(.semibold)).foregroundStyle(steel)
                        Text(timerInterval: Date.now...end, countsDown: true)
                            .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(signal).multilineTextAlignment(.trailing).frame(width: 96, alignment: .trailing)
                    } else {
                        Text("Klar").font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(signal)
                        Text("næste sæt").font(.caption.weight(.semibold)).foregroundStyle(steel)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .activityBackgroundTint(bg).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading) {
                        Text(c.state.exercise).font(.headline).lineLimit(1)
                        Text(c.state.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) { clock(c).font(.title2.weight(.bold)) }
            } compactLeading: {
                Image(systemName: "dumbbell.fill").foregroundStyle(signal)
            } compactTrailing: {
                clock(c).frame(width: 48)
            } minimal: {
                Image(systemName: "dumbbell.fill").foregroundStyle(signal)
            }
        }
    }

    @ViewBuilder private func clock(_ c: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
        if let end = resting(c) {
            Text(timerInterval: Date.now...end, countsDown: true).monospacedDigit().foregroundStyle(signal).multilineTextAlignment(.trailing)
        } else {
            Text("Klar").foregroundStyle(signal)
        }
    }
}
