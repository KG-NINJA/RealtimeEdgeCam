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

struct RobotBrain {
    let policy: ReflexPolicy
    private(set) var reflex: Reflex = .halt

    mutating func update(_ perception: Perception) -> Decision {
        let thresholds = policy.thresholds
        let score = perception.clearance
        if score < thresholds.criticalStopScore {
            reflex = .halt
        } else if score < thresholds.slowdownScore {
            reflex = .caution
        } else if score > thresholds.recoveryScore {
            reflex = .normal
        }

        switch reflex {
        case .halt: return .stop
        case .normal: return .forward
        case .caution:
            let left = perception.columns.prefix(3).reduce(0, +)
            let right = perception.columns.suffix(3).reduce(0, +)
            if abs(left - right) < 0.05 { return .forward }
            return left < right ? .left : .right
        }
    }

    mutating func loseInput() { reflex = .halt }
}

struct RobotSimulation {
    private(set) var position = CGPoint(x: 0.5, y: 0.55)
    private(set) var heading = 0.0
    private(set) var trail: [CGPoint] = []

    mutating func step(_ decision: Decision, reflex: Reflex, seconds: Double) {
        guard reflex != .halt, decision != .stop, seconds > 0 else { return }

        let speed = reflex == .normal ? 0.14 : 0.06
        let turn = decision == .left ? -1.8 : decision == .right ? 1.8 : 0
        heading += turn * seconds
        let next = CGPoint(
            x: position.x + sin(heading) * speed * seconds,
            y: position.y - cos(heading) * speed * seconds
        )
        if (0.08...0.92).contains(next.x), (0.08...0.92).contains(next.y) {
            trail.append(position)
            if trail.count > 25 { trail.removeFirst() }
            position = next
        } else {
            position = CGPoint(x: 0.5, y: 0.55)
            trail.removeAll()
        }
    }
}
