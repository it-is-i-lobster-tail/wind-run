//
//  FinisherPercentiles.swift
//  Wind Run
//

import Foundation

/// The runner's sex for the comparison card, set only inside the card and kept on the device (the owner, 2026-11-30).
enum FinisherSex: String, Codable, CaseIterable, Hashable {
    case woman
    case man

    var name: String { self == .woman ? "Woman" : "Man" }
    var plural: String { self == .woman ? "women" : "men" }
}

/// Where a time sits among race finishers: "faster than 84% of 10K finishers". Built from published percentile
/// tables (`FinisherDataSources`), so no race results are in the app. Comparing against all finishers needs nothing;
/// age and sex narrow it when the runner has set them in the card.
enum FinisherPercentiles {
    /// The share of finishers each table entry is the time for, fastest first: the fastest 1%, 10%, 20% ... 90%.
    static let fastestShares: [Double] = [1, 10, 20, 30, 40, 50, 60, 70, 80, 90]

    /// The highest and lowest "faster than" the card shows. Past the tables' ends the curve is drawn out from its
    /// last two points, and these keep it from claiming more than the data can say.
    static let fasterThanRange: ClosedRange<Double> = 1 ... 99.5

    /// Seconds for each of `fastestShares`, from RunRepeat's percentile tables (35 million results, 28,000 races,
    /// updated March 2024). `nil` sex is everyone.
    static func table(_ distance: SpeedDistance, sex: FinisherSex?) -> [Double] {
        let rows: [String]
        switch (distance, sex) {
        case (.fiveK, nil): rows = ["18:40", "25:20", "28:13", "30:26", "32:29", "34:37", "36:58", "39:48", "43:39", "50:04"]
        case (.fiveK, .some(.woman)): rows = ["21:39", "28:24", "31:09", "33:19", "35:21", "37:28", "39:47", "42:36", "46:23", "52:24"]
        case (.fiveK, .some(.man)): rows = ["17:30", "23:26", "26:04", "27:58", "29:41", "31:28", "33:28", "35:55", "39:21", "45:43"]
        case (.tenK, nil): rows = ["36:18", "48:11", "52:47", "56:03", "59:05", "1:02:08", "1:05:38", "1:10:08", "1:16:45", "1:27:58"]
        case (.tenK, .some(.woman)): rows = ["41:12", "53:35", "58:01", "1:01:02", "1:03:50", "1:06:54", "1:10:38", "1:15:36", "1:22:46", "1:33:14"]
        case (.tenK, .some(.man)): rows = ["34:24", "45:11", "49:37", "52:28", "54:50", "57:15", "1:00:02", "1:03:43", "1:09:13", "1:19:21"]
        case (.halfMarathon, nil): rows = ["1:23:59", "1:47:10", "1:56:12", "2:02:48", "2:08:54", "2:14:59", "2:21:42", "2:29:48", "2:41:05", "2:59:18"]
        case (.halfMarathon, .some(.woman)): rows = ["1:35:55", "1:57:01", "2:05:58", "2:12:25", "2:18:10", "2:24:03", "2:30:44", "2:39:05", "2:50:31", "3:08:21"]
        case (.halfMarathon, .some(.man)): rows = ["1:18:37", "1:40:35", "1:49:13", "1:55:03", "1:58:16", "1:59:48", "2:09:58", "2:16:31", "2:25:57", "2:42:48"]
        case (.marathon, nil): rows = ["2:50:48", "3:31:46", "3:49:53", "4:02:56", "4:15:09", "4:26:33", "4:38:30", "4:52:18", "5:11:00", "5:41:45"]
        case (.marathon, .some(.woman)): rows = ["3:11:35", "3:49:22", "4:06:58", "4:20:24", "4:31:21", "4:42:09", "4:53:37", "5:07:36", "5:26:40", "5:56:31"]
        case (.marathon, .some(.man)): rows = ["2:44:18", "3:22:40", "3:40:13", "3:53:07", "4:03:47", "4:14:29", "4:25:33", "4:38:26", "4:55:33", "5:25:26"]
        }
        return rows.map(seconds)
    }

    /// How much slower (over 1) or faster (under 1) runners of `age` finish than the whole field, by the middle of
    /// each age band. 5K and 10K use Brian Rock's 2024 US 5K medians by age and sex; the half and marathon use
    /// RunRepeat's 2024 US marathon averages by age. Ages between band middles are read along the line between them,
    /// and ages past the ends take the end value.
    static func ageFactor(_ distance: SpeedDistance, sex: FinisherSex?, age: Double) -> Double {
        let points: [(age: Double, factor: Double)]
        switch distance {
        case .fiveK, .tenK:
            // Band medians over the sex's whole median (men 32:00, women 39:00), bands 15-18 to 70-79.
            let men: [(age: Double, factor: Double)] = [(16.5, 0.821), (20.5, 0.876), (26, 0.928), (34.5, 0.954), (44.5, 0.994), (54.5, 1.033), (64.5, 1.106), (74.5, 1.239)]
            let women: [(age: Double, factor: Double)] = [(16.5, 0.865), (20.5, 0.884), (26, 0.909), (34.5, 0.938), (44.5, 0.979), (54.5, 1.053), (64.5, 1.140), (74.5, 1.229)]
            switch sex {
            case .some(.man): points = men
            case .some(.woman): points = women
            case nil: points = zip(men, women).map { pair in (age: pair.0.age, factor: (pair.0.factor + pair.1.factor) / 2) }
            }
        case .halfMarathon, .marathon:
            // Band averages over the 4:34 average, bands 18-24 to 65 and over.
            points = [(21, 0.945), (29.5, 0.974), (39.5, 0.982), (49.5, 1.015), (59.5, 1.087), (70, 1.222)]
        }
        guard let first = points.first, let last = points.last else { return 1 }
        if age <= first.age { return first.factor }
        if age >= last.age { return last.factor }
        for (lower, upper) in zip(points, points.dropFirst()) where age <= upper.age {
            let share = (age - lower.age) / (upper.age - lower.age)
            return lower.factor + (upper.factor - lower.factor) * share
        }
        return last.factor
    }

