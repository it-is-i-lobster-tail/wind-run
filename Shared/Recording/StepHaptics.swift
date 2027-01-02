//
//  StepHaptics.swift
//  Wind Run
//

import Foundation
#if os(watchOS)
import WatchKit
#elseif os(iOS)
import AudioToolbox
import UIKit
#endif

/// A buzz for a moment in a run worth feeling without looking: it started, it was saved, its next step is due,
/// its clock stopped or started, or something needs the runner. It plays on whichever device records the run.
/// Kept to these few, since the watch and a locked iPhone tell them apart only by the number of taps.
enum StepHaptic: Equatable, CaseIterable {
    /// A run without steps started. One with steps gets its first step's buzz instead.
    case started
    /// A work step starts: time to go.
    case work
    /// An easier step starts: warm up, recovery, walk or cool down.
    case easy
    /// The last step is done.
    case finished
    /// An open step, such as a walk break, has gone on a while.
    case reminder
    /// One of the last seconds of a timed step.
    case countdown
    /// The clock stopped, by auto-pause or the runner's Pause.
    case paused
    /// The clock started again, by auto-pause or the runner.
    case resumed
    /// The run was finished and saved.
    case saved
    /// The run was thrown away, on the watch.
    case discarded
    /// The run stopped getting its distance or heart rate.
    case problem
    /// The coach's cue to slow down, because heart rate stayed high.
    case easeOff

    /// What a step's start feels like.
    static func starting(_ step: PlannedIntervalStep) -> StepHaptic {
        step.kind == .work && !step.isWalk ? .work : .easy
    }
}

/// Which devices buzz. Each device buzzes during the runs it records.
enum HapticDevices: String, CaseIterable, Identifiable {
    case both
    case iPhone
    case watch
    case off

    static let storageKey = "hapticDevices"

    var id: Self { self }

    var name: String {
        switch self {
        case .both: "iPhone and Watch"
        case .iPhone: "iPhone only"
        case .watch: "Watch only"
        case .off: "Off"
        }
    }

    /// Whether the device this runs on buzzes.
    var includesThisDevice: Bool {
        #if os(watchOS)
        return self == .both || self == .watch
        #else
        return self == .both || self == .iPhone
        #endif
    }

    static func current(in defaults: UserDefaults = .standard) -> HapticDevices {
        defaults.string(forKey: storageKey).flatMap(HapticDevices.init) ?? .both
    }
}

/// How the buzzes feel. The iPhone and the watch share this setting.
enum HapticPattern: String, CaseIterable, Identifiable {
    case gentle
    case standard
    case strong

    static let storageKey = "hapticPattern"

    var id: Self { self }

    var name: String {
        switch self {
        case .gentle: "Gentle"
        case .standard: "Standard"
        case .strong: "Strong"
        }
    }

    /// What it feels like, for the settings footer, with the countdown distance in the runner's units.
    func summary(unit: DistanceUnit) -> String {
        let last = unit == .miles ? "100 ft" : "30 m"
        #if os(watchOS)
        switch self {
        case .gentle: return "One tap when a step changes, two when the workout is done, and no countdown."
        case .standard: return "Two taps for work, one for easy steps, three when the workout is done, and countdown taps in a step's last 3 seconds or \(last)."
        case .strong: return "Three taps for work, two for easy steps, four when the workout is done, and countdown taps in a step's last 3 seconds or \(last)."
        }
        #else
        switch self {
        case .gentle: return "One soft tap when a step changes, two when the workout is done, and no countdown."
        case .standard: return "A firm tap for work, a softer one for easy steps, and a tap in each of a step's last 3 seconds or \(last)."
        case .strong: return "Three buzzes for work, two for easy steps, and a firm tap in each of a step's last 3 seconds or \(last)."
        }
        #endif
    }

    /// The number of plain taps on the watch or vibrations on a locked iPhone. The count distinguishes work
    /// from easy steps and, in the standard and strong patterns, pause from resume.
    func vibrations(for haptic: StepHaptic) -> Int {
        switch self {
        case .gentle:
            switch haptic {
            case .countdown: 0
            case .finished, .saved: 2
            case .problem: 3
            case .started, .work, .easy, .reminder, .paused, .resumed, .discarded, .easeOff: 1
            }
        case .standard:
            switch haptic {
            case .work: 2
            case .started, .easy: 1
            case .finished, .saved: 3
            case .reminder, .easeOff: 2
            case .countdown: 1
            case .paused, .discarded: 1
            case .resumed: 2
            case .problem: 4
            }
        case .strong:
            switch haptic {
            case .work: 3
            case .started, .easy: 2
            case .finished, .saved: 4
            case .reminder, .easeOff: 3
            case .countdown: 1
            case .paused, .discarded: 2
            case .resumed: 3
            case .problem: 5
            }
        }
    }

