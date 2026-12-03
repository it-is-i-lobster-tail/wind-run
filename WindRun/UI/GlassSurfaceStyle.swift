//
//  GlassSurfaceStyle.swift
//  Wind Run
//

import SwiftUI

extension Color {
    /// Glass tint that follows the system theme: white in light mode, black in dark mode.
    static let glassSurface = Color(uiColor: .systemBackground)
}

extension View {
    /// A padded, full-width glass card with its content on the leading edge.
    func windRunCard() -> some View {
        padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .windRunGlassCard()
    }

    func windRunGlassCard(interactive: Bool = false) -> some View {
        glassEffect(
            .regular
                .tint(.glassSurface.opacity(VisualOpacity.standard))
                .interactive(interactive),
            in: .rect(cornerRadius: LayoutMetrics.cardCornerRadius)
        )
    }
}
