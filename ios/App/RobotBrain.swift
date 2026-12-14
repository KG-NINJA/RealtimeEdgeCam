import Foundation

struct ReflexPolicy: Decodable {
    struct Thresholds: Decodable {
        let criticalStopScore: Double
        let slowdownScore: Double
        let recoveryScore: Double
    }

    let thresholds: Thresholds

    static func load(from bundle: Bundle = .main) -> Self {
        if let url = bundle.url(forResource: "reflex-policy", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            if let policy = try? decoder.decode(Self.self, from: data) { return policy }
        }
        return Self(thresholds: .init(criticalStopScore: 35, slowdownScore: 65, recoveryScore: 75))
    }
}

enum Reflex: String {
    case normal = "NORMAL"
    case caution = "CAUTION"
    case halt = "HALT"
}

enum Decision: Equatable {
    case forward, left, right, stop
}

enum DecisionReason: String {
    case clear = "中央3列の輪郭が少なく、スコアが復帰閾値を超えたため前進。"
    case holdingNormal = "スコアが切り替え範囲内のため、通常状態で前進を継続。"
    case balanced = "左右の輪郭密度がほぼ同じため、注意状態で前進。"
    case fewerEdgesOnLeft = "右側より左側の輪郭が少ないため左旋回。"
    case fewerEdgesOnRight = "左側より右側の輪郭が少ないため右旋回。"
    case denseCenter = "中央3列の輪郭が多く、スコアが停止閾値を下回ったため停止。"
    case holdingHalt = "スコアが切り替え範囲内のため、停止を継続。"
    case waiting = "映像入力を待っているため停止。"
    case missingInput = "映像入力が途切れたため停止。"
    case paused = "アプリが非アクティブになったため停止。"
}

struct ReflexEvent: Identifiable {
    enum Reason: Equatable {
        case belowThreshold(score: Double, threshold: Double)
        case aboveThreshold(score: Double, threshold: Double)
        case clearedStop(score: Double, threshold: Double)
        case noInput, inputChanged, paused
    }

    let id = UUID()
    let timestamp: Date
    let reflex: Reflex
    let reason: Reason
}

struct RobotBrain {
    let policy: ReflexPolicy
    private(set) var reflex: Reflex = .halt
    private(set) var decisionReason: DecisionReason = .waiting
    private(set) var events: [ReflexEvent] = []

    mutating func update(_ perception: Perception, at timestamp: Date = .now) -> Decision {
        let thresholds = policy.thresholds
        let score = perception.clearance
        if score < thresholds.criticalStopScore {
            transition(to: .halt, reason: .belowThreshold(score: score, threshold: thresholds.criticalStopScore),
                       at: timestamp)
        } else if score < thresholds.slowdownScore {
            let reason: ReflexEvent.Reason = reflex == .halt
                ? .clearedStop(score: score, threshold: thresholds.criticalStopScore)
                : .belowThreshold(score: score, threshold: thresholds.slowdownScore)
            transition(to: .caution, reason: reason, at: timestamp)
        } else if score > thresholds.recoveryScore {
            transition(to: .normal, reason: .aboveThreshold(score: score, threshold: thresholds.recoveryScore),
                       at: timestamp)
        }

        switch reflex {
        case .halt:
            decisionReason = score < thresholds.criticalStopScore ? .denseCenter : .holdingHalt
            return .stop
        case .normal:
            decisionReason = score > thresholds.recoveryScore ? .clear : .holdingNormal
            return .forward
        case .caution:
            let left = perception.columns.prefix(3).reduce(0, +)
            let right = perception.columns.suffix(3).reduce(0, +)
            if abs(left - right) < 0.05 {
                decisionReason = .balanced
                return .forward
            }
            if left < right {
                decisionReason = .fewerEdgesOnLeft
                return .left
            }
            decisionReason = .fewerEdgesOnRight
            return .right
        }
    }

    mutating func loseInput(reason: ReflexEvent.Reason = .noInput, at timestamp: Date = .now) {
        switch reason {
        case .inputChanged: decisionReason = .waiting
        case .paused: decisionReason = .paused
        default: decisionReason = .missingInput
        }
        transition(to: .halt, reason: reason, at: timestamp)
    }

    private mutating func transition(to next: Reflex, reason: ReflexEvent.Reason, at timestamp: Date) {
        guard reflex != next else { return }
        reflex = next
        events.append(ReflexEvent(timestamp: timestamp, reflex: next, reason: reason))
        if events.count > 8 { events.removeFirst() }
    }
}

struct RobotSimulation {
    static let trailCapacity = 25
    private(set) var position = CGPoint(x: 0.5, y: 0.55)
    private(set) var heading = 0.0
    private(set) var trail: [CGPoint] = []

    mutating func step(_ decision: Decision, reflex: Reflex, seconds: Double) {
        guard reflex != .halt, decision != .stop, seconds > 0 else { return }

        let speed = reflex == .normal ? 0.14 : 0.06
        let targetHeading: Double
        switch decision {
        case .left: targetHeading = -.pi / 4
        case .right: targetHeading = .pi / 4
        case .forward, .stop: targetHeading = 0
        }
        let turnLimit = seconds * (decision == .forward ? 0.9 : 1.8)
        heading += min(turnLimit, max(-turnLimit, targetHeading - heading))
        let direction = Self.direction(at: heading)
        trail.append(position)
        if trail.count > Self.trailCapacity { trail.removeFirst() }
        position = CGPoint(
            x: position.x + direction.dx * speed * seconds,
            y: position.y + direction.dy * speed * seconds
        )
    }

    static func direction(at heading: Double) -> CGVector {
        CGVector(dx: sin(heading), dy: -cos(heading))
    }
}

struct RobotViewport {
    let size: CGSize
    let position: CGPoint

    var scale: Double { min(size.width, size.height) }

    func point(_ worldPoint: CGPoint) -> CGPoint {
        CGPoint(
            x: size.width * 0.5 + (worldPoint.x - position.x) * scale,
            y: size.height * 0.55 + (worldPoint.y - position.y) * scale
        )
    }

    func headingVector(_ heading: Double, length: Double) -> CGVector {
        let direction = RobotSimulation.direction(at: heading)
        return CGVector(dx: direction.dx * length * scale, dy: direction.dy * length * scale)
    }
}
