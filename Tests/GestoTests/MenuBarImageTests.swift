import AppKit
import Testing

@testable import Gesto

@MainActor
struct MenuBarImageTests {
    /// The tests run without the app bundle, so the files are never there.
    @Test func aMissingFileFallsBackToTheSymbol() throws {
        for symbol in ["hand.raised", "hand.raised.slash"] {
            let image = try #require(StatusMenu.menuBarImage("no-such-file", orSymbol: symbol), "\(symbol)")
            #expect(image.isTemplate)
            #expect(image.accessibilityDescription == "Gesto")
            #expect(image.size.width > 0 && image.size.height > 0)
        }
    }
}
