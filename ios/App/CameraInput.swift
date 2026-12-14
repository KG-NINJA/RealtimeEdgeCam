import AVFoundation
import CoreImage
import Foundation

final class CameraInput: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Failure {
        case failed, interrupted
    }

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "RealtimeEdgeCam.camera")
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let lock = NSLock()
    private var latest: (GrayFrame, TimeInterval)?
    private var lastSampleTime: TimeInterval = 0
    private var observers: [NSObjectProtocol] = []

    deinit {
        removeObservers()
    }

    func start(simulateFailure: Bool, onFailure: @escaping @MainActor (Failure) -> Void) {
        queue.async {
            guard self.session.isRunning == false else { return }
            self.removeObservers()
            let center = NotificationCenter.default
            self.observers = [
                (AVCaptureSession.runtimeErrorNotification, Failure.failed),
                (AVCaptureSession.wasInterruptedNotification, Failure.interrupted)
            ].map { name, failure in
                center.addObserver(forName: name, object: self.session, queue: nil) { _ in
                    DispatchQueue.main.async { onFailure(failure) }
                }
            }
            if simulateFailure {
                center.post(name: AVCaptureSession.runtimeErrorNotification, object: self.session)
                return
            }
            guard !self.session.inputs.isEmpty || self.configure() else {
                DispatchQueue.main.async { onFailure(.failed) }
                return
            }
            self.session.startRunning()
            if !self.session.isRunning { DispatchQueue.main.async { onFailure(.failed) } }
        }
    }

    func stop() {
        queue.async {
            self.removeObservers()
            if self.session.isRunning { self.session.stopRunning() }
            self.lock.lock()
            self.latest = nil
            self.lock.unlock()
        }
    }

    private func removeObservers() {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
    }

    func recentFrame() -> (GrayFrame, TimeInterval)? {
        lock.lock()
        defer { lock.unlock() }
        guard let latest, ProcessInfo.processInfo.systemUptime - latest.1 < 0.7 else { return nil }
        return latest
    }

    private func configure() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.sessionPreset = .vga640x480
        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        return true
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        let time = ProcessInfo.processInfo.systemUptime
        guard time - lastSampleTime >= 0.12, let buffer = sampleBuffer.imageBuffer else { return }
        lastSampleTime = time
        let image = CIImage(cvPixelBuffer: buffer).oriented(.right)
        let width = GrayFrame.width
        let height = GrayFrame.height
        let scale = max(Double(width) / image.extent.width, Double(height) / image.extent.height)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let crop = CGRect(
            x: scaled.extent.midX - Double(width) / 2, y: scaled.extent.midY - Double(height) / 2,
            width: Double(width), height: Double(height)
        )
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        rgba.withUnsafeMutableBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            context.render(
                scaled, toBitmap: base, rowBytes: width * 4, bounds: crop,
                format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()
            )
        }
        let pixels = stride(from: 0, to: rgba.count, by: 4).map { i -> UInt8 in
            let red = 77 * Int(rgba[i])
            let green = 150 * Int(rgba[i + 1])
            let blue = 29 * Int(rgba[i + 2])
            return UInt8((red + green + blue) >> 8)
        }
        lock.lock()
        latest = (GrayFrame(pixels: pixels), time)
        lock.unlock()
    }
}
