@preconcurrency import AVFoundation
import SwiftUI

/// Kameraet. Al tilstand bruges kun på `queue`.
final class PhotoCamera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "argym.kamera")
    private var waiting: CheckedContinuation<Data?, Never>?

    static func device(front: Bool) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: front ? .front : .back)
    }
    static var isAvailable: Bool { device(front: true) != nil || device(front: false) != nil }

    /// Starter eller skifter kamera. Returnerer false, hvis kameraet ikke kan bruges.
    func start(front: Bool) async -> Bool {
        await withCheckedContinuation { c in queue.async { c.resume(returning: self.configure(front: front)) } }
    }
    func stop() {
        queue.async {
            self.finish(nil)
            if self.session.isRunning { self.session.stopRunning() }
        }
    }
    func take() async -> Data? {
        await withCheckedContinuation { c in
            queue.async {
                // capturePhoto lukker appen ned, hvis der ikke er en aktiv forbindelse.
                guard self.waiting == nil, self.session.isRunning, let link = self.output.connection(with: .video), link.isActive, link.isEnabled else {
                    c.resume(returning: nil)
                    return
                }
                self.waiting = c
                self.output.capturePhoto(with: AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]), delegate: self)
            }
        }
    }

    private func configure(front: Bool) -> Bool {
        guard let device = Self.device(front: front) ?? Self.device(front: !front), let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.inputs.forEach(session.removeInput)
        guard session.canAddInput(input) else { session.commitConfiguration(); return false }
        session.addInput(input)
        if session.outputs.isEmpty {
            guard session.canAddOutput(output) else { session.commitConfiguration(); return false }
            session.addOutput(output)
        }
        if let link = output.connection(with: .video) {
            if link.isVideoRotationAngleSupported(90) { link.videoRotationAngle = 90 }
            // Gemmes aldrig spejlvendt, så billeder fra begge kameraer kan sammenlignes.
            if link.isVideoMirroringSupported { link.automaticallyAdjustsVideoMirroring = false; link.isVideoMirrored = false }
        }
        session.commitConfiguration()
        if !session.isRunning { session.startRunning() }
        return session.isRunning
    }
    private func finish(_ data: Data?) {
        waiting?.resume(returning: data)
        waiting = nil
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { self.finish(data) }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        queue.async { self.finish(nil) }
    }
}

struct PhotoPreview: UIViewRepresentable {
    let session: AVCaptureSession
    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }
    func makeUIView(context: Context) -> Preview {
        let v = Preview()
        if let layer = v.layer as? AVCaptureVideoPreviewLayer {
            layer.session = session
            layer.videoGravity = .resizeAspectFill
        }
        return v
    }
    func updateUIView(_ v: Preview, context: Context) {}
}
