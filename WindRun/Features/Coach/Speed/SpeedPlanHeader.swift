//
//  SpeedPlanHeader.swift
//  Wind Run
//

import SwiftUI

/// The top of a Speed plan's screen: the time now against the target, and how that target compares with other
/// finishers. The time now moves after each time trial.
struct SpeedPlanHeader: View {
    let speed: SpeedGoal

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(speed.distance.name) · Go faster")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(speed.nowSeconds.map(SpeedFormat.time) ?? "Speed trial first")
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                    Image(systemName: "arrow.right")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("to")
                    Text(SpeedFormat.time(speed.targetSeconds))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.tint)
                        .monospacedDigit()
                }
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Divider()
            FinisherComparisonCard(distance: speed.distance, time: speed.targetSeconds, now: speed.nowSeconds, screen: "Coach plan")
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .windRunGlassCard()
    }

    private var line: String {
        guard let improvement = speed.improvement else {
            return "Week 1's speed trial sets your paces."
        }
        if improvement <= 0 { return "You're at your target. The plan keeps you there." }
        return "\((improvement * 100).formatted(.number.precision(.fractionLength(1))))% to go. Paces come from your time now and move up after each time trial."
    }
}
