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

    func testSimulatorExplainsUnavailableCameraAndSyntheticInput() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic"]
        app.launch()

        XCTAssertFalse(app.buttons["cameraSource"].isEnabled)
        assertText("シミュレータではカメラを使用できません。", in: app, id: "cameraUnavailable")
        assertText("入力: デモ映像（合成）", in: app, id: "frameSource")
    }

    func testCameraDenialOffersSettingsAndKeepsDemoRunning() {
        let app = XCUIApplication()
        app.launchArguments = ["-simulateCameraDenied"]
        app.launch()

        app.buttons["cameraSource"].tap()
        assertText("カメラの使用が許可されていません。", in: app, id: "cameraIssue")
        XCTAssertTrue(app.buttons["cameraSettings"].isEnabled)
        assertText("入力: デモ映像（合成）", in: app, id: "frameSource")
        app.buttons["obstacleLeft"].tap()
        XCTAssertEqual(app.staticTexts["decision"].label, "右旋回")
    }

    func testCameraFailureReturnsToDemoAndAllowsRetry() {
        let app = XCUIApplication()
        app.launchArguments = ["-simulateCameraFailure"]
        app.launch()

        app.buttons["cameraSource"].tap()
        assertText("カメラを開始または継続できませんでした。", in: app, id: "cameraIssue")
        assertText("入力: デモ映像（合成）", in: app, id: "frameSource")
        app.buttons["cameraRetry"].tap()
        assertText("カメラを開始または継続できませんでした。", in: app, id: "cameraIssue")
        app.buttons["blocked"].tap()
        XCTAssertEqual(app.staticTexts["decision"].label, "停止")
    }

    func testBriefHaltIsStillInRecentEventsAfterRecovery() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic"]
        app.launch()

        app.buttons["blocked"].tap()
        app.buttons["clear"].tap()
        XCTAssertEqual(app.staticTexts["reflex"].label, "NORMAL")
        app.swipeUp()
        assertText("閾値 35 未満", in: app, id: "reflexEvent-HALT")
        assertText("復帰閾値 75 を超過", in: app, id: "reflexEvent-NORMAL")
    }

    func testDashboardExplainsStatesScoresAndDecisionInJapanese() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic"]
        app.launch()

        assertText("通常", in: app, id: "reflexJapanese")
        assertText("NORMAL", in: app, id: "reflex")
        assertText("100 / 100", in: app, id: "clearance")
        assertText("距離や安全性を示すものではありません", in: app, id: "scoreGuide")
        assertText("破線：輪郭密度を測る範囲", in: app, id: "frameGuide")

        app.buttons["obstacleLeft"].tap()
        assertText("注意", in: app, id: "reflexJapanese")
        assertText("左側より右側の輪郭が少ないため右旋回", in: app, id: "decisionReason")
        app.buttons["blocked"].tap()
        assertText("停止", in: app, id: "reflexJapanese")
        assertText("スコアが停止閾値を下回ったため停止", in: app, id: "decisionReason")
    }

    private func assertText(_ expected: String, in app: XCUIApplication, id: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(element.label.contains(expected), element.label, file: file, line: line)
    }
}
