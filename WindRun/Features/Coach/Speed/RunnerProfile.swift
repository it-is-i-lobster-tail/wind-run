//
//  RunnerProfile.swift
//  Wind Run
//

import Foundation
import HealthKit

/// The birthday and sex the race comparison can use to place a time among runners the same age and sex (the owner,
/// 2026-11-30 and 2026-12-01). Optional: with neither, a time is compared with all finishers. Filled in from Apple
/// Health when the runner allows it, and changeable by hand.
///
/// Kept only on this iPhone, in its own UserDefaults keys: never in iCloud (`CloudSettings`), never sent to the
/// watch (`SettingsSync`), never in exports or trace logs. The Privacy Policy says so.
struct RunnerProfile: Equatable {
    static let birthdayKey = "runnerProfile.birthday"
    static let sexKey = "runnerProfile.sex"

    var birthday: Date?
    var sex: FinisherSex?

    static func load(from defaults: UserDefaults = .standard) -> RunnerProfile {
        let seconds = defaults.object(forKey: birthdayKey) as? Double
        return RunnerProfile(
            birthday: seconds.map { Date(timeIntervalSinceReferenceDate: $0) },
            sex: defaults.string(forKey: sexKey).flatMap(FinisherSex.init(rawValue:))
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        if let birthday {
            defaults.set(birthday.timeIntervalSinceReferenceDate, forKey: Self.birthdayKey)
        } else {
            defaults.removeObject(forKey: Self.birthdayKey)
        }
        if let sex {
            defaults.set(sex.rawValue, forKey: Self.sexKey)
        } else {
            defaults.removeObject(forKey: Self.sexKey)
        }
    }

    /// Whole years on `date`, so the comparison moves up an age as birthdays pass.
    func age(on date: Date = .now, calendar: Calendar = .current) -> Int? {
        guard let birthday else { return nil }
        return calendar.dateComponents([.year], from: birthday, to: date).year
    }

    var isEmpty: Bool { birthday == nil && sex == nil }

    /// The birthdays the picker offers: 18 to 100 years ago.
    static func birthdayRange(now: Date = .now, calendar: Calendar = .current) -> ClosedRange<Date> {
        let latest = calendar.date(byAdding: .year, value: -18, to: now) ?? now
        let earliest = calendar.date(byAdding: .year, value: -100, to: now) ?? now
        return earliest ... latest
    }
}

/// Reads date of birth and sex from Apple Health, asking for them the first time. Nothing is read without the
/// runner's tap, and nothing is written to Health.
@MainActor
enum RunnerProfileHealth {
    private static let store = HKHealthStore()

    static var readTypes: Set<HKObjectType> {
        Set([HKCharacteristicTypeIdentifier.dateOfBirth, .biologicalSex].compactMap { HKObjectType.characteristicType(forIdentifier: $0) })
    }

    /// What Health has, empty when it has neither, the runner said no, or Health isn't on this device. iOS doesn't
    /// say which: a "no" looks the same as nothing set.
    static func read() async -> RunnerProfile {
        guard HKHealthStore.isHealthDataAvailable() else { return RunnerProfile() }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
        } catch {
            Trace.log(.coach, "Health profile not asked", ["error": "\(type(of: error))"])
            return RunnerProfile()
        }
        var profile = RunnerProfile()
        if let components = try? store.dateOfBirthComponents() {
            profile.birthday = Calendar.current.date(from: components)
        }
        if let sex = try? store.biologicalSex().biologicalSex {
            switch sex {
            case .female: profile.sex = .woman
            case .male: profile.sex = .man
            default: profile.sex = nil
            }
        }
        // Whether each came back, never the values.
        Trace.log(.coach, "Health profile read", ["birthday": profile.birthday != nil, "sex": profile.sex != nil])
        return profile
    }
}
