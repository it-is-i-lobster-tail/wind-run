//
//  FAQFigure.swift
//  Wind Run
//
//  The FAQ's diagrams of how the coach plans, in plain words. Keep them in step with the Build Distance
//  engine (`Shared/Coach/Engine/Build/`): the charts read its limits and shares, and the flowcharts
//  simplify its rules.
//

import SwiftUI

struct FAQFigure: View {
    let figure: FAQ.Figure

    var body: some View {
        switch figure {
        case .growthRate:
            let base = 20.0
            let peak = 30.0
            let weeks = [4, 6, 10]
            ComparisonFigure(title: "Building from 20 km toward a 30 km peak",
                             labels: weeks.map { "\($0) building weeks left" },
                             values: weeks.map { 100 * BuildPlanner.rate(from: base, to: peak, weeks: $0) },
                             maximum: 10, unit: "% per build")
        case .easyBase:
            ComparisonFigure(title: "An easy week between two building weeks",
                             labels: ["Last building target", "Easy week", "Next build at 10%"],
                             values: [20, 20 * BuildLimits.easyWeekShare,
                                      BuildPlanner.grow(20, by: BuildLimits.maxGrowth, to: 30)],
                             maximum: 22, unit: " km")
        case .completion:
            ComparisonFigure(title: "Three finishes against a 20 km target",
                             labels: ["Eligible to grow", "Hold the base", "Counts as a low week"],
                             values: [20 * BuildLimits.doneShare, 20 * BuildLimits.lowShare, 9],
                             maximum: 20, unit: " km")
        case .weeklyLoop:
            WeeklyLoopChart()
        case .buildUp:
            BuildUpChart()
        case .weekSplit:
            WeekSplitChart()
        case .injury:
            InjuryChart()
        }
    }
}

/// Run the week, then the checks the coach makes before it plans the next one.
private struct WeeklyLoopChart: View {
    private var growth: String { percent(BuildLimits.minGrowth) + " to " + percent(BuildLimits.maxGrowth) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FlowStep(number: 1, title: "Run your week", detail: "Every run counts toward the week's distance, planned or not: from Wind Run, Apple Health, or logged by hand.")
            FlowArrow()
            FlowStep(number: 2, title: "The week ends", detail: "Then the coach plans the next one:")
            FlowArrow()
            FlowQuestion(title: "Easy week next?", detail: "Every 4th week, the taper week, and the week of your event")
            FlowOutcome(tone: .easeOff, when: "Yes", title: "Easy week", detail: "\(percent(1 - BuildLimits.easyWeekShare)) under your last building week, or \(percent(1 - BuildLimits.taperShare)) for a taper week.")
            FlowArrow(label: "No")
            FlowQuestion(title: "How much did you run?", detail: "Of your last week's distance")
            FlowOutcome(tone: .stepUp, when: "\(percent(BuildLimits.doneShare)) or more", title: "Build", detail: "Up \(growth), whatever reaches your peak week in time.")
            FlowOutcome(tone: .hold, when: "Under \(percent(BuildLimits.doneShare))", title: "Hold", detail: "The same distance again.")
            FlowOutcome(tone: .easeOff, when: "Under half, two weeks running", title: "Start lower", detail: "From what you've really run lately.")
            FlowArrow()
            FlowStep(number: 3, title: "Next week's runs", detail: "Split over your run days, with the long run on your long day. Then the loop starts again.")
        }
    }
}

/// A 16-week half marathon plan from 15 km a week: building weeks grow toward the peak, every 4th week is
/// easy, then the 2-week taper a half gets: a taper week and the event week. Worked out with the engine's own limits, so it moves with them.
private struct BuildUpChart: View {
    private enum Kind {
        case building, easy, taper, event
    }

    private struct Week {
        let number: Int
        let kind: Kind
        /// The week's distance, as a share of the peak.
        let share: Double
    }

    private static let weekCount = BuildLimits.defaultGoalWeeks

    private static let weeks: [Week] = {
        let schedule = EasyWeekSchedule.standard
        let peak = BuildGoal.defaultPeak(forMeters: GoalEvent.halfMarathon.meters ?? 21_097.5)
        let start = 15_000.0
        let taper = BuildLimits.defaultTaperWeeks(forMeters: GoalEvent.halfMarathon.meters ?? 21_097.5)
        let building = BuildPlanner.buildingWeeks(from: 1, count: weekCount, schedule: schedule, taperWeeks: taper)
        let rate = BuildPlanner.rate(from: start, to: peak, weeks: building)
        var current = start
        return (1 ... weekCount).map { number in
            switch BuildPlanner.weekKind(number, count: weekCount, schedule: schedule, taperWeeks: taper) {
            case .goal:
                return Week(number: number, kind: .event, share: current * BuildLimits.easyWeekShare / peak)
            case .taper:
                return Week(number: number, kind: .taper, share: current * BuildLimits.taperShare / peak)
            case .easy:
                return Week(number: number, kind: .easy, share: current * BuildLimits.easyWeekShare / peak)
            default:
                current = BuildPlanner.grow(current, by: rate, to: peak)
                return Week(number: number, kind: .building, share: current / peak)
            }
        }
    }()

