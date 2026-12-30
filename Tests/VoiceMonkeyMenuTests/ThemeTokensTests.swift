import XCTest
@testable import VoiceMonkeyCore

final class ThemeTokensTests: XCTestCase {
    func testLightAndDarkTokensMatchTheSpec() {
        XCTAssertEqual(ThemeTokens.light["Primary Action"], "#607D68")
        XCTAssertEqual(ThemeTokens.light["Background"], "#F5F5F2")
        XCTAssertEqual(ThemeTokens.light["Accent Text"], "#8C5538")
        XCTAssertEqual(ThemeTokens.light["Sidebar"], "#202C3C")
        XCTAssertEqual(ThemeTokens.dark["Sidebar"], "#1A2430")
        XCTAssertEqual(ThemeTokens.dark["Surface"], "#2A3848")
        XCTAssertEqual(ThemeTokens.dark["Text Inverse"], "#202C3C")
        XCTAssertEqual(ThemeTokens.buttonLabelDark, "#202C3C")
    }
}
