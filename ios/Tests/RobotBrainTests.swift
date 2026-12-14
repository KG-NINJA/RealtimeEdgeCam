import XCTest
@testable import RealtimeEdgeCam

final class RobotBrainTests: XCTestCase {
    func testDemoFramesDriveTheExpectedDecisions() {
        var brain = RobotBrain(policy: .load())
        for (scene, decision, reflex) in [
            (DemoScene.clear, Decision.forward, Reflex.normal),
            (.obstacleLeft, .right, .caution),
            (.obstacleRight, .left, .caution),
            (.blocked, .stop, .halt)
        ] {
            let perception = EdgePerception.analyze(scene.frame)
            XCTAssertEqual(perception.columns.count, 9)
            XCTAssertNotNil(perception.edgeImage)
            XCTAssertEqual(brain.update(perception), decision, "\(scene)")
            XCTAssertEqual(brain.reflex, reflex, "\(scene)")
        }
    }

    func testPolicyThresholdsAndHysteresis() {
        let policy = ReflexPolicy.load()
        XCTAssertNotNil(Bundle.main.url(forResource: "reflex-policy", withExtension: "json"))
        XCTAssertEqual(policy.thresholds.criticalStopScore, 35)
        XCTAssertEqual(policy.thresholds.slowdownScore, 65)
        XCTAssertEqual(policy.thresholds.recoveryScore, 75)
        var brain = RobotBrain(policy: policy)

        func perception(score: Double) -> Perception {
            Perception(columns: Array(repeating: 1 - score / 100, count: 9), edges: [])
        }

        for (score, reflex, decision) in [
            (80.0, Reflex.normal, Decision.forward),
            (70, .normal, .forward),
            (60, .caution, .forward),
            (75, .caution, .forward),
            (34, .halt, .stop),
            (70, .halt, .stop),
            (76, .normal, .forward)
        ] {
            XCTAssertEqual(brain.update(perception(score: score)), decision)
            XCTAssertEqual(brain.reflex, reflex)
        }
        brain.loseInput()
        XCTAssertEqual(brain.reflex, .halt)
    }

    func testSimulationTurnsAndHalts() {
        var robot = RobotSimulation()
        let initial = robot.position
        robot.step(.forward, reflex: .normal, seconds: 0.2)
        XCTAssertLessThan(robot.position.y, initial.y)
        robot.step(.right, reflex: .caution, seconds: 0.2)
        XCTAssertGreaterThan(robot.position.x, initial.x)
        XCTAssertGreaterThan(robot.heading, 0)
        let beforeHalt = robot.position
        let trail = robot.trail
        robot.step(.stop, reflex: .halt, seconds: 0.2)
        XCTAssertEqual(robot.position, beforeHalt)
        XCTAssertEqual(robot.trail, trail)
    }

    func testLongForwardRunKeepsPositionAndContinuousTrail() {
        var robot = RobotSimulation()
        let initial = robot.position
        for _ in 0..<100 {
            let previous = robot.position
            robot.step(.forward, reflex: .normal, seconds: 0.17)
            XCTAssertEqual(robot.position.y, previous.y - 0.14 * 0.17, accuracy: 0.00001)
            XCTAssertEqual(robot.trail.last, previous)
        }
        XCTAssertLessThan(robot.position.y, initial.y - 2)
        XCTAssertEqual(robot.trail.count, RobotSimulation.trailCapacity)
        for (older, newer) in zip(robot.trail, robot.trail.dropFirst()) {
            XCTAssertEqual(older.y - newer.y, 0.14 * 0.17, accuracy: 0.00001)
        }
    }

