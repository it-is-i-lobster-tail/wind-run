//
//  AgeCheckTests.swift
//  Wind Run Tests
//

import DeclaredAgeRange
import Foundation
import Testing
@testable import WindRun

/// Wind Run asks Apple whether the person is 18 or older and keeps only the yes or no.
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

    @Test("Asked about 18, Apple's two ranges are a yes and a no")
    func rangesAroundEighteen() {
        #expect(AgeCheck.answer(lowerBound: 18, upperBound: nil) == .adult)
        #expect(AgeCheck.answer(lowerBound: 21, upperBound: 25) == .adult)
        #expect(AgeCheck.answer(lowerBound: nil, upperBound: 17) == .minor)
        #expect(AgeCheck.answer(lowerBound: 13, upperBound: 17) == .minor)
        #expect(AgeCheck.answer(lowerBound: nil, upperBound: nil) == .unavailable)
        // A range that straddles 18 doesn't confirm an adult.
        #expect(AgeCheck.answer(lowerBound: 16, upperBound: 20) == .unavailable)
    }

    @Test("Declining and Apple's errors aren't a yes")
    func declinedAndErrors() {
        #expect(AgeCheck.answer(for: AgeRangeService.Response.declinedSharing) == .declined)
        #expect(AgeCheck.answer(for: AgeRangeService.Error.declinedOnboarding) == .declined)
        #expect(AgeCheck.answer(for: AgeRangeService.Error.notAvailable) == .unavailable)
        #expect(AgeCheck.answer(for: AgeRangeService.Error.invalidAccount) == .unavailable)
        #expect(AgeCheck.answer(for: AgeRangeService.Error.network) == .failed)
        #expect(AgeCheck.answer(for: AgeRangeService.Error.invalidRequest) == .failed)
        #expect(AgeCheck.answer(for: CancellationError()) == .failed)
    }

    @Test("Only a yes or a no is kept, and a later yes replaces a no")
    func keepsYesOrNo() {
        #expect(AgeCheck.status(in: defaults) == nil)
        #expect(AgeCheck.record(.declined, in: defaults) == nil)
        #expect(AgeCheck.record(.failed, in: defaults) == nil)
        #expect(defaults.object(forKey: AgeCheck.storageKey) == nil)

        AgeCheck.record(.minor, in: defaults)
        #expect(AgeCheck.status(in: defaults) == .minor)
        // Someone who turns 18 checks again.
        AgeCheck.record(.adult, in: defaults)
        #expect(AgeCheck.status(in: defaults) == .adult)
        // Only the word is stored, never an age.
        #expect(defaults.string(forKey: AgeCheck.storageKey) == "adult")
    }

    @Test("Under 18 locks the app, and first open asks on the setup page")
    func gates() {
        #expect(AgeCheck.gate(for: .adult, setupPending: false) == .open)
        #expect(AgeCheck.gate(for: .selfConfirmed, setupPending: false) == .open)
        #expect(AgeCheck.gate(for: .minor, setupPending: false) == .locked)
        #expect(AgeCheck.gate(for: .minor, setupPending: true) == .locked)
        #expect(AgeCheck.gate(for: nil, setupPending: true) == .open)
        // Set up before the age check existed: the age page shows once.
        #expect(AgeCheck.gate(for: nil, setupPending: false) == .ask)
    }

    @Test("Confirming yourself is offered only after not sharing, where no law asks Apple to share")
    func selfConfirm() {
        #expect(AgeCheck.offersSelfConfirm(after: .declined, lawApplies: false))
        #expect(AgeCheck.offersSelfConfirm(after: .unavailable, lawApplies: false))
        // Apple couldn't say whether a law applies: not taken as one.
        #expect(AgeCheck.offersSelfConfirm(after: .declined, lawApplies: nil))
        #expect(!AgeCheck.offersSelfConfirm(after: .declined, lawApplies: true))
        #expect(!AgeCheck.offersSelfConfirm(after: .unavailable, lawApplies: true))
        // Under 18 and a failed ask never offer it.
        #expect(!AgeCheck.offersSelfConfirm(after: .minor, lawApplies: false))
        #expect(!AgeCheck.offersSelfConfirm(after: .failed, lawApplies: false))

        AgeCheck.confirmBySelf(in: defaults)
        #expect(AgeCheck.status(in: defaults) == .selfConfirmed)
        #expect(AgeCheck.status(in: defaults)?.isAdult == true)
        // Sharing later replaces it with Apple's answer.
        AgeCheck.record(.minor, in: defaults)
        #expect(AgeCheck.status(in: defaults) == .minor)
    }

    @Test("Setup is still to come until it, or one of the questions it replaced, is answered")
    func setupPending() {
        #expect(FirstOpenSetup.isPending(in: defaults))
        defaults.set(["units"], forKey: PromptQueue.answeredKey)
        #expect(!FirstOpenSetup.isPending(in: defaults))
        defaults.set([FirstOpenSetup.id], forKey: PromptQueue.answeredKey)
        #expect(!FirstOpenSetup.isPending(in: defaults))
    }

    @Test("The watch gets the answer with the synced settings, and iCloud doesn't")
    func syncsToWatchOnly() {
        #expect(SettingsSync.keys.contains(AgeCheck.storageKey))
        #expect(!CloudSettings.keys.contains(AgeCheck.storageKey))
    }
}
