//
//  ProminentAccentButton.swift
//  Wind Run
//

import SwiftUI

extension View {
    /// The prominent accent button, with its text through `onAccent` so it reads on the deep teal in
    /// light mode and the bright teal in dark mode.
    func prominentAccentButton() -> some View {
        buttonStyle(.glassProminent)
            .foregroundStyle(.onAccent)
    }
}
