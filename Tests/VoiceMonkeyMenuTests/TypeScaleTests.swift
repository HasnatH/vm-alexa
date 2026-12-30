import XCTest
@testable import VoiceMonkeyCore

final class TypeScaleTests: XCTestCase {
    func testRegularTypeScale() {
        XCTAssertEqual(TypeScale.size(.screenTitle, choice: .regular), 26)
        XCTAssertEqual(TypeScale.size(.homeHeader, choice: .regular), 20)
        XCTAssertEqual(TypeScale.size(.rowTitle, choice: .regular), 16)
        XCTAssertEqual(TypeScale.size(.body, choice: .regular), 14)
        XCTAssertEqual(TypeScale.size(.sidebar, choice: .regular), 13)
        XCTAssertEqual(TypeScale.size(.caption, choice: .regular), 12)
        XCTAssertEqual(TypeScale.size(.time, choice: .regular), 14)
        XCTAssertEqual(TypeScale.size(.stamp, choice: .regular), 12)
    }

    func testSmallAndLargeTypeScale() {
        XCTAssertEqual(TypeScale.size(.screenTitle, choice: .small), 23)
        XCTAssertEqual(TypeScale.size(.homeHeader, choice: .small), 18)
        XCTAssertEqual(TypeScale.size(.caption, choice: .small), 11)
        XCTAssertEqual(TypeScale.size(.body, choice: .small), 13)
        XCTAssertEqual(TypeScale.size(.screenTitle, choice: .large), 30)
        XCTAssertEqual(TypeScale.size(.homeHeader, choice: .large), 23)
        XCTAssertEqual(TypeScale.size(.body, choice: .large), 16)
    }
}
