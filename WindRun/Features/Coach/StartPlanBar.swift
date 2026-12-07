//
//  StartPlanBar.swift
//  Wind Run
//

import SwiftUI

/// The "Start my plan" bar under a coach setup form, with what's still missing above the button.
struct StartPlanBar: View {
    /// Why the plan can't start yet, or nil.
    let problem: String?
    let canStart: Bool
    let start: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button(action: start) {
                Text("Start my plan").frame(maxWidth: .infinity)
            }
            .prominentAccentButton()
            .font(.headline)
            .controlSize(.extraLarge)
            .disabled(!canStart)
        }
        .padding()
    }
}
