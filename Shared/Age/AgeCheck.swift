//
//  AgeCheck.swift
//  Wind Run
//

import Foundation
#if os(iOS)
import DeclaredAgeRange
#endif

/// Wind Run is for adults only. The iPhone asks Apple whether the person is 18 or older with Declared Age
/// Range, once per device, and keeps only the yes or no. Apple's framework isn't on watchOS, so the watch takes
/// the iPhone's answer, which it gets with the other synced settings.
enum AgeCheck {
    /// Where the answer is kept: "adult", "self" or "minor". Never the age or the range Apple shared.
    static let storageKey = "ageCheck"
    /// The age Wind Run asks Apple about. Its terms say 18 and older.
    static let minimumAge = 18

    /// What this device knows: nothing yet, 18 or older, or under 18.
    enum Status: String {
        /// Apple shared that the person is 18 or older.
        case adult
        /// The person tapped "I'm 18 or Older" after not sharing, where no law asks Apple to share. Checked again
        /// each launch, in case a law now applies.
        case selfConfirmed = "self"
        /// Apple shared that the person is under 18.
        case minor

        /// Whether the app can be used.
        var isAdult: Bool { self != .minor }
    }

    /// What one ask came back with.
    enum Answer: Equatable {
        /// Apple shared that the person is 18 or older.
        case adult
        /// Apple shared that the person is under 18.
        case minor
        /// The person chose not to share their age range.
        case declined
        /// Apple can't answer on this device, such as without an Apple Account or where the feature isn't offered.
        case unavailable
        /// Apple couldn't be reached, or the ask failed. Worth trying again.
        case failed
    }

    /// Which screen the app shows in place of its own, if any.
    enum Gate: Equatable {
        /// The app as usual.
        case open
        /// Wind Run's age page, with the button that asks Apple. On first open the setup page asks instead.
        case ask
        /// Under 18: the app stays closed, with a way to check again.
        case locked
    }

    static func status(in defaults: UserDefaults = .standard) -> Status? {
        #if DEBUG
        if let demo = Demo.override { return demo }
        #endif
        return defaults.string(forKey: storageKey).flatMap(Status.init(rawValue:))
    }

    /// The screen for a device that knows `status`. Before the setup page has been answered it asks, so first
    /// open still shows one page: the iPhone's setup page asks Apple itself.
    static func gate(for status: Status?, setupPending: Bool) -> Gate {
        switch status {
        case .adult, .selfConfirmed: .open
        case .minor: .locked
        case nil: setupPending ? .open : .ask
        }
    }

    /// Keeps the answer when it is a yes or a no. Any other answer leaves what was known.
    @discardableResult
    static func record(_ answer: Answer, in defaults: UserDefaults = .standard) -> Status? {
        let status: Status? = switch answer {
        case .adult: .adult
        case .minor: .minor
        case .declined, .unavailable, .failed: nil
        }
        if let status { defaults.set(status.rawValue, forKey: storageKey) }
        // The answer itself isn't traced: whether someone is under 18 is theirs.
        Trace.log(.prompt, "Age check answered", ["kept": status != nil])
        return status
    }

    /// The answer for the range Apple shared. Asked about 18 alone, Apple gives either 18 and up or up to 17.
    static func answer(lowerBound: Int?, upperBound: Int?) -> Answer {
        if let lowerBound, lowerBound >= minimumAge { return .adult }
        if let upperBound, upperBound < minimumAge { return .minor }
        // A range that doesn't say which side of 18, which asking about 18 alone shouldn't give.
        return .unavailable
    }

    /// Whether the person may confirm their age themselves after `answer`: only when they didn't share or Apple
    /// couldn't answer, and no law where they are asks Apple to share (the owner, 2026-11-29). `lawApplies` is nil
    /// when Apple couldn't say, which isn't taken as a law.
    static func offersSelfConfirm(after answer: Answer, lawApplies: Bool?) -> Bool {
        guard answer == .declined || answer == .unavailable else { return false }
        return lawApplies != true
    }

    /// The person tapped "I'm 18 or Older".
    static func confirmBySelf(in defaults: UserDefaults = .standard) {
        defaults.set(Status.selfConfirmed.rawValue, forKey: storageKey)
        Trace.log(.prompt, "Age confirmed by the runner")
    }
}

#if os(iOS)
extension AgeCheck {
    /// Asks Apple, with its sheet, whether the person is 18 or older, and keeps a yes or a no.
    @MainActor
    static func run(_ request: DeclaredAgeRangeAction, defaults: UserDefaults = .standard) async -> Answer {
        let answer: Answer
        do {
            answer = Self.answer(for: try await request(ageGates: minimumAge))
        } catch {
            answer = Self.answer(for: error)
            Trace.log(.prompt, "Age check couldn't finish", ["error": String(describing: error)])
        }
        record(answer, in: defaults)
        return answer
    }

    /// Whether Apple says a law where the person is asks for their age range, from where they are and their Apple
    /// Account. Wind Run never learns where that is. Nil when Apple couldn't say.
    static func lawApplies() async -> Bool? {
        let service = AgeRangeService.shared
        do {
            if try await service.requiredRegulatoryFeatures.contains(.declaredAgeRangeRequired) { return true }
            return try await service.isEligibleForAgeFeatures
        } catch {
            Trace.log(.prompt, "Age law check couldn't finish", ["error": String(describing: error)])
            return nil
        }
    }

    /// A device whose person confirmed their age themselves is asked again once a law applies to them.
    @MainActor
    static func recheckSelfConfirmed(defaults: UserDefaults = .standard) async {
        guard status(in: defaults) == .selfConfirmed, await lawApplies() == true else { return }
        defaults.removeObject(forKey: storageKey)
        Trace.log(.prompt, "Age check needed again: a law now applies")
    }

    static func answer(for response: AgeRangeService.Response) -> Answer {
        switch response {
        case .declinedSharing: .declined
        case .sharing(let range): answer(lowerBound: range.lowerBound, upperBound: range.upperBound)
        @unknown default: .unavailable
        }
    }

    static func answer(for error: any Error) -> Answer {
        guard let error = error as? AgeRangeService.Error else { return .failed }
        switch error {
        case .network, .invalidRequest: return .failed
        // Turned down Apple's own age setup.
        case .declinedOnboarding: return .declined
        // No Apple Account, or Apple doesn't offer age ranges here.
        case .notAvailable, .invalidAccount: return .unavailable
        @unknown default: return .unavailable
        }
    }
}
#endif

#if DEBUG
extension AgeCheck {
    /// Screenshots and UI tests skip the check. Launch with `-ageCheck adult`, `minor` or `ask` to show a page
    /// whatever the device knows. Debug builds only.
    enum Demo {
        /// The status to use in place of the stored one: `.some(nil)` for `ask`, `nil` to use the stored one.
        static var override: Status?? {
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-ageCheck") {
                let value = arguments.indices.contains(index + 1) ? arguments[index + 1] : ""
                return .some(Status(rawValue: value))
            }
            // Every demo and seed argument opens straight onto the app.
            let skips = arguments.dropFirst().contains { $0.hasSuffix("Demo") || $0.hasPrefix("-seed") || $0 == "-searchUITests" }
            return skips ? .some(.adult) : nil
        }
    }
}
#endif