    static func current(in defaults: UserDefaults = .standard) -> HapticPattern {
        defaults.string(forKey: storageKey).flatMap(HapticPattern.init) ?? .standard
    }

    /// The taps for a haptic, in order. Empty means this pattern skips it.
    func taps(for haptic: StepHaptic) -> [HapticTap] {
        switch self {
        case .gentle:
            switch haptic {
            case .started, .work, .easy, .reminder, .paused, .resumed, .discarded, .easeOff: [.click]
            case .finished, .saved: [.click, .click]
            case .problem: [.click, .click, .click]
            case .countdown: []
            }
        case .standard:
            switch haptic {
            case .started, .work: [.start]
            case .easy: [.stop]
            case .finished, .saved: [.success]
            case .reminder, .easeOff: [.notification]
            case .countdown: [.click]
            case .paused, .discarded: [.down]
            case .resumed: [.up]
            case .problem: [.notification, .notification]
            }
        case .strong:
            switch haptic {
            case .started: [.start, .start]
            case .work: [.start, .start, .start]
            case .easy: [.stop, .stop]
            case .finished, .saved: [.success, .success]
            case .reminder, .easeOff: [.notification, .notification]
            case .countdown: [.start]
            case .paused, .discarded: [.down, .down]
            case .resumed: [.up, .up]
            case .problem: [.notification, .notification, .notification]
            }
        }
    }
}

/// One tap of a pattern. The iPhone uses different feedback styles while the app is active.
enum HapticTap: Equatable {
    case click
    case start
    case stop
    case success
    case notification
    case down
    case up
}

enum StepHaptics {
    /// The gap between taps in one pattern. Taps closer than this run together on the watch.
    private static let tapGap: Duration = .milliseconds(350)
    /// A locked iPhone can only give its plain vibration, which lasts about 0.4 s, so its taps sit further apart.
    private static let vibrationGap: Duration = .milliseconds(600)

    /// Plays a haptic on this device straight away, as the settings ask: on the wrist during the run's
    /// workout session, and on the iPhone with the screen on, locked or in a pocket.
    static func play(_ haptic: StepHaptic, defaults: UserDefaults = .standard) {
        guard HapticDevices.current(in: defaults).includesThisDevice else { return }
        play(haptic, pattern: HapticPattern.current(in: defaults))
    }

    /// Plays a work step's start in a pattern, so the runner can feel it in Settings.
    static func sample(_ pattern: HapticPattern) {
        play(.work, pattern: pattern)
    }

    private static func play(_ haptic: StepHaptic, pattern: HapticPattern) {
        #if os(watchOS)
        // Use plain clicks because watchOS can pair its other haptic cues with a tone.
        play(Array(repeating: .click, count: pattern.vibrations(for: haptic)))
        #elseif os(iOS)
        // Locked or in a pocket, every tap is the same plain vibration, so the count tells steps apart.
        if UIApplication.shared.applicationState != .active {
            play(Array(repeating: .click, count: pattern.vibrations(for: haptic)))
            return
        }
        play(pattern.taps(for: haptic))
        #endif
    }

    private static func play(_ taps: [HapticTap]) {
        guard !taps.isEmpty else { return }
        Task { @MainActor in
            for (index, tap) in taps.enumerated() {
                if index > 0 {
                    try? await Task.sleep(for: gap)
                }
                play(tap)
            }
        }
    }

    @MainActor
    private static var gap: Duration {
        #if os(iOS)
        return UIApplication.shared.applicationState == .active ? tapGap : vibrationGap
        #else
        return tapGap
        #endif
    }

    @MainActor
    private static func play(_ tap: HapticTap) {
        #if os(watchOS)
        WKInterfaceDevice.current().play(.click)
        #elseif os(iOS)
        // The Taptic Engine's taps only play while the app is on screen. Locked or in a pocket, the run keeps
        // going in the background, and the plain vibration still plays.
        guard UIApplication.shared.applicationState == .active else {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            return
        }
        switch tap {
        case .click: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .start: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .stop: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .notification: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .down: UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .up: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        }
        #endif
    }
}
