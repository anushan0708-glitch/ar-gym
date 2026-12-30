@preconcurrency import ActivityKit
import Foundation

/// Holder låseskærmens træningsvisning i gang. Gør ingenting, hvis Live-aktiviteter er slået fra på telefonen.
@MainActor enum LiveWorkout {
    private static var activity: Activity<WorkoutActivityAttributes>?
    private static var sent: WorkoutActivityAttributes.ContentState?

    static func show(workout: String, start: Date, exercise: String, detail: String, restEnd: Date?) {
        let state = WorkoutActivityAttributes.ContentState(exercise: exercise, detail: detail, restEnd: restEnd)
        if activity == nil { activity = Activity<WorkoutActivityAttributes>.activities.first }
        if let a = activity, a.attributes.start != start { end() }
        guard state != sent || activity == nil else { return }
        let content = ActivityContent(state: state, staleDate: restEnd)
        if let a = activity {
            sent = state
            Task { await a.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            activity = try? Activity.request(attributes: .init(workoutName: workout, start: start), content: content)
            sent = activity == nil ? nil : state
        }
    }

    static func end() {
        let all = Activity<WorkoutActivityAttributes>.activities
        activity = nil; sent = nil
        Task { for a in all { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}
