//
//  ReturnToRunTests.swift
//  Wind Run Tests
//

import Foundation
import SwiftUI
import Testing
@testable import WindRun

/// Back on the run screen hides it and leaves the run going, with a "Return to …" pill to come back.
@MainActor
struct ReturnToRunTests {
    @Test func thePillNamesTheWorkoutType() {
        #expect(ReturnToRunPill.title(for: .running) == "Return to Run")
        #expect(ReturnToRunPill.title(for: .hiking) == "Return to Hike")
        #expect(ReturnToRunPill.title(for: .cycling) == "Return to Ride")
        #expect(ReturnToRunPill.title(for: .treadmill) == "Return to Run")
    }

    @Test func withNoRunThereIsNothingToHideOrReturnTo() {
        let host = ActiveRunHost()
        host.minimize()
        #expect(host.isMinimized == false)
        #expect(host.minimizedRun == nil)
        #expect(host.isPresented.wrappedValue == false)
        host.returnToRun()
        #expect(host.isMinimized == false)
    }
}
