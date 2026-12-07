//
//  LocalFolder.swift
//  Wind Run
//

import Foundation

/// Folders in Application Support for files this device can rebuild or doesn't need to keep, so they're
/// left out of iCloud and device backups.
nonisolated enum LocalFolder {
    /// The named folder, made if it isn't there yet.
    static func unbackedUp(_ name: String) throws -> URL {
        let manager = FileManager.default
        let support = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var folder = support.appendingPathComponent(name, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder
    }
}
