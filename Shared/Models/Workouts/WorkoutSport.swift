import Foundation

/// The activity performed, independent of how the workout is structured or started.
nonisolated enum WorkoutSport: String, CaseIterable, Identifiable, Codable {
    case running
    case cycling
    case hiking
    /// A run on a treadmill: running indoors, with no GPS. Distance comes from footsteps.
    case treadmill
    /// A ride on a stationary bike or a trainer, with no GPS. Distance comes from a bike sensor's wheel, or
    /// from what the rider types at the end. Lowercase, as search reads it.
    case indoorCycling = "indoorcycling"

    var id: Self { self }

    init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .running
    }

    var name: String {
        switch self {
        case .running: "Running"
        case .cycling: "Cycling"
        case .hiking: "Hiking"
        case .treadmill: "Treadmill"
        case .indoorCycling: "Indoor Cycling"
        }
    }

    var noun: String {
        switch self {
        case .running: "run"
        case .cycling: "ride"
        case .hiking: "hike"
        case .treadmill: "run"
        case .indoorCycling: "ride"
        }
    }

    var openDisplayKind: DisplayRunKind {
        switch self {
        case .running: .free
        case .cycling: .cycling
        case .hiking: .hike
        case .treadmill: .treadmill
        case .indoorCycling: .indoorCycling
        }
    }

    static func isHikeName(_ name: String) -> Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare("Hike") == .orderedSame
    }

    var systemImage: String {
        switch self {
        case .running: "figure.run"
        case .cycling: "figure.outdoor.cycle"
        case .hiking: "figure.hiking"
        case .treadmill: Self.treadmillSymbol
        case .indoorCycling: "figure.indoor.cycle"
        }
    }

    /// The treadmill's own symbol. Only treadmill workouts show it: the icon picker and the automatic match
    /// from a workout's name leave out every treadmill symbol, so it always means a treadmill run.
    static let treadmillSymbol = "figure.run.treadmill"

    /// Every treadmill symbol, kept out of the icon picker and the name match.
    static let treadmillSymbols: Set<String> = [
        "figure.run.treadmill", "figure.run.treadmill.circle", "figure.run.treadmill.circle.fill",
        "figure.walk.treadmill", "figure.walk.treadmill.circle", "figure.walk.treadmill.circle.fill",
    ]

    /// Whether the run follows GPS. A treadmill run or an indoor ride stays in one place, so its distance comes
    /// from footsteps or a bike sensor, and it has no route, map or climb.
    var usesGPS: Bool { self != .treadmill && self != .indoorCycling }

    /// Whether this is running, outdoors or on a treadmill: what the coach counts, and what reads as a run.
    var isRun: Bool { self == .running || self == .treadmill }

    /// Whether this is cycling, outdoors or in: speed instead of pace, pedal cadence and no footsteps.
    var isRide: Bool { self == .cycling || self == .indoorCycling }
}
