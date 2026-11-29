//
//  AgeCheck.swift
//  Wind Run
//

import Foundation
#if os(iOS)
import DeclaredAgeRange
#endif

/// Wind Run is for adults only, checked the owner's way (2026-11-29), the same as PowerJack:
///
/// 1. Passed before on this iPhone: in, never asked again.
/// 2. Apple's `isEligibleForAgeFeatures` says no age law applies here: in, checked again next launch.
/// 3. `requiredRegulatoryFeatures` doesn't include `declaredAgeRangeRequired`: in, checked again next launch.
///    An error or no answer within 5 seconds at either step also lets the person in, checked again next launch.
/// 4. Otherwise Apple's Declared Age Range sheet asks. 18 or older passes and is saved. Under 18 is closed with
///    no button. Declining, or Apple not giving an age, is closed with Try Again.
///
/// The age only ever comes from Apple, never from a tap in Wind Run. Only "passed" (or "not needed", for the
/// watch) is kept, never an age. Apple's framework isn't on watchOS, so the watch takes the iPhone's answer with
/// the other synced settings.
enum AgeCheck {
    /// Where the outcome is kept: "adult" or "none". Never an age, a range or a "no".
    static let storageKey = "ageCheck"
    /// The age Wind Run asks Apple about. Its terms say 18 and older.
    static let minimumAge = 18
    /// How long Apple gets to say whether a law applies before the person is let in.
    static let lawCheckTimeout: Duration = .seconds(5)

    /// What this device has kept.
    enum Status: String {
        /// Apple shared that the person is 18 or older. Never asked again on this device.
        case adult
        /// The last launch found no age law asking for the age range, so nothing was asked. The iPhone checks
        /// again each launch; the watch opens on it.
        case notRequired = "none"
    }

    /// What one ask of Apple's sheet came back with.
    enum Answer: Equatable {
        /// Apple shared that the person is 18 or older.
        case adult
        /// Apple shared that the person is under 18.
        case minor
        /// The person chose not to share their age range.
        case declined
        /// Apple couldn't give an age, such as without an Apple Account, or couldn't be reached.
        case failed
    }

    /// Which screen shows in place of the app.
    enum Gate: Equatable {
        /// Working out whether to ask, for at most the law check's timeout.
        case checking
        /// The app as usual.
        case open
        /// Apple's sheet is up, or about to be.
        case asking
        /// Under 18: closed, with no button.
        case minor
        /// Declined, or Apple couldn't give an age: closed, with Try Again.
        case notShared
    }

    static func status(in defaults: UserDefaults = .standard) -> Status? {
        #if DEBUG
        if let demo = Demo.override { return demo }
        #endif
        return defaults.string(forKey: storageKey).flatMap(Status.init(rawValue:))
    }

    /// The gate for what Apple said about the law: ask only on a clear yes. Nil (an error or no answer in time)
    /// lets the person in, to be checked again next launch.
    static func mustAsk(lawApplies: Bool?) -> Bool {
        lawApplies == true
    }

    /// From Apple's two answers: asked only when `isEligibleForAgeFeatures` is true and
    /// `requiredRegulatoryFeatures` includes `declaredAgeRangeRequired`.
    static func lawApplies(eligible: Bool, requiresAgeRange: Bool) -> Bool {
        eligible && requiresAgeRange
    }

    /// The gate after one ask of Apple's sheet.
    static func gate(after answer: Answer) -> Gate {
        switch answer {
        case .adult: .open
        case .minor: .minor
        case .declined, .failed: .notShared
        }
    }

    /// Keeps a pass. Anything else isn't kept, so the next launch asks again.
    static func record(_ answer: Answer, in defaults: UserDefaults = .standard) {
        if answer == .adult { defaults.set(Status.adult.rawValue, forKey: storageKey) }
        // The answer itself isn't traced: whether someone is under 18 is theirs.
        Trace.log(.prompt, "Age check answered", ["passed": answer == .adult])
    }

    /// No law asks for the age here this launch. Kept so the watch opens too; the iPhone checks again next launch.
    /// A pass is never replaced.
    static func markNotRequired(in defaults: UserDefaults = .standard) {
        guard status(in: defaults) != .adult else { return }
        defaults.set(Status.notRequired.rawValue, forKey: storageKey)
    }

