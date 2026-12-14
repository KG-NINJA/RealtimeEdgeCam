import XCTest

final class RobotDashboardTests: XCTestCase {
    func testSyntheticFramesDriveReflexAndDecision() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic"]
        app.launch()

        let reflex = app.staticTexts["reflex"]
        let decision = app.staticTexts["decision"]
        XCTAssertTrue(reflex.waitForExistence(timeout: 5))
        XCTAssertEqual(reflex.label, "NORMAL")
        XCTAssertEqual(decision.label, "前進")

        for (scene, state, action) in [
            ("obstacleLeft", "CAUTION", "右旋回"),
            ("obstacleRight", "CAUTION", "左旋回"),
            ("blocked", "HALT", "停止"),
            ("clear", "NORMAL", "前進")
        ] {
            app.buttons[scene].tap()
            XCTAssertEqual(reflex.label, state)
            XCTAssertEqual(decision.label, action)
        }
    }
}
