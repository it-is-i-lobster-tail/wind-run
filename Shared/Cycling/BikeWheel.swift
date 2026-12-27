//
//  BikeWheel.swift
//  Wind Run
//

import Foundation

/// How far the bike goes in one turn of the wheel, which turns a sensor's count into distance.
nonisolated enum BikeWheel {
    /// Millimeters round the tire.
    static let storageKey = "bikeWheelMillimeters"
    /// A 700 × 25C road tire.
    static let standard: Double = 2105
    /// From a small folding bike to a large mountain bike.
    static let range: ClosedRange<Double> = 900...2500

    struct Size: Identifiable, Hashable, Sendable {
        let name: String
        let millimeters: Double
        var id: String { name }
    }

    /// Common tires and their usual circumferences. A tire's own can differ by a percent or so.
    static let sizes: [Size] = [
        Size(name: "700 × 23C", millimeters: 2096),
        Size(name: "700 × 25C", millimeters: 2105),
        Size(name: "700 × 28C", millimeters: 2136),
        Size(name: "700 × 32C", millimeters: 2155),
        Size(name: "700 × 35C", millimeters: 2168),
        Size(name: "700 × 38C", millimeters: 2180),
        Size(name: "700 × 40C", millimeters: 2200),
        Size(name: "29 × 2.1", millimeters: 2288),
        Size(name: "27.5 × 2.1", millimeters: 2148),
        Size(name: "26 × 1.95", millimeters: 2050),
        Size(name: "26 × 2.1", millimeters: 2068),
        Size(name: "24 × 1.75", millimeters: 1890),
        Size(name: "20 × 1.75", millimeters: 1515),
    ]

    /// The saved circumference in millimeters, or the standard one.
    static func millimeters(in defaults: UserDefaults = .standard) -> Double {
        let saved = defaults.double(forKey: storageKey)
        return range.contains(saved) ? saved : standard
    }

    static func meters(in defaults: UserDefaults = .standard) -> Double {
        millimeters(in: defaults) / 1_000
    }
}
