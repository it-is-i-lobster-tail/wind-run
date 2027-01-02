//
//  CyclingSensorTracker.swift
//  Wind Run
//

import Foundation

/// Turns a bike sensor's packets into speed, distance and cadence.
///
/// Each packet carries running totals, so a reading is the difference between two of them. The first packet
/// after connecting, or after a silence, only sets where to count from: its clock may have gone round any
/// number of times, and GPS has covered that ground.
nonisolated struct CyclingSensorTracker: Equatable, Sendable {
    /// With no new turn for this long, the wheel or the crank has stopped.
    static let stoppedAfter: TimeInterval = 3
    /// No packet for this long and the sensor has gone quiet, so GPS takes over.
    static let freshFor: TimeInterval = 4
    /// The event times start again every 64 seconds, so a turn later than this can't be timed.
    static let longestTimedTurn: TimeInterval = 60
    /// Faster than this isn't a bike, in m/s: the sensor started its count again, or sent a bad packet.
    static let maximumSpeed: Double = 35
    /// Faster than anyone pedals, in turns a minute.
    static let maximumCadence: Double = 250
    /// This many packets in a row without the wheel mean the sensor is set to cadence.
    static let cadenceOnlyPackets = 3

    /// What one packet added.
    struct Reading: Equatable, Sendable {
        var date: Date
        /// Meters since the packet before.
        var meters: Double
        /// Whether the packet had the wheel in it.
        var hasWheel: Bool
    }

    private var lastPacketAt: Date?
    /// Kept apart from `lastPacketAt`: pedal packets say nothing about whether the wheel is still measured.
    private var lastWheelPacketAt: Date?
    private var wheel: CyclingSensorPacket.Wheel?
    private var wheelTurnedAt: Date?
    private var wheelSpeed: Double?
    private var crank: CyclingSensorPacket.Crank?
    private var crankTurnedAt: Date?
    private var crankRate: Double?
    private var packetsWithoutWheel = 0

    /// The sensor sends pedal turns and no wheel turns: it's in cadence mode, or it's a cadence sensor.
    var isCadenceOnly: Bool { packetsWithoutWheel >= Self.cadenceOnlyPackets }

    /// Takes in a packet that arrived at `date`, for a wheel `circumference` meters round.
    mutating func record(_ packet: CyclingSensorPacket, at date: Date, circumference: Double) -> Reading {
        if !Self.isFresh(lastPacketAt, at: date) { forgetCounts() }
        lastPacketAt = date
        var meters = 0.0
        if let new = packet.wheel {
            packetsWithoutWheel = 0
            // GPS covered the ground since the wheel went quiet, even if pedal packets kept coming.
            if !Self.isFresh(lastWheelPacketAt, at: date) { forgetWheel() }
            lastWheelPacketAt = date
            meters = turnWheel(to: new, at: date, circumference: circumference)
        } else if packet.crank != nil {
            packetsWithoutWheel += 1
        }
        if let new = packet.crank { turnCrank(to: new, at: date) }
        return Reading(date: date, meters: meters, hasWheel: packet.wheel != nil)
    }

    /// Meters a second at `date`: 0 for a stopped wheel, nil with nothing to go on.
    func speed(at date: Date) -> Double? {
        guard measuresWheel(at: date), let wheelTurnedAt else { return nil }
        return date.timeIntervalSince(wheelTurnedAt) >= Self.stoppedAfter ? 0 : wheelSpeed
    }

    /// Pedal turns a minute at `date`: 0 while coasting, nil with nothing to go on.
    func cadence(at date: Date) -> Double? {
        guard Self.isFresh(lastPacketAt, at: date), crank != nil, let crankTurnedAt else { return nil }
        return date.timeIntervalSince(crankTurnedAt) >= Self.stoppedAfter ? 0 : crankRate
    }

    /// Whether the wheel is measuring the ride at `date`, moving or not.
    func measuresWheel(at date: Date) -> Bool {
        wheel != nil && Self.isFresh(lastWheelPacketAt, at: date)
    }

    private static func isFresh(_ packetAt: Date?, at date: Date) -> Bool {
        guard let packetAt else { return false }
        return abs(date.timeIntervalSince(packetAt)) <= freshFor
    }

    /// Drops the totals to count from. Whether the sensor is in cadence mode still stands.
    private mutating func forgetCounts() {
        forgetWheel()
        crank = nil
        crankTurnedAt = nil
        crankRate = nil
    }

    private mutating func forgetWheel() {
        wheel = nil
        wheelTurnedAt = nil
        wheelSpeed = nil
    }

    private mutating func turnWheel(to new: CyclingSensorPacket.Wheel, at date: Date, circumference: Double) -> Double {
        defer { wheel = new }
        // The first packet, or a total that went down because the sensor restarted: count from here.
        guard let last = wheel, let turnedAt = wheelTurnedAt, new.turns >= last.turns else {
            wheelTurnedAt = date
            wheelSpeed = nil
            return 0
        }
        guard new.turns > last.turns else { return 0 }
        let meters = Double(new.turns - last.turns) * circumference
        let waited = date.timeIntervalSince(turnedAt)
        wheelTurnedAt = date
        // A couple of seconds' grace, since packets don't arrive evenly.
        guard meters <= Self.maximumSpeed * (waited + 2) else {
            wheelSpeed = nil
            return 0
        }
        wheelSpeed = Self.rate(meters, from: last.eventTime, to: new.eventTime, waited: waited, maximum: Self.maximumSpeed)
        return meters
    }

    private mutating func turnCrank(to new: CyclingSensorPacket.Crank, at date: Date) {
        defer { crank = new }
        guard let last = crank, let turnedAt = crankTurnedAt else {
            crankTurnedAt = date
            crankRate = nil
            return
        }
        // The total goes round from 65,535 to 0, which this takes in its stride.
        let turns = new.turns &- last.turns
        guard turns > 0 else { return }
        crankTurnedAt = date
        crankRate = Self.rate(Double(turns) * 60, from: last.eventTime, to: new.eventTime, waited: date.timeIntervalSince(turnedAt), maximum: Self.maximumCadence)
    }

    /// `amount` a second between two event times, or nil when they can't time it.
    private static func rate(_ amount: Double, from start: UInt16, to end: UInt16, waited: TimeInterval, maximum: Double) -> Double? {
        // Wrapping subtraction, for the clock going round between the two.
        let ticks = end &- start
        guard ticks > 0, waited < longestTimedTurn else { return nil }
        let rate = amount * CyclingSensorPacket.ticksPerSecond / Double(ticks)
        return rate <= maximum ? rate : nil
    }
}

/// Shares a ride's distance between the wheel and GPS, so no stretch counts twice.
///
/// While the wheel is measuring, GPS adds nothing. GPS meters since the last wheel packet are held back, and
/// count only once the sensor has been quiet long enough to have dropped out.
nonisolated struct WheelAndGPSDistance: Equatable, Sendable {
    private var lastWheelAt: Date?
    private var heldMeters: Double = 0

    /// What a wheel packet that measured `meters` adds.
    mutating func wheel(_ meters: Double, at date: Date) -> Double {
        lastWheelAt = date
        heldMeters = 0
        return meters
    }

    /// What a GPS fix that measured `meters` adds.
    mutating func gps(_ meters: Double, at date: Date) -> Double {
        guard let lastWheelAt else { return meters }
        let quiet = date.timeIntervalSince(lastWheelAt)
        // A fix from before the last packet covers ground the wheel has counted.
        guard quiet > 0 else { return 0 }
        heldMeters += meters
        guard quiet > CyclingSensorTracker.freshFor else { return 0 }
        defer { self = WheelAndGPSDistance() }
        return heldMeters
    }
}
