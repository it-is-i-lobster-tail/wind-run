//
//  AgeCheckTests.swift
//  Wind Run Tests
//

import DeclaredAgeRange
import Foundation
import Testing
@testable import WindRun

/// Wind Run's age check: asked only where Apple says a law needs the age range, and the age only ever from Apple.
@MainActor
final class AgeCheckTests {
    private let suiteName = "AgeCheckTests-\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    @Test("Asked only when Apple says both: eligible, and the age range is required")
    func asksOnlyWhenBothSayYes() {
        #expect(AgeCheck.lawApplies(eligible: true, requiresAgeRange: true))
        #expect(!AgeCheck.lawApplies(eligible: true, requiresAgeRange: false))
        #expect(!AgeCheck.lawApplies(eligible: false, requiresAgeRange: true))
        #expect(!AgeCheck.lawApplies(eligible: false, requiresAgeRange: false))

        #expect(AgeCheck.mustAsk(lawApplies: true))
        #expect(!AgeCheck.mustAsk(lawApplies: false))
        // An error or no answer in time lets the person in, checked again next launch.
        #expect(!AgeCheck.mustAsk(lawApplies: nil))
    }

    @Test("Asked about 18, Apple's two ranges are a pass and under 18")
    func rangesAroundEighteen() {
        #expect(AgeCheck.answer(lowerBound: 18, upperBound: nil) == .adult)
        #expect(AgeCheck.answer(lowerBound: 21, upperBound: 25) == .adult)
        #expect(AgeCheck.answer(lowerBound: nil, upperBound: 17) == .minor)
        #expect(AgeCheck.answer(lowerBound: 13, upperBound: 17) == .minor)
        // A range that doesn't say which side of 18 isn't a pass.
        #expect(AgeCheck.answer(lowerBound: nil, upperBound: nil) == .failed)
        #expect(AgeCheck.answer(lowerBound: 16, upperBound: 20) == .failed)
        #expect(AgeCheck.answer(for: AgeRangeService.Response.declinedSharing) == .declined)
    }

    @Test("Under 18 has no way on; declining or an error has Try Again")
    func gatesAfterAsking() {
        #expect(AgeCheck.gate(after: .adult) == .open)
        #expect(AgeCheck.gate(after: .minor) == .minor)
        #expect(AgeCheck.gate(after: .declined) == .notShared)
        #expect(AgeCheck.gate(after: .failed) == .notShared)
    }

    @Test("Only a pass is kept for good; under 18 and declining aren't kept, so the next launch asks again")
    func keepsOnlyAPass() {
        #expect(AgeCheck.status(in: defaults) == nil)
        AgeCheck.record(.minor, in: defaults)
        AgeCheck.record(.declined, in: defaults)
        AgeCheck.record(.failed, in: defaults)
        #expect(defaults.object(forKey: AgeCheck.storageKey) == nil)

        AgeCheck.record(.adult, in: defaults)
        #expect(AgeCheck.status(in: defaults) == .adult)
        // Only the word is stored, never an age.
        #expect(defaults.string(forKey: AgeCheck.storageKey) == "adult")
    }

    @Test("\"Not needed\" opens the watch, goes once a law applies, and never replaces a pass")
    func notRequired() {
        AgeCheck.markNotRequired(in: defaults)
        #expect(AgeCheck.status(in: defaults) == .notRequired)
        AgeCheck.clearNotRequired(in: defaults)
        #expect(AgeCheck.status(in: defaults) == nil)

        AgeCheck.record(.adult, in: defaults)
        AgeCheck.markNotRequired(in: defaults)
        AgeCheck.clearNotRequired(in: defaults)
        #expect(AgeCheck.status(in: defaults) == .adult)
    }

    @Test("The watch gets the outcome with the synced settings, and iCloud doesn't")
    func syncsToWatchOnly() {
        #expect(SettingsSync.keys.contains(AgeCheck.storageKey))
        #expect(!CloudSettings.keys.contains(AgeCheck.storageKey))
    }
}
