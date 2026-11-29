//
//  WatchTreadmillDistanceDemo.swift
//  Wind Run Watch
//

#if DEBUG
import SwiftData
import SwiftUI

/// The end of a treadmill run, asking for the treadmill's distance, for screenshots in the simulator, which has
/// no treadmill run to finish. Launch with `-watchTreadmillDistanceDemo km` or `mi`. Debug builds only.
struct WatchTreadmillDistanceDemo: View {
    let unit: DistanceUnit

    /// The unit the launch arguments ask for, or nil for the app as usual.
    static var requested: DistanceUnit? {
        switch UserDefaults.standard.string(forKey: "watchTreadmillDistanceDemo") {
        case "km": .kilometers
        case "mi": .miles
        default: nil
        }
    }

    private let container = WindRunSchema.makeContainer(inMemory: true)
    @State private var run: Run?

    var body: some View {
        NavigationStack {
            if let run {
                WatchTreadmillDistanceView(run: run, unit: unit)
            }
        }
        .modelContainer(container)
        .onAppear {
            guard run == nil else { return }
            // 8.05 km from steps in 42:30.
            let start = Date.now.addingTimeInterval(-45 * 60)
            let run = Run(sport: .treadmill, startDate: start)
            container.mainContext.insert(run)
            run.recordStepDistance(8_050)
            run.finish(at: start.addingTimeInterval(42 * 60 + 30))
            self.run = run
        }
    }
}
#endif
