import Foundation

// The engine reads only these parts of the app's distance setting.
enum DistanceUnit: String {
    case kilometers, miles
    static let storageKey = "distanceUnit"
    var meters: Double { self == .miles ? 1609.344 : 1000 }
}

// The engine matches sports by their stored names.
enum WorkoutSport: String {
    case running, cycling, hiking, treadmill
}
