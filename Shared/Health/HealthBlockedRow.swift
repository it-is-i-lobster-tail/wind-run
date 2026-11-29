//
//  HealthBlockedRow.swift
//  Wind Run
//

import SwiftUI

/// A line under a Health switch that's on while Health says no, so the switch doesn't look as if it works.
/// On the iPhone it opens Settings, where Health's permissions for Wind Run are.
struct HealthBlockedRow: View {
    /// What can't happen, such as "Workouts aren't being saved".
    let what: String
    let screen: String

    #if os(iOS)
    @Environment(\.openURL) private var openURL
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(verbatim: "Blocked in Health. \(what).")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            .font(.subheadline)
            #if os(iOS)
            Button("Open Settings") {
                Trace.tap(screen, "Health blocked: Open Settings")
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .font(.subheadline.weight(.semibold))
            #endif
        }
        .accessibilityElement(children: .contain)
    }
}
