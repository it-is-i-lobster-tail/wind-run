//
//  HeartRateBlock.swift
//  Wind Run
//

import Foundation

/// Why a run with heart rate turned on has none from the start.
enum HeartRateBlock: String {
    /// Health doesn't let Wind Run record workouts, and heart rate comes through a workout session.
    case healthNotAllowed
    /// The workout session couldn't start.
    case couldNotStart
}