    /// The share of finishers `time` beats, from 1 to 99.5: everyone when `sex` and `age` are nil, else finishers of
    /// that sex and age. Age moves the whole field by `ageFactor`, so a time is placed among runners its age.
    static func fasterThan(_ time: TimeInterval, distance: SpeedDistance, sex: FinisherSex? = nil, age: Double? = nil) -> Double {
        guard time > 0 else { return fasterThanRange.lowerBound }
        let factor = age.map { ageFactor(distance, sex: sex, age: $0) } ?? 1
        let share = fastestShare(of: time / factor, in: table(distance, sex: sex))
        return (100 - share).clamped(to: fasterThanRange)
    }

    /// The share of the field at or faster than `time`, read along the table, and drawn out past its ends.
    static func fastestShare(of time: TimeInterval, in table: [Double]) -> Double {
        let shares = fastestShares
        guard table.count == shares.count, table.count >= 2 else { return 50 }
        func line(_ i: Int, _ j: Int) -> Double {
            let span = table[j] - table[i]
            guard span > 0 else { return shares[i] }
            return shares[i] + (shares[j] - shares[i]) * (time - table[i]) / span
        }
        if time <= table[0] { return line(0, 1) }
        for i in 1 ..< table.count where time <= table[i] { return line(i - 1, i) }
        return line(table.count - 2, table.count - 1)
    }

    /// "35 to 39", the 5-year band an age falls in, from 18 and with 80 and over as one band.
    static func ageBand(_ age: Int) -> String {
        if age >= 80 { return "80 and over" }
        let lower = max(18, age / 5 * 5)
        return "\(lower) to \(lower == 18 ? 19 : lower + 4)"
    }

    /// "1:02:08" or "34:37" as seconds.
    static func seconds(_ text: String) -> Double {
        text.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }
}

/// What a place among finishers means at a real race, in plain words (plan doc, "The words that go with the number").
enum FinisherTier: CaseIterable, Hashable {
    case finishingStrong, aheadOfThePack, frontOfTheField, competitive, podiumContender, eliteAmateur

    init(fasterThan: Double) {
        switch fasterThan {
        case ..<50: self = .finishingStrong
        case ..<75: self = .aheadOfThePack
        case ..<90: self = .frontOfTheField
        case ..<97: self = .competitive
        case ..<99.5: self = .podiumContender
        default: self = .eliteAmateur
        }
    }

    var label: String {
        switch self {
        case .finishingStrong: "Finishing strong"
        case .aheadOfThePack: "Ahead of the pack"
        case .frontOfTheField: "Front of the field"
        case .competitive: "Competitive"
        case .podiumContender: "Podium contender"
        case .eliteAmateur: "Elite amateur"
        }
    }

    var sentence: String {
        switch self {
        case .finishingStrong: "You're in the pack with most finishers. Every block from here moves you up it."
        case .aheadOfThePack: "Faster than most finishers at a typical race."
        case .frontOfTheField: "In the front quarter at big city races."
        case .competitive: "Top 10%. Age-group places at small local races are within reach."
        case .podiumContender: "Contending for age-group wins at big races and overall podiums at small ones."
        case .eliteAmateur: "Among the fastest amateurs anywhere."
        }
    }
}

/// The published sources the comparison tables come from, credited behind the card's info button, in the FAQ and
/// in the terms (the owner, 2026-12-01). Only aggregated figures are used; no race result is in the app.
enum FinisherDataSources {
    struct Source: Hashable, Identifiable {
        let name: String
        let detail: String
        let url: URL

        var id: String { name }
    }

    static let all: [Source] = [
        Source(
            name: "RunRepeat, Compare Running Finish Times",
            detail: "Percentile tables for 5K, 10K, half and marathon, for everyone, women and men, from 35 million results at 28,000 races (updated March 2024).",
            url: URL(string: "https://runrepeat.com/how-do-you-masure-up-the-runners-percentile-calculator")!
        ),
        Source(
            name: "Brian Rock, What's a Good 5K Time? (Outside, 2025)",
            detail: "Median 5K times by age and sex from 2.2 million US 5K results in 2024, used to compare 5K and 10K times by age.",
            url: URL(string: "https://run.outsideonline.com/road/road-racing/whats-a-good-5k-time-heres-what-the-latest-data-says/")!
        ),
        Source(
            name: "RunRepeat, The State of US Marathons 2025",
            detail: "Average marathon times by age from 10.5 million US results, used to compare half and marathon times by age.",
            url: URL(string: "https://runrepeat.com/the-state-of-us-marathons-2025")!
        ),
    ]

    /// One line for under the card and in the FAQ.
    static let summary = "Comparisons use published race statistics from RunRepeat and Brian Rock. Wind Run turns them into estimates on your iPhone and isn't affiliated with either."
}