    /// A law applies and the person didn't pass: the watch stops opening on an earlier "not needed".
    static func clearNotRequired(in defaults: UserDefaults = .standard) {
        guard defaults.string(forKey: storageKey) == Status.notRequired.rawValue else { return }
        defaults.removeObject(forKey: storageKey)
    }

    /// The answer for the range Apple shared. Asked about 18 alone, Apple gives either 18 and up or up to 17.
    static func answer(lowerBound: Int?, upperBound: Int?) -> Answer {
        if let lowerBound, lowerBound >= minimumAge { return .adult }
        if let upperBound, upperBound < minimumAge { return .minor }
        // A range that doesn't say which side of 18, which asking about 18 alone shouldn't give.
        return .failed
    }
}

#if os(iOS)
extension AgeCheck {
    /// Whether Apple says a law here asks for the age range, worked out from where the person is and their Apple
    /// Account; Wind Run only learns the yes or no. Nil on an error or no answer within the timeout.
    static func lawApplies() async -> Bool? {
        // Whichever finishes first answers. Apple's call isn't awaited past the timeout, since a task group would
        // wait for it even after cancelling, and it may not stop when cancelled.
        let once = FirstAnswer()
        return await withCheckedContinuation { continuation in
            once.continuation = continuation
            Task {
                once.finish(with: await askAppleAboutLaw())
            }
            Task {
                try? await Task.sleep(for: lawCheckTimeout)
                if once.finish(with: nil) { Trace.log(.prompt, "Age law check timed out") }
            }
        }
    }

    private static func askAppleAboutLaw() async -> Bool? {
        let service = AgeRangeService.shared
        do {
            guard try await service.isEligibleForAgeFeatures else { return false }
            let requires = try await service.requiredRegulatoryFeatures.contains(.declaredAgeRangeRequired)
            return lawApplies(eligible: true, requiresAgeRange: requires)
        } catch {
            Trace.log(.prompt, "Age law check couldn't finish", ["error": String(describing: error)])
            return nil
        }
    }

    /// Resumes the law check once, with whichever answer comes first.
    private final class FirstAnswer: @unchecked Sendable {
        private let lock = NSLock()
        var continuation: CheckedContinuation<Bool?, Never>?

        /// True when this was the first answer.
        @discardableResult
        func finish(with answer: Bool?) -> Bool {
            lock.lock()
            let continuation = self.continuation
            self.continuation = nil
            lock.unlock()
            continuation?.resume(returning: answer)
            return continuation != nil
        }
    }

    /// Asks Apple, with its sheet, whether the person is 18 or older, and keeps a pass.
    @MainActor
    static func run(_ request: DeclaredAgeRangeAction, defaults: UserDefaults = .standard) async -> Answer {
        let answer: Answer
        do {
            answer = Self.answer(for: try await request(ageGates: minimumAge))
        } catch {
            answer = .failed
            Trace.log(.prompt, "Age check couldn't finish", ["error": String(describing: error)])
        }
        record(answer, in: defaults)
        return answer
    }

    static func answer(for response: AgeRangeService.Response) -> Answer {
        switch response {
        case .declinedSharing: .declined
        case .sharing(let range): answer(lowerBound: range.lowerBound, upperBound: range.upperBound)
        @unknown default: .failed
        }
    }
}
#endif

#if DEBUG
extension AgeCheck {
    /// Screenshots and UI tests skip the check. Launch with `-ageCheck minor`, `declined` or `ask` to show a page
    /// whatever Apple says. Debug builds only.
    enum Demo {
        /// The gate to show in place of the real check, if one was asked for.
        static var gate: Gate? {
            switch argument {
            case "minor": .minor
            case "declined": .notShared
            case "ask": .asking
            case "adult": .open
            default: nil
            }
        }

        /// The status to use in place of the stored one: `.some(nil)` for a page, `nil` to use the stored one.
        static var override: Status?? {
            if let argument { return .some(argument == "adult" ? .adult : nil) }
            // Every demo and seed argument opens straight onto the app.
            let arguments = ProcessInfo.processInfo.arguments
            let skips = arguments.dropFirst().contains { $0.hasSuffix("Demo") || $0.hasPrefix("-seed") || $0 == "-searchUITests" }
            return skips ? .some(.adult) : nil
        }

        private static var argument: String? {
            let arguments = ProcessInfo.processInfo.arguments
            guard let index = arguments.firstIndex(of: "-ageCheck") else { return nil }
            return arguments.indices.contains(index + 1) ? arguments[index + 1] : ""
        }
    }
}
#endif
