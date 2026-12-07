//
//  WatchScreenDemo.swift
//  Wind Run Watch
//

#if DEBUG
import SwiftData
import SwiftUI

/// Opens a screen of the watch app, for simulator screenshots, which can't tap. Launch with
/// `-watchScreenDemo PAGE`: goal (Distance Run's goal page), settings, controls (a free run on its controls
/// page) or summary (a sample run waiting to sync, kept in memory so it never reaches the iPhone). Debug
/// builds only.
enum WatchScreenDemo {
    static var page: String? {
        UserDefaults.standard.string(forKey: "watchScreenDemo")
    }

    /// True for `controls`, whose run screen opens on its controls page.
    static var opensControls: Bool { page == "controls" }
}

/// A 6.4 km run finished this morning that hasn't reached the iPhone yet, on its summary page.
struct WatchSummaryDemo: View {
    @State private var container = WindRunSchema.makeContainer(inMemory: true)
    @State private var run: Run?

    var body: some View {
        NavigationStack {
            if let run {
                WatchRunSummaryView(run: run, unit: .kilometers, isSynced: false)
            }
        }
        .modelContainer(container)
        .onAppear {
            guard run == nil else { return }
            run = Self.sampleRun(in: container.mainContext)
        }
    }

    private static func sampleRun(in context: ModelContext) -> Run {
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(7 * 3_600)
        let duration: TimeInterval = 32 * 60 + 48
        let run = Run(startDate: start)
        context.insert(run)
        // Walks north about 6.4 km: 0.009° of latitude is about a kilometer.
        let steps = 40
        for step in 0...steps {
            let fraction = Double(step) / Double(steps)
            run.record(RouteSample(
                timestamp: start.addingTimeInterval(duration * fraction),
                latitude: 37.7749 + 0.009 * 6.4 * fraction,
                longitude: -122.4194,
                horizontalAccuracy: 5
            ))
            run.record(HeartRateSample(
                timestamp: start.addingTimeInterval(duration * fraction),
                beatsPerMinute: 140 + 16 * fraction
            ))
        }
        run.finish(at: start.addingTimeInterval(duration))
        return run
    }
}
#endif
