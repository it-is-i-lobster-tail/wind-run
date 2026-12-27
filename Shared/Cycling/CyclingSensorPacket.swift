//
//  CyclingSensorPacket.swift
//  Wind Run
//

import Foundation

/// One message from a Bluetooth Cycling Speed and Cadence sensor (characteristic `2A5B`).
///
/// A flags byte says what follows, all of it little-endian: with bit 0, the wheel's total turns (4 bytes) and
/// when the last one ended (2 bytes); with bit 1, the same for the crank (2 and 2 bytes). Times count
/// 1/1024ths of a second and start again from zero every 64 seconds.
nonisolated struct CyclingSensorPacket: Equatable, Sendable {
    struct Wheel: Equatable, Sendable {
        var turns: UInt32
        var eventTime: UInt16
    }

    struct Crank: Equatable, Sendable {
        var turns: UInt16
        var eventTime: UInt16
    }

    var wheel: Wheel?
    var crank: Crank?

    /// How many of the packet's time units make a second.
    static let ticksPerSecond: Double = 1024

    init(wheel: Wheel? = nil, crank: Crank? = nil) {
        self.wheel = wheel
        self.crank = crank
    }

    /// Nil when the message is shorter than its flags say. Extra bytes at the end are ignored.
    init?(_ data: Data) {
        // Copied out, since a slice of data doesn't have to start at index 0.
        let bytes = [UInt8](data)
        guard let flags = bytes.first else { return nil }
        var next = 1

        func number(_ count: Int) -> UInt32? {
            guard bytes.count >= next + count else { return nil }
            defer { next += count }
            return bytes[next..<next + count].reversed().reduce(0) { $0 << 8 | UInt32($1) }
        }

        if flags & 0b01 != 0 {
            guard let turns = number(4), let time = number(2) else { return nil }
            wheel = Wheel(turns: turns, eventTime: UInt16(time))
        }
        if flags & 0b10 != 0 {
            guard let turns = number(2), let time = number(2) else { return nil }
            crank = Crank(turns: UInt16(turns), eventTime: UInt16(time))
        }
    }
}
