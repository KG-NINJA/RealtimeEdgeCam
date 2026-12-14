import XCTest

final class RobotDashboardTests: XCTestCase {
    func testSyntheticFramesDriveReflexAndDecision() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic"]
        app.launch()

        let reflex = element("reflex", in: app)
        let decision = element("decision", in: app)
        XCTAssertTrue(reflex.waitForExistence(timeout: 5))
        XCTAssertEqual(reflex.value as? String, "通常 (NORMAL)")
        XCTAssertTrue((decision.value as? String)?.hasPrefix("前進。") == true)

        for (scene, state, action) in [
            ("obstacleLeft", "CAUTION", "右旋回"),
            ("obstacleRight", "CAUTION", "左旋回"),
            ("blocked", "HALT", "停止"),
            ("clear", "NORMAL", "前進")
        ] {
            app.buttons[scene].tap()
            XCTAssertTrue((reflex.value as? String)?.hasSuffix("(\(state))") == true)
            XCTAssertTrue((decision.value as? String)?.hasPrefix("\(action)。") == true)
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
        assertValue("右旋回。", in: app, id: "decision")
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
        assertValue("停止。", in: app, id: "decision")
    }

    func testBriefHaltIsStillInRecentEventsAfterRecovery() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic"]
        app.launch()

        app.buttons["blocked"].tap()
        app.buttons["clear"].tap()
        assertValue("通常 (NORMAL)", in: app, id: "reflex")
        app.swipeUp()
        assertText("停止 (HALT)", in: app, id: "reflexEvent-HALT")
        assertValue("閾値 35 未満", in: app, id: "reflexEvent-HALT")
        assertValue("復帰閾値 75 を超過", in: app, id: "reflexEvent-NORMAL")
    }

    func testDashboardExplainsStatesScoresAndDecisionInJapanese() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic"]
        app.launch()

        assertValue("通常 (NORMAL)", in: app, id: "reflex")
        assertValue("100点中100点", in: app, id: "clearance")
        assertText("距離や安全性を示すものではありません", in: app, id: "scoreGuide")
        assertText("破線：輪郭密度を測る範囲", in: app, id: "frameGuide")

        app.buttons["obstacleLeft"].tap()
        assertValue("注意 (CAUTION)", in: app, id: "reflex")
        assertText("左側より右側の輪郭が少ないため右旋回", in: app, id: "decisionReason")
        app.buttons["blocked"].tap()
        assertValue("停止 (HALT)", in: app, id: "reflex")
        assertText("スコアが停止閾値を下回ったため停止", in: app, id: "decisionReason")
    }

    func testMaximumAccessibilitySizeKeepsControlsAndReadoutsReachable() {
        let app = XCUIApplication()
        app.launchArguments = ["-synthetic", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()

        let demo = app.buttons["demoSource"]
        let camera = app.buttons["cameraSource"]
        XCTAssertTrue(demo.isHittable)
        XCTAssertTrue(demo.isSelected)
        XCTAssertTrue(camera.exists)
        XCTAssertGreaterThanOrEqual(camera.frame.minY, demo.frame.maxY)

        let obstacle = app.buttons["obstacleLeft"]
        reveal(obstacle, in: app)
        obstacle.tap()
        XCTAssertTrue(obstacle.isSelected)

        let reflex = element("reflex", in: app)
        let decision = element("decision", in: app)
        let score = element("clearance", in: app)
        reveal(reflex, in: app)
        XCTAssertGreaterThan(reflex.frame.height, 75)
        XCTAssertGreaterThanOrEqual(decision.frame.minY, reflex.frame.maxY)
        assertValue("注意 (CAUTION)", in: app, id: "reflex")
        reveal(decision, in: app)
        assertValue("右旋回。左側より右側の輪郭が少ない", in: app, id: "decision")
        reveal(score, in: app)
        assertValue("距離や安全性を示すものではありません", in: app, id: "clearance")
        reveal(element("robotMap", in: app), in: app)
        assertValue("向きは上から右に45度", in: app, id: "robotMap")
        reveal(element("steeringSummary", in: app), in: app)
        assertValue("中央", in: app, id: "steeringSummary")
        XCTAssertEqual(element("steeringSummary", in: app).value as? String,
                       "左 37 パーセント、中央 47 パーセント、右 21 パーセント。左から、" +
                       "列1 16 パーセント、列2 54 パーセント（中密度）、列3 42 パーセント（中密度）、" +
                       "列4 42 パーセント（中密度）、列5 42 パーセント（中密度）、列6 56 パーセント（中密度）、" +
                       "列7 0 パーセント、列8 63 パーセント（中密度）、列9 0 パーセント")
        reveal(element("reflexHistory", in: app), in: app)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication,
                        file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<10 {
            if element.isHittable { return }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.33))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.isHittable, element.debugDescription, file: file, line: line)
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func assertText(_ expected: String, in app: XCUIApplication, id: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        let element = element(id, in: app)
        XCTAssertTrue(element.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(element.label.contains(expected), element.label, file: file, line: line)
    }

    private func assertValue(_ expected: String, in app: XCUIApplication, id: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let element = element(id, in: app)
        XCTAssertTrue(element.waitForExistence(timeout: 5), file: file, line: line)
        let value = element.value as? String
        XCTAssertTrue(value?.contains(expected) == true, value ?? "No value for \(id)", file: file, line: line)
    }
}
