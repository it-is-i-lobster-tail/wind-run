//
//  SpeedDistance.swift
//  Wind Run
//

import Foundation

/// The race distances the Speed coach trains for (the owner, 2026-11-30): up to a marathon, no custom distances.
enum SpeedDistance: String, Codable, CaseIterable, Hashable {
    case fiveK
    case tenK
    case halfMarathon
    case marathon

    var meters: Double {
        switch self {
        case .fiveK: RaceDistance.fiveK
        case .tenK: RaceDistance.tenK
        case .halfMarathon: RaceDistance.halfMarathon
        case .marathon: RaceDistance.marathon
        }
    }

    var name: String {
        switch self {
        case .fiveK: "5K"
        case .tenK: "10K"
        case .halfMarathon: "Half"
        case .marathon: "Marathon"
        }
    }

    /// For sentences: "your 10K", "your half".
    var shortName: String {
        switch self {
        case .halfMarathon: "half"
        case .marathon: "marathon"
        default: name
        }
    }

    /// The distance coach's event for the same distance, for a handoff between the coaches.
    var goalEvent: GoalEvent {
        switch self {
        case .fiveK: .fiveK
        case .tenK: .tenK
        case .halfMarathon: .halfMarathon
        case .marathon: .marathon
        }
    }

    init?(goalEvent: GoalEvent) {
        switch goalEvent {
        case .fiveK: self = .fiveK
        case .tenK: self = .tenK
        case .halfMarathon: self = .halfMarathon
        case .marathon: self = .marathon
        case .fiftyK, .custom: return nil
        }
    }

    /// The long run that counts as having covered the distance: the distance itself for a 5K or 10K, 16 km for a half
    /// and 30 km for a marathon, which is where race-ready long runs usually stop (T04 R2).
    var coveredLongRunMeters: Double {
        switch self {
        case .fiveK, .tenK: meters
        case .halfMarathon: 16_000
        case .marathon: 30_000
        }
    }

    /// True when the runner's longest run so far covers this distance. A run within 3% counts, for GPS.
    func isCovered(byLongestRun meters: Double) -> Bool {
        meters >= coveredLongRunMeters * 0.97
    }

    /// The trial that sets paces in a benchmark week or at the end of a block: the race distance itself for a 5K or
    /// 10K, 5 km for a half or marathon (the owner, 2026-11-30; T05 R2).
    var benchmarkMeters: Double {
        switch self {
        case .fiveK, .tenK: meters
        case .halfMarathon, .marathon: 5_000
        }
    }

    /// The end-of-block test: 5 km for a 5K or 10K, 10 km for a half or marathon.
    var testMeters: Double {
        switch self {
        case .fiveK, .tenK: 5_000
        case .halfMarathon, .marathon: 10_000
        }
    }

    /// Weeks of taper before race day, race week included (T04 R8): 1 for 5K and 10K, 2 for a half, 3 for a marathon.
    var taperWeeks: Int {
        switch self {
        case .fiveK, .tenK: 1
        case .halfMarathon: 2
        case .marathon: 3
        }
    }
}
