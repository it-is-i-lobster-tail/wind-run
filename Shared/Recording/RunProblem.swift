//
//  RunProblem.swift
//  Wind Run
//

import Foundation

/// Something a run has lost that the runner would want to know about now, not at the finish. Each one buzzes
/// once a run. Weak GPS isn't one: it comes and goes under trees and bridges.
enum RunProblem: String, Hashable {
    /// Nothing can measure distance: Location or Precise Location is off, or a treadmill run has no step counter.
    case noDistance
    /// Heart rate was coming in and stopped.
    case heartRateLost

    /// `hadHeartRate` keeps a run that never had a reading quiet, such as one without a strap.
    static func all(
        usesGPS: Bool,
        locationOff: Bool,
        hasNoStepDistance: Bool,
        heartRateStopped: Bool,
        hadHeartRate: Bool,
        heartRateSilent: Bool
    ) -> Set<RunProblem> {
        var problems: Set<RunProblem> = []
        if (usesGPS ? locationOff : hasNoStepDistance) { problems.insert(.noDistance) }
        if heartRateStopped || (hadHeartRate && heartRateSilent) { problems.insert(.heartRateLost) }
        return problems
    }
}
