import AVFoundation
import Foundation
import SwiftUI

@MainActor
final class DashboardModel: ObservableObject {
    enum CameraIssue {
        case denied, restricted, failed, interrupted, noFrames

        var message: String {
            switch self {
            case .denied: return "カメラの使用が許可されていません。設定で許可できます。"
            case .restricted: return "端末の制限によりカメラを使用できません。"
            case .failed: return "カメラを開始または継続できませんでした。"
            case .interrupted: return "カメラが中断されました。"
            case .noFrames: return "カメラから映像を受信できませんでした。"
            }
        }

        var needsSettings: Bool { self == .denied || self == .restricted }
    }

    private enum CameraMode {
        case hardware, unavailable(String), simulateDenied, simulateFailure

        static func current() -> Self {
            let arguments = ProcessInfo.processInfo.arguments
            #if targetEnvironment(simulator)
            if arguments.contains("-simulateCameraDenied") { return .simulateDenied }
            if arguments.contains("-simulateCameraFailure") { return .simulateFailure }
            return .unavailable("シミュレータではカメラを使用できません。")
            #else
            if arguments.contains("-synthetic") { return .unavailable("デモ専用モードで起動しています。") }
            guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil else {
                return .unavailable("この端末では背面カメラを使用できません。")
            }
            return .hardware
            #endif
        }
    }

    @Published private(set) var isCamera = false
    @Published private(set) var cameraIssue: CameraIssue?
    @Published private(set) var perception: Perception?
    @Published private(set) var reflex: Reflex = .halt
    @Published private(set) var decision: Decision = .stop
    @Published private(set) var decisionReason: DecisionReason = .waiting
    @Published private(set) var simulation = RobotSimulation()
    @Published private(set) var reflexEvents: [ReflexEvent] = []
    @Published var scene: DemoScene = .clear

    private let camera = CameraInput()
    private let cameraMode = CameraMode.current()
    private var brain = RobotBrain(policy: .load())
    private var active = false
    private var requestedCamera = false
    private var permissionPending = false
    private var cameraRequest = 0
    private var cameraStartedAt: TimeInterval?
    private var previousTick: TimeInterval?
    private var lastCameraFrame: TimeInterval?

    var cameraUnavailableReason: String? {
        if case let .unavailable(reason) = cameraMode { return reason }
        return nil
    }

    private var authorizationStatus: AVAuthorizationStatus {
        switch cameraMode {
        case .simulateDenied: return .denied
        case .simulateFailure: return .authorized
        default: return AVCaptureDevice.authorizationStatus(for: .video)
        }
    }

    func setActive(_ active: Bool) {
        guard self.active != active else { return }
        self.active = active
        if active {
            if requestedCamera, !permissionPending { startAuthorizedCamera() }
            tick()
        } else {
            cameraRequest += 1
            camera.stop()
            cameraStartedAt = nil
            lastCameraFrame = nil
            previousTick = nil
            stopDecision(.paused)
        }
    }

    func chooseDemo() {
        switchToDemo()
        cameraIssue = nil
    }

    private func switchToDemo() {
        requestedCamera = false
        cameraRequest += 1
        camera.stop()
        cameraStartedAt = nil
        lastCameraFrame = nil
        isCamera = false
        tick()
    }

    func chooseCamera() async {
        guard cameraUnavailableReason == nil, !requestedCamera, !permissionPending else { return }
        requestedCamera = true
        if authorizationStatus == .notDetermined {
            permissionPending = true
            _ = await AVCaptureDevice.requestAccess(for: .video)
            permissionPending = false
        }
        guard requestedCamera else { return }
        startAuthorizedCamera()
    }

    func tick() {
        guard active else { return }
        let time = ProcessInfo.processInfo.systemUptime
        let elapsed = min(time - (previousTick ?? time), 0.25)
        previousTick = time

        if isCamera {
            guard let (frame, timestamp) = camera.recentFrame() else {
                if lastCameraFrame != nil || (cameraStartedAt.map { time - $0 > 3 } ?? false) {
                    cameraFailure(.noFrames)
                }
                return
            }
            if timestamp != lastCameraFrame {
                lastCameraFrame = timestamp
                evaluate(frame)
            }
        } else {
            evaluate(scene.frame)
        }
        simulation.step(decision, reflex: reflex, seconds: elapsed)
    }

    private func evaluate(_ frame: GrayFrame) {
        let result = EdgePerception.analyze(frame)
        decision = brain.update(result)
        reflex = brain.reflex
        decisionReason = brain.decisionReason
        updateEvents()
        perception = result
    }

    private func startAuthorizedCamera() {
        switch authorizationStatus {
        case .authorized: break
        case .denied, .notDetermined: cameraFailure(.denied); return
        case .restricted: cameraFailure(.restricted); return
        @unknown default: cameraFailure(.failed); return
        }

        guard active, cameraStartedAt == nil else { return }
        cameraIssue = nil
        isCamera = true
        cameraStartedAt = ProcessInfo.processInfo.systemUptime
        stopDecision(.inputChanged)
        cameraRequest += 1
        let request = cameraRequest
        let simulateFailure: Bool
        if case .simulateFailure = cameraMode { simulateFailure = true } else { simulateFailure = false }
        camera.start(simulateFailure: simulateFailure) { [weak self] failure in
            guard let self, self.cameraRequest == request else { return }
            self.cameraFailure(failure == .interrupted ? .interrupted : .failed)
        }
    }

    private func cameraFailure(_ issue: CameraIssue) {
        if isCamera { stopDecision(.noInput) }
        switchToDemo()
        cameraIssue = issue
    }

    private func stopDecision(_ reason: ReflexEvent.Reason) {
        brain.loseInput(reason: reason)
        decisionReason = brain.decisionReason
        updateEvents()
        if reflex != .halt { reflex = .halt }
        if decision != .stop { decision = .stop }
        if perception != nil { perception = nil }
    }

    private func updateEvents() {
        if reflexEvents.last?.id != brain.events.last?.id { reflexEvents = brain.events }
    }
}