    @ScaledMetric private var barHeight: CGFloat = 110
    @ScaledMetric(relativeTo: .caption2) private var flagHeight: CGFloat = 11

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Self.weeks, id: \.number) { week in
                    VStack(spacing: 4) {
                        // Resizable, so at the largest text sizes it shrinks to its column
                        // instead of making the row wider than the screen.
                        // Only the event week draws its flag; the others keep the same space empty.
                        if week.kind == .event {
                            Image(systemName: "flag.checkered")
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: flagHeight)
                                .accessibilityHidden(true)
                        } else {
                            Color.clear.frame(height: flagHeight)
                        }
                        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                            .fill(color(week.kind))
                            .frame(height: barHeight * week.share)
                        Text("\(week.number)")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.3)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Week \(week.number), \(spoken(week))")
                }
            }

            Grid(alignment: .leading, horizontalSpacing: LayoutMetrics.sectionSpacing, verticalSpacing: 4) {
                GridRow {
                    LegendItem(color: color(.building), title: "Building")
                    LegendItem(color: color(.easy), title: "Easy week")
                }
                GridRow {
                    LegendItem(color: color(.taper), title: "Taper week")
                    // As on the plan's timeline: the event week is an easy week, marked with the flag.
                    Label("Event week", systemImage: "flag.checkered")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Text("Weekly distance by week, in a 16-week half marathon plan")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func color(_ kind: Kind) -> Color {
        switch kind {
        case .building: .accentColor
        case .easy: .accentColor.opacity(VisualOpacity.standard)
        case .taper: .orange.opacity(VisualOpacity.standard)
        case .event: .accentColor.opacity(VisualOpacity.standard)
        }
    }

    private func spoken(_ week: Week) -> String {
        let share = percent(week.share) + " of the peak"
        switch week.kind {
        case .building: return week.share >= BuildLimits.peakTolerance ? "peak week" : "building, \(share)"
        case .easy: return "easy week, \(share)"
        case .taper: return "taper week, \(share)"
        case .event: return "event week, \(share)"
        }
    }
}

/// How a week's distance is shared out, in running order from the long run, for 2 to 4 run days.
private struct WeekSplitChart: View {
    private let dayCounts = [2, 3, 4]

    @ScaledMetric private var barHeight: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                ForEach(dayCounts, id: \.self) { days in
                    let shares = BuildPlanner.shares(runs: days)
                    GridRow {
                        Text("\(days) days")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .fixedSize()
                            .accessibilityHidden(true)
                        GeometryReader { proxy in
                            HStack(spacing: 2) {
                                ForEach(shares.indices, id: \.self) { index in
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(index == 0 ? Color.accentColor : Color.accentColor.opacity(VisualOpacity.standard))
                                        .overlay {
                                            Text(percent(shares[index]))
                                                .font(.caption2.weight(.semibold))
                                                .monospacedDigit()
                                                .foregroundStyle(index == 0 ? AnyShapeStyle(Color.onAccent) : AnyShapeStyle(.primary))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.6)
                                                .padding(.horizontal, 3)
                                        }
                                        .frame(width: max(0, (proxy.size.width - 2 * CGFloat(shares.count - 1)) * shares[index]))
                                }
                            }
                        }
                        .frame(height: barHeight)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(days) run days: " + shares.map(percent).joined(separator: ", "))
                    }
                }
            }

            HStack(spacing: LayoutMetrics.sectionSpacing) {
                LegendItem(color: .accentColor, title: "Long run")
                LegendItem(color: .accentColor.opacity(VisualOpacity.standard), title: "The runs after it")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Text("Each run's share of the week, in the order you run them")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// What each level of Report injury does to the plan.
private struct InjuryChart: View {
    private var half: String { percent(RecoverySettings.severe.reducedShare) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FlowStep(title: "Report injury", detail: "Pick how bad it is, and where it hurts if you like.")
            FlowArrow()
            FlowQuestion(title: "How bad is it?")
            FlowOutcome(tone: .hold, when: "Mild", title: "Hold", detail: "Pain that fades within about 30 minutes after a run. Your distance stops growing until you tap It's better.")
            FlowOutcome(tone: .pause, when: "Moderate", title: "Pause until you're cleared", detail: "You may need a physio. Tap Yes once a doctor or physio says you can train. Then a week off, and two weeks at \(half) of your week before.")
            FlowOutcome(tone: .pause, when: "Severe", title: "Pause until you're ready", detail: "It hurts too much to run. Tap I'm ready to run again when it doesn't. Then two weeks at \(half) of your week before.", isLast: true)
        }
    }
}

/// Each row shares a zero baseline and reads as a single labeled value to VoiceOver.
private struct ComparisonFigure: View {
    let title: String
    let labels: [String]
    let values: [Double]
    let maximum: Double
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.subheadline.bold())
            ForEach(labels.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 4) {
                    Text(labels[index] + " · " + values[index].formatted(.number.precision(.fractionLength(0...1))) + unit)
                        .font(.subheadline)
                    GeometryReader { geometry in
                        Capsule().fill(.quaternary).overlay(alignment: .leading) {
                            Capsule().fill(Color.accentColor)
                                .frame(width: geometry.size.width * min(1, values[index] / maximum))
                        }
                    }
                    .frame(height: 8)
                    .accessibilityHidden(true)
                }
            }
        }
    }
}

private struct LegendItem: View {
    let color: Color
    let title: String

    var body: some View {
        Label {
            Text(title)
        } icon: {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 12, height: 12)
        }
    }
}

/// "10%", for a share such as 0.1.
private func percent(_ share: Double) -> String {
    "\(Int((share * 100).rounded()))%"
}

#Preview("FAQ Figures") {
    ScrollView {
        VStack(alignment: .leading, spacing: 40) {
            ForEach(FAQ.Figure.allCases, id: \.self) { figure in
                FAQFigure(figure: figure)
            }
        }
        .padding(32)
        .background(Color(.secondarySystemGroupedBackground))
    }
    .background(Color(.systemGroupedBackground))
}
