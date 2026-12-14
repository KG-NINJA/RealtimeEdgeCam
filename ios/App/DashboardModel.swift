import AVFoundation
import Foundation
import SwiftUI

@MainActor
final class DashboardModel: ObservableObject {
    @Published private(set) var isCamera = false
    @Published private(set) var notice: String?
    @Published private(set) var perception: Perception?
    @Published private(set) var reflex: Reflex = .halt
    @Published private(set) var decision: Decision = .stop
    @Published private(set) var simulation = RobotSimulation()
    @Published var scene: DemoScene = .clear

    private let camera = CameraInput()
    private var brain = RobotBrain(policy: .load())
    private var active = false
    private var requestedCamera = false
    private var cameraRequest = 0
    private var previousTick: TimeInterval?
    private var lastCameraFrame: TimeInterval?

    var cameraAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        !ProcessInfo.processInfo.arguments.contains("-synthetic") &&
            AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
        #endif
    }

    func setActive(_ active: Bool) {
        self.active = active
        if active {
            if requestedCamera { startCamera() }
            tick()
        } else {
            cameraRequest += 1
            camera.stop()
            lastCameraFrame = nil
            previousTick = nil
            stopDecision()
        }
    }

    func chooseDemo() {
        requestedCamera = false
        cameraRequest += 1
        camera.stop()
        lastCameraFrame = nil
        isCamera = false
        notice = nil
        tick()
    }

    func chooseCamera() async {
        guard cameraAvailable, !requestedCamera else { return }
        requestedCamera = true
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        guard requestedCamera else { return }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            cameraFailure("カメラへのアクセスが許可されていないため、デモを表示中")
            return
        }
        if active { startCamera() }
    }

    func tick() {
        guard active else { return }
        let time = ProcessInfo.processInfo.systemUptime
        let elapsed = min(time - (previousTick ?? time), 0.25)
        previousTick = time

        if isCamera {
            guard let (frame, timestamp) = camera.recentFrame() else {
                stopDecision()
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
        perception = result
    }

    private func startCamera() {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        isCamera = true
        stopDecision()
        cameraRequest += 1
        let request = cameraRequest
        camera.start { [weak self] in
            guard let self, self.cameraRequest == request else { return }
            self.cameraFailure("カメラを開始できないため、デモを表示中")
        }
    }

    private func cameraFailure(_ text: String) {
        chooseDemo()
        notice = text
    }

    private func stopDecision() {
        brain.loseInput()
        if reflex != .halt { reflex = .halt }
        if decision != .stop { decision = .stop }
        if perception != nil { perception = nil }
    }
}
