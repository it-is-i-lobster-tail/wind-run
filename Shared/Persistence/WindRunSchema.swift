//
//  WindRunSchema.swift
//  Wind Run
//

import Foundation
import OSLog
import SwiftData

enum WindRunSchema {
    /// Every model type. A new `@Model` must be added here.
    static let models: [any PersistentModel.Type] = [
        Run.self,
        RouteSample.self,
        RunPause.self,
        HeartRateSample.self,
        IntervalPlan.self,
        IntervalBlock.self,
        IntervalStep.self,
        CoachPlan.self,
        CoachWeek.self,
        CoachWorkout.self,
        CoachProfile.self,
        Workout.self,
    ]

    static let schema = Schema(models)

    /// The runner's private iCloud database. Only they can read it.
    static let cloudKitContainerID = "iCloud.com.stanleycloud.WindRun"

    /// Where the store lives: the app's own container, never the App Group, and the runner's private iCloud
    /// database only while sync is on.
    static func configuration(inMemory: Bool = false, syncsWithICloud: Bool = false) -> ModelConfiguration {
        ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            // The store stays in the app's own container. Without this, the App Group shared with PowerJack
            // would move it there, and an update would open an empty store.
            groupContainer: .none,
            cloudKitDatabase: syncsWithICloud && !inMemory ? .private(cloudKitContainerID) : .none
        )
    }

    /// Runs live on this device, and in the runner's private iCloud only when they turn on
    /// iCloud sync. An in-memory store never syncs. Throws when the store can't be opened, such as when a
    /// change to the models can't be carried over or iCloud turns the setup down.
    static func openContainer(inMemory: Bool = false, syncsWithICloud: Bool = false) throws -> ModelContainer {
        let configuration = configuration(inMemory: inMemory, syncsWithICloud: syncsWithICloud)
        let container = try ModelContainer(for: schema, configurations: configuration)
        // An in-memory store is only for previews and tests. Its context autosaves from a run-loop
        // timer, which can fire after a test has let the container go and then traps inside SwiftData,
        // taking the whole test host down. Nothing outlives an in-memory store, so there's nothing to save.
        if inMemory {
            container.mainContext.autosaveEnabled = false
        }
        return container
    }

    /// The same, for previews, tests and the watch, which can't go on without one.
    static func makeContainer(inMemory: Bool = false, syncsWithICloud: Bool = false) -> ModelContainer {
        do {
            return try openContainer(inMemory: inMemory, syncsWithICloud: syncsWithICloud)
        } catch {
            Logger.persistence.fault("Couldn't open the store: \(error)")
            fatalError("Couldn't open the Wind Run store: \(error)")
        }
    }

    /// Previews and unit tests never touch the real store.
    static var runsInMemory: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" || environment["XCTestConfigurationFilePath"] != nil
    }
}

extension ModelContext {
    /// Saves, logging instead of throwing, for places that can't show an error.
    func saveQuietly() {
        do {
            try save()
        } catch {
            Logger.persistence.error("Save failed: \(error)")
        }
    }
}
