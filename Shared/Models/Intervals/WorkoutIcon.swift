import SwiftUI
import UIKit

nonisolated enum WorkoutIcon {
    static let fallback = WorkoutSport.running.systemImage
    static let identifiers = Set(WorkoutSymbolGroup.all.flatMap(\.symbols))

    /// A workout's own icon, or nil to use its sport's. The treadmill symbols are never one: they're kept for
    /// treadmill workouts, which show them as their sport's icon.
    static func supported(_ value: String?) -> String? {
        guard let value, !WorkoutSport.treadmillSymbols.contains(value) else { return nil }
        if identifiers.contains(value) { return value }
        // Keep previously selected system artwork when the picker is curated.
        return UIImage(systemName: value) == nil ? nil : value
    }
}

struct WorkoutGlyph: View {
    let value: String?

    var body: some View {
        let name = value ?? WorkoutIcon.fallback
        let image = name.hasPrefix("workout.") ? Image(name) : Image(systemName: name)
        image.accessibilityHidden(true)
    }
}
