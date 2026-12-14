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
}
