//
//  LongHikeLoadTests.swift
//  Wind Run Tests
//

import Darwin
import Foundation
import SwiftData
import Testing
@testable import WindRun

/// A 12 hour hike's worth of GPS fixes, one a second, recorded into a store on disk and saved as it goes,
/// as the watch does. It checks a fix costs no more at hour 12 than at hour 2 (today it does: see the known
/// issue below) and prints the time and memory the run takes. It takes a while, so it only runs when asked: set WINDRUN_LONG_HIKE=1 (for xcodebuild,
/// TEST_RUNNER_WINDRUN_LONG_HIKE=1).
@MainActor
struct LongHikeLoadTests {
    static let isRequested = ProcessInfo.processInfo.environment["WINDRUN_LONG_HIKE"] == "1"

    /// Memory this process holds, in megabytes.
    private static func residentMegabytes() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return -1 }
        return Double(info.phys_footprint) / 1_048_576
    }

    @Test(.enabled(if: isRequested)) func twelveHoursOfFixesStayCheap() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("long-hike-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let configuration = ModelConfiguration(schema: WindRunSchema.schema, url: folder.appendingPathComponent("hike.store"),
                                               cloudKitDatabase: .none)
        let container = try ModelContainer(for: WindRunSchema.schema, configurations: configuration)
        let context = container.mainContext
        context.autosaveEnabled = false

        let start = Date(timeIntervalSinceReferenceDate: 0)
        let run = Run(sport: .hiking, startDate: start)
        context.insert(run)
        try context.save()

        let before = Self.residentMegabytes()
        var hourSeconds: [Double] = []
        var recordSeconds: [Double] = []
        var saveSeconds: [Double] = []
        let clock = ContinuousClock()
        func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }
        // About 1.3 m/s north, with a little GPS wobble, for 12 hours.
        for hour in 0..<12 {
            let began = clock.now
            var recording = Duration.zero
            var saving = Duration.zero
            for second in (hour * 3600)..<((hour + 1) * 3600) {
                let wobble = (second.isMultiple(of: 2) ? 1.5 : -1.5) / 111_111
                let recordStart = clock.now
                run.record(RouteSample(
                    timestamp: start.addingTimeInterval(Double(second)),
                    latitude: Double(second) * 1.3 / 111_111,
                    longitude: wobble,
                    altitude: 100,
                    horizontalAccuracy: 5,
                    verticalAccuracy: 4,
                    speed: 1.3,
                    speedAccuracy: 0.3
                ))
                recording += clock.now - recordStart
                // Saved about once a minute, as autosave and the sensor saves do on the watch.
                if second.isMultiple(of: 60) {
                    let saveStart = clock.now
                    try context.save()
                    saving += clock.now - saveStart
                }
            }
            try context.save()
            hourSeconds.append(seconds(clock.now - began))
            recordSeconds.append(seconds(recording))
            saveSeconds.append(seconds(saving))
        }
        let after = Self.residentMegabytes()
        print("[LongHike] seconds per hour of fixes: \(hourSeconds.map { String(format: "%.2f", $0) }.joined(separator: ", "))")
        print("[LongHike] of which recording fixes: \(recordSeconds.map { String(format: "%.2f", $0) }.joined(separator: ", "))")
        print("[LongHike] of which saving: \(saveSeconds.map { String(format: "%.2f", $0) }.joined(separator: ", "))")
        print("[LongHike] memory before \(Int(before)) MB, after \(Int(after)) MB, distance \(Int(run.distanceMeters)) m")

        #expect(run.routeSamplesValue?.count == 12 * 3600)
        // A fix at hour 12 shouldn't cost much more than one at hour 2 (hour 1 warms up the store).
        let early = hourSeconds[1]
        let late = hourSeconds[11]
        // Known: each fix makes SwiftData read and walk the run's whole route, so hour 12 costs about 8 times
        // hour 2. This starts failing once that's fixed, as a reminder to take the known issue out.
        withKnownIssue("Each GPS fix costs more as the route grows") {
            #expect(late < early * 3 + 1, "Hour 12 took \(late) s against \(early) s for hour 2")
        }
    }
}
