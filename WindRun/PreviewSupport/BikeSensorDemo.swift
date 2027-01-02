//
//  BikeSensorDemo.swift
//  Wind Run
//

#if DEBUG
import Foundation

/// A made-up bike sensor, since the simulator has no Bluetooth. Launch with `-bikeSensorDemo WHICH`: none
/// (nothing added yet, and one turns up in a scan), speed (wheel and pedals) or cadence (stuck in cadence
/// mode). Debug builds only.
enum BikeSensorDemo: String {
    case none
    case speed
    case cadence

    static let name = "Demo Sensor"

    static var variant: BikeSensorDemo? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-bikeSensorDemo"), arguments.indices.contains(index + 1) else { return nil }
        return BikeSensorDemo(rawValue: arguments[index + 1])
    }

    var isSaved: Bool { self != .none }

    /// The packet `second` seconds in: 3.5 wheel turns a second, about 26.5 km/h, and 84 pedal turns a minute.
    func packet(second: Int) -> CyclingSensorPacket {
        func event(_ perSecond: Double) -> (turns: Int, time: UInt16) {
            let turns = Int(Double(second) * perSecond)
            return (turns, UInt16(truncatingIfNeeded: Int(Double(turns) / perSecond * CyclingSensorPacket.ticksPerSecond)))
        }
        let wheel = event(3.5)
        let crank = event(1.4)
        return CyclingSensorPacket(
            wheel: self == .cadence ? nil : .init(turns: UInt32(wheel.turns), eventTime: wheel.time),
            crank: .init(turns: UInt16(truncatingIfNeeded: crank.turns), eventTime: crank.time)
        )
    }
}
#endif