    func testSustainedObstacleDoesNotLoopAndClearEasesBackToCourse() {
        for scene in [DemoScene.obstacleLeft, .obstacleRight] {
            var brain = RobotBrain(policy: .load())
            var robot = RobotSimulation()
            let obstacle = EdgePerception.analyze(scene.frame)
            let initial = robot.position
            var totalTurn = 0.0
            for _ in 0..<100 {
                let previous = robot
                robot.step(brain.update(obstacle), reflex: brain.reflex, seconds: 0.1)
                totalTurn += abs(robot.heading - previous.heading)
                XCTAssertLessThan(robot.position.y, previous.position.y)
            }
            let direction = scene == .obstacleLeft ? 1.0 : -1.0
            XCTAssertEqual(robot.heading, direction * .pi / 4, accuracy: 0.00001)
            XCTAssertLessThan(totalTurn, 2 * .pi)
            XCTAssertGreaterThan((robot.position.x - initial.x) * direction, 0.35)
            XCTAssertGreaterThan(initial.y - robot.position.y, 0.35)

            let clear = EdgePerception.analyze(DemoScene.clear.frame)
            XCTAssertEqual(brain.update(clear), .forward)
            for _ in 0..<10 {
                let previous = abs(robot.heading)
                robot.step(.forward, reflex: brain.reflex, seconds: 0.1)
                XCTAssertLessThanOrEqual(abs(robot.heading), previous)
            }
            let recovered = robot.position
            robot.step(.forward, reflex: brain.reflex, seconds: 0.1)
            XCTAssertEqual(robot.heading, 0, accuracy: 0.00001)
            XCTAssertEqual(robot.position.x, recovered.x, accuracy: 0.00001)
            XCTAssertLessThan(robot.position.y, recovered.y)
        }
    }

    func testHeadingAndTrailAlignOnNonSquareViewport() throws {
        var robot = RobotSimulation()
        for _ in 0..<10 { robot.step(.right, reflex: .caution, seconds: 0.1) }
        let viewport = RobotViewport(size: CGSize(width: 260, height: 110), position: robot.position)
        let previous = viewport.point(try XCTUnwrap(robot.trail.last))
        let current = viewport.point(robot.position)
        let dx = current.x - previous.x
        let dy = current.y - previous.y
        let arrow = viewport.headingVector(robot.heading, length: 0.1)
        let alignment = (dx * arrow.dx + dy * arrow.dy) / (hypot(dx, dy) * hypot(arrow.dx, arrow.dy))
        XCTAssertEqual(alignment, 1, accuracy: 0.00001)
    }

    func testRapidStopAndRecoveryRemainInHistoryWithoutChangingDecisions() {
        var brain = RobotBrain(policy: .load())
        let start = Date(timeIntervalSince1970: 1)
        XCTAssertEqual(brain.update(EdgePerception.analyze(DemoScene.clear.frame), at: start), .forward)
        let stopTime = start.addingTimeInterval(0.01)
        let blocked = EdgePerception.analyze(DemoScene.blocked.frame)
        XCTAssertEqual(brain.update(blocked, at: stopTime), .stop)
        XCTAssertEqual(brain.update(blocked, at: start.addingTimeInterval(0.02)), .stop)
        let recoveryTime = start.addingTimeInterval(0.06)
        let clear = EdgePerception.analyze(DemoScene.clear.frame)
        XCTAssertEqual(brain.update(clear, at: recoveryTime), .forward)

        XCTAssertEqual(brain.events.map(\.reflex), [.normal, .halt, .normal])
        XCTAssertEqual(brain.events.map(\.timestamp), [start, stopTime, recoveryTime])
        XCTAssertEqual(brain.events.dropFirst().map(\.reason), [
            .belowThreshold(score: blocked.clearance, threshold: 35),
            .aboveThreshold(score: clear.clearance, threshold: 75)
        ])
    }

    func testDecisionRationaleDescribesTheActualDemoInput() {
        var brain = RobotBrain(policy: .load())
        for (scene, reason) in [
            (DemoScene.clear, "中央3列の輪郭が少なく、スコアが復帰閾値を超えたため前進。"),
            (.obstacleLeft, "左側より右側の輪郭が少ないため右旋回。"),
            (.obstacleRight, "右側より左側の輪郭が少ないため左旋回。"),
            (.blocked, "中央3列の輪郭が多く、スコアが停止閾値を下回ったため停止。")
        ] {
            _ = brain.update(EdgePerception.analyze(scene.frame))
            XCTAssertEqual(brain.decisionReason.rawValue, reason, "\(scene)")
        }

        let inRetentionBand = Perception(columns: Array(repeating: 0.3, count: 9), edges: [])
        XCTAssertEqual(brain.update(inRetentionBand), .stop)
        XCTAssertEqual(brain.decisionReason, .holdingHalt)
        brain.loseInput(reason: .inputChanged)
        XCTAssertEqual(brain.decisionReason, .waiting)
    }
}
