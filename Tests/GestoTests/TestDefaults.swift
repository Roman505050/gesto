import Foundation
import Testing

/// Gives the test its own defaults domain and removes it afterwards.
func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
    // A path as the suite name keeps the plist out of ~/Library/Preferences.
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-tests-\(UUID().uuidString)")
    let defaults = try #require(UserDefaults(suiteName: file.path))
    defer {
        defaults.removePersistentDomain(forName: file.path)
        try? FileManager.default.removeItem(at: file.appendingPathExtension("plist"))
    }
    try body(defaults)
}
