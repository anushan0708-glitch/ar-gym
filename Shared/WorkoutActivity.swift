import ActivityKit
import Foundation

/// Det låseskærmen viser under en træning: næste sæt og hvornår pausen slutter.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var exercise: String
        var detail: String
        var restEnd: Date?
    }
    var workoutName: String
    var start: Date
}
