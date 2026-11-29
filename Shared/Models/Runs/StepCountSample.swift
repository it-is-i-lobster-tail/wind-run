//
//  StepCountSample.swift
//  Wind Run
//

import Foundation

/// Steps counted over a stretch of a run, as the workout session collected them.
struct StepCountSample: Codable, Equatable {
    var start: Date
    var end: Date
    var count: Double
    /// The meters the pedometer says these steps covered. Kept for treadmill runs, whose distance is
    /// measured from steps; nil otherwise, and for samples from the workout session or older versions.
    var meters: Double? = nil

    /// Steps per minute over the stretch.
    var stepsPerMinute: Double? {
        let seconds = end.timeIntervalSince(start)
        return seconds > 0 ? count / seconds * 60 : nil
    }
}
