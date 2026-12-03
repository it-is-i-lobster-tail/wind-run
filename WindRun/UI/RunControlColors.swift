//
//  RunControlColors.swift
//  Wind Run
//

import SwiftUI

/// Discard and Finish on the paused run screen. Cooler, quieter takes on red and green, at the teal accent's
/// lightness in each mode (#006D80 light, #2EB0C7 dark), so they sit beside Resume rather than shout over
/// it. Symbols on them use `onAccent`, as on the teal: white on the deep light-mode fills, black on the
/// bright dark-mode ones.
extension ShapeStyle where Self == Color {
    /// A rose red: #A8384F light, #D26476 dark.
    static var discardFill: Color {
        adaptive(light: (0.659, 0.220, 0.310), dark: (0.824, 0.392, 0.463))
    }

    /// A sea green, leaning toward the teal: #1D7A5E light, #3FB58F dark.
    static var finishFill: Color {
        adaptive(light: (0.114, 0.478, 0.369), dark: (0.247, 0.710, 0.561))
    }

    private static func adaptive(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
}
