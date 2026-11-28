import AVFoundation
import QuartzCore

enum CoachError: LocalizedError {
    case cameraDenied, noCamera, noVideoTrack, cannotRead

    var errorDescription: String? {
        switch self {
        case .cameraDenied: return "Camera access is off. Turn it on in Settings › Form Coach."
        case .noCamera: return "No camera available (the simulator has none — try a video instead)."
        case .noVideoTrack: return "That file has no video track."
        case .cannotRead: return "Couldn't read that video."
        }
    }
}

/// Live camera. Frames arrive upright (rotation 90°) and unmirrored, so Vision's left/right stay anatomical.
// Capture state is confined to queue. Callbacks are set before start().
final class CameraSource: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    var onFrame: ((Frame) -> Void)?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "formcoach.camera")
    private let processor = FrameProcessor()
    private let position: AVCaptureDevice.Position
    private var stopped = false

    init(front: Bool) { position = front ? .front : .back }

    func start() async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else { throw CoachError.cameraDenied }
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    guard !self.stopped else { throw CancellationError() }
                    try self.configure()
                    self.session.startRunning()
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    func stop() {
        queue.async { self.stopped = true; self.session.stopRunning() }
    }

    private func configure() throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        #if os(iOS)
        session.automaticallyConfiguresApplicationAudioSession = false
        #endif
        session.sessionPreset = .hd1280x720

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            throw CoachError.noCamera
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw CoachError.noCamera }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { throw CoachError.noCamera }
        session.addOutput(output)

        if let c = output.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            if c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = false
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let t = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        if let frame = processor.process(pb, orientation: .up, time: t) { onFrame?(frame) }
    }
}

/// Uploaded video. Decoded frame by frame and paced to real time (slower if analysis can't keep up — never skips).
@MainActor
final class VideoFileSource {
    var onFrame: ((Frame) -> Void)?
    var onFinish: (() -> Void)?
    var onError: ((String) -> Void)?
    private let url: URL
    private var task: Task<Void, Never>?
    private var stopped = false

    init(url: URL) { self.url = url }

    func start() async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CoachError.noVideoTrack }
        let orientation = Self.orientation(for: try await track.load(.preferredTransform))

        try Task.checkCancellation()
        guard !stopped else { throw CancellationError() }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw CoachError.cannotRead }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CoachError.cannotRead }

        let deliver = onFrame, finish = onFinish, fail = onError
        task = Task.detached(priority: .userInitiated) {
            let processor = FrameProcessor()
            var wallStart: Double?
            var firstPTS = 0.0
            while !Task.isCancelled, let sample = output.copyNextSampleBuffer() {
                guard let pb = CMSampleBufferGetImageBuffer(sample) else { continue }
                let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                if wallStart == nil { wallStart = CACurrentMediaTime(); firstPTS = pts }
                let wait = wallStart! + (pts - firstPTS) - CACurrentMediaTime()
                if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
                guard !Task.isCancelled else { break }
                if let frame = processor.process(pb, orientation: orientation, time: pts) { deliver?(frame) }
            }
            let readError = reader.status == .failed ? reader.error?.localizedDescription ?? "Cannot read this video." : nil
            reader.cancelReading()
            guard !Task.isCancelled else { return }
            if let readError { fail?(readError) } else { finish?() }
        }
    }

    func stop() { stopped = true; task?.cancel() }

    private static func orientation(for t: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (t.a, t.b, t.c, t.d) {
        case (0, 1, -1, 0): return .right   // portrait iPhone recording
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        default: return .up
        }
    }
}
