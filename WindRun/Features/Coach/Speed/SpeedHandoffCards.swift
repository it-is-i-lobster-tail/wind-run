//
//  SpeedHandoffCards.swift
//  Wind Run
//

import SwiftUI

/// The cards that move a plan between the coaches (the owner, 2026-11-30): two weeks into a Speed plan whose long
/// runs fall short, the offer of the distance coach; on a distance plan working up to a Speed goal, what it's waiting
/// for; and for a week after the hand-back, a word that the Speed coach has taken over.
struct SpeedHandoffCards: View {
    let state: BuildPlanState
    let runs: [CoachRun]
    let unit: DistanceUnit
    let perform: (@escaping BuildCall) -> Void

    var body: some View {
        if SpeedHandoff.suggestsDistanceCoach(state, runs: runs), let speed = state.settings.speed {
            suggestion(speed)
        }
        if let waiting = state.settings.pendingSpeed {
            workingUp(waiting)
        }
        if let speed = state.settings.speed, let at = speed.handedBackAt, Date.now.timeIntervalSince(at) < 7 * 86_400 {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ready for speed work").font(.headline)
                    Text("You've covered the \(speed.distance.shortName) distance, so Go faster has taken over toward \(SpeedFormat.time(speed.targetSeconds)). Same weeks, same race day.")
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "stopwatch").foregroundStyle(.tint)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .windRunGlassCard()
            .onAppear { Trace.log(.coach, "Hand-back card shown") }
        }
    }

    /// "Building to a half is taking longer".
    private func suggestion(_ speed: SpeedGoal) -> some View {
        let long = SpeedHandoff.longRuns(in: state)
        let name = speed.distance.shortName
        return VStack(alignment: .leading, spacing: 10) {
            Text("Building to a \(name) is taking longer")
                .font(.headline)
            Text("Your long runs reached \(unit.weekly(long.done)) of the \(unit.weekly(long.planned)) planned so far. Progress stays the same, we'll just focus on building distance toward your \(name).")
                .foregroundStyle(.secondary)
            Button {
                Trace.tap("Coach plan", "Switch to the distance coach")
                perform { state, runs, now, calendar in
                    SpeedHandoff.switchToDistanceCoach(state, runs: runs, now: now, calendar: calendar)
                }
            } label: {
                HStack(spacing: 8) {
                    Text("Switch to the distance coach")
                    Text("Recommended")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.onAccent.opacity(0.25)))
                }
                .frame(maxWidth: .infinity)
            }
            .prominentAccentButton()
            Button("Keep going as I am") {
                Trace.tap("Coach plan", "Keep going as I am")
                perform { state, _, _, _ in SpeedHandoff.declineDistanceCoach(state) }
            }
            .frame(maxWidth: .infinity)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .windRunGlassCard()
        .onAppear { Trace.log(.coach, "Distance coach card shown", ["week": state.weeks.count]) }
    }

    /// On a distance plan with a Speed goal waiting.
    private func workingUp(_ goal: SpeedGoal) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text("Working up to your \(goal.distance.shortName)").font(.headline)
                Text("Once a run covers \(unit.weekly(goal.distance.coveredLongRunMeters)), Go faster takes over toward \(SpeedFormat.time(goal.targetSeconds)), keeping your weeks and race day.")
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "chart.line.uptrend.xyaxis").foregroundStyle(.tint)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .windRunGlassCard()
    }
}
