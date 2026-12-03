//
//  LinkTestSection.swift
//  Wind Run
//

import SwiftUI

/// Developer Tool → Watch Link Test: times how long a change takes to reach the paired Apple Watch and come
/// back, for each way Wind Run sends things. Numbers only; nothing about the runner is sent.
struct LinkTestSection: View {
    private var probe = LinkProbe.shared

    var body: some View {
        Section {
            Button {
                Trace.tap("Developer Tool", "Run Watch Link Test")
                Task { await probe.run() }
            } label: {
                Label {
                    Text(probe.isRunning ? "Testing…" : "Run Watch Link Test")
                } icon: {
                    if probe.isRunning {
                        ProgressView()
                    } else {
                        Image(systemName: "applewatch.radiowaves.left.and.right")
                    }
                }
            }
            .disabled(probe.isRunning)

            ForEach(probe.results) { stats in
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title(stats.channel))
                        .font(.subheadline.weight(.semibold))
                    Text(Self.numbers(stats))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Watch Link Test")
        } footer: {
            Text(probe.problem ?? "Open Wind Run on your Apple Watch first. Sends 30 tries each way and shows the round trip in milliseconds: there and back, so one way is about half.")
        }
    }

    private static func title(_ channel: LinkProbe.Channel) -> String {
        switch channel {
        case .message: "Live message (runs, Pause, settings)"
        case .context: "Background context (settings, workouts)"
        case .userInfo: "Queued transfer (commands while away)"
        }
    }

    private static func numbers(_ stats: LinkProbeStats) -> String {
        func ms(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))" } ?? "–" }
        return "avg \(ms(stats.average)) · p95 \(ms(stats.p95)) · max \(ms(stats.maximum)) ms · \(stats.samples.count) back, \(stats.lost) lost"
    }
}
