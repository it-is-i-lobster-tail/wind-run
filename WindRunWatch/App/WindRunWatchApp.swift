//
//  WindRunWatchApp.swift
//  Wind Run Watch
//

import SwiftData
import SwiftUI
import WatchKit

@main
struct WindRunWatchApp: App {
    // The watch records to its local store and syncs finished runs to the paired iPhone.
    static let container: ModelContainer = {
        do {
            return try WindRunSchema.openContainer(inMemory: WindRunSchema.runsInMemory)
        } catch {
            // Crashing would stop the app opening at all. An empty store still records runs, and each one
            // still reaches the iPhone, since runs go there from files kept beside the store.
            Trace.error("Watch store open failed", error)
            storeOpenFailed = true
            return WindRunSchema.makeContainer(inMemory: true)
        }
    }()
    /// True when the saved runs couldn't be opened and this launch keeps runs in memory instead.
    nonisolated(unsafe) static var storeOpenFailed = false
    /// Hears when watchOS opens the app again to carry on a run's workout session.
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate

    init() {
        #if DEBUG
        ResponsivenessProbe.startIfRequested()
        #endif
        do {
            try WorkoutMigration.migrateHikes(in: Self.container.mainContext, defaults: .standard)
        } catch {
            Trace.error("Watch hike migration", error)
        }
        SettingsSync.shared.watchRunContext = Self.container.mainContext
        SettingsSync.shared.start()
        #if DEBUG
        LinkProbe.runIfRequested()
        #endif
        WatchPowerJackRuns.start()
        // Runs the iPhone has kept, beyond the few the watch lists, don't need keeping here too.
        WatchRunHistory.pruneConfirmedRuns(in: Self.container.mainContext)
        // A run finished from the iPhone goes back to it like one finished here.
        LiveRunLink.shared.finishedFromOtherDevice = { SettingsSync.shared.sendRun($0) }
        // A run still going is left over from an app that was closed in it. The one this watch was recording
        // waits a moment for watchOS to hand back its workout session, so it can carry on; the home screen
        // finishes it if none comes.
        WorkoutRecovery.finishLeftoverRuns(in: Self.container.mainContext, sparingRecording: true)
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let demo = WatchRunScreenDemo.requested {
                WatchRunScreenDemo(kind: demo)
            } else if let unit = WatchTreadmillDistanceDemo.requested {
                WatchTreadmillDistanceDemo(unit: unit)
            } else if WatchScreenDemo.page == "summary" {
                WatchSummaryDemo()
            } else {
                WatchRootView()
                    .modelContainer(Self.container)
                    .gatedByAge()
                    .onAppear { ResponsivenessProbe.firstFrame("watch home") }
            }
            #else
            WatchRootView()
                .modelContainer(Self.container)
                // Waits for the iPhone's answer to whether the person is 18 or older.
                .gatedByAge()
            #endif
        }
        .backgroundTask(.watchConnectivity) {
            await SettingsSync.shared.finishBackgroundDelivery()
        }
    }
}
