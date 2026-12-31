import XCTest
@testable import FreshPastes

final class MechanicsTests: XCTestCase {
    func testCleaningConstants() {
        XCTAssertEqual(Mechanics.pollInterval, 0.5)
        XCTAssertEqual(Mechanics.stringEncoding, .utf8)
    }

    func testPreferenceConstants() {
        XCTAssertEqual(Mechanics.dockCheckboxLockout, 0.8)
        let defaults = Mechanics.registeredDefaults
        XCTAssertEqual(defaults["autoClearEnabled"] as? Bool, true)
        XCTAssertEqual(defaults["showDockIcon"] as? Bool, false)
        XCTAssertEqual(defaults.count, 2)
    }

    func testWindowSizesAreOnTheFourPointGrid() {
        for size in [Mechanics.mainWindowSize, Mechanics.guideWindowSize] {
            XCTAssertEqual(size.width.truncatingRemainder(dividingBy: 4), 0)
            XCTAssertEqual(size.height.truncatingRemainder(dividingBy: 4), 0)
            XCTAssertGreaterThan(size.width, 0)
            XCTAssertGreaterThan(size.height, 0)
        }
        XCTAssertEqual(Mechanics.mainWindowSize, CGSize(width: 480, height: 340))
        XCTAssertEqual(Mechanics.guideWindowSize, CGSize(width: 640, height: 400))
    }

    func testAppInfo() {
        XCTAssertEqual(AppInfo.name, "Fresh Pastes")
        XCTAssertFalse(AppInfo.version.isEmpty)
        XCTAssertTrue(AppInfo.copyright.contains(AppInfo.name))
        XCTAssertTrue(AppInfo.copyright.contains(String(AppInfo.currentYear)))
    }
}
