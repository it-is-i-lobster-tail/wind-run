//
//  GPSSignal.swift
//  Wind Run
//

import Foundation

/// How GPS is doing during a run, for the run screen.
enum GPSSignal: String, Equatable {
    /// No fix good enough to count has come in yet.
    case searching
    /// Fixes are coming in and counting.
    case good
    /// No fix has counted for a while, such as under trees, between tall buildings or in a tunnel.
    case weak
}
