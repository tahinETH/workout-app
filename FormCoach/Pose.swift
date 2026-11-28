import CoreImage
import Vision

// MARK: - Joints

enum BodySide { case left, right }

enum Part { case ear, shoulder, elbow, wrist, hip, knee, ankle }

enum Joint: CaseIterable, Hashable {
    case nose, leftEar, rightEar, neck, root
    case leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist
    case leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle

    static func of(_ part: Part, _ side: BodySide) -> Joint {
        let l = side == .left
        switch part {
        case .ear: return l ? .leftEar : .rightEar
        case .shoulder: return l ? .leftShoulder : .rightShoulder
        case .elbow: return l ? .leftElbow : .rightElbow
        case .wrist: return l ? .leftWrist : .rightWrist
        case .hip: return l ? .leftHip : .rightHip
        case .knee: return l ? .leftKnee : .rightKnee
        case .ankle: return l ? .leftAnkle : .rightAnkle
        }
    }

    var visionName: VNHumanBodyPoseObservation.JointName {
        switch self {
        case .nose: return .nose
        case .leftEar: return .leftEar
        case .rightEar: return .rightEar
        case .neck: return .neck
        case .root: return .root
        case .leftShoulder: return .leftShoulder
        case .rightShoulder: return .rightShoulder
        case .leftElbow: return .leftElbow
        case .rightElbow: return .rightElbow
        case .leftWrist: return .leftWrist
        case .rightWrist: return .rightWrist
        case .leftHip: return .leftHip
        case .rightHip: return .rightHip
        case .leftKnee: return .leftKnee
        case .rightKnee: return .rightKnee
        case .leftAnkle: return .leftAnkle
        case .rightAnkle: return .rightAnkle
        }
    }
}

// MARK: - Pose

/// Joint positions in pixels of the upright image, origin top-left (y grows downward).
/// Left/right are the person's anatomical sides, as Vision labels them.
struct Pose {
    var points: [Joint: CGPoint]
    var confidence: [Joint: Float]
    let size: CGSize

    subscript(_ j: Joint) -> CGPoint? { points[j] }
    func at(_ part: Part, _ side: BodySide) -> CGPoint? { points[.of(part, side)] }

    init?(observation: VNHumanBodyPoseObservation, size: CGSize, minConfidence: Float = 0.3) {
        guard let all = try? observation.recognizedPoints(.all) else { return nil }
        var pts = [Joint: CGPoint](), conf = [Joint: Float]()
        for j in Joint.allCases {
            guard let p = all[j.visionName], p.confidence >= minConfidence else { continue }
            pts[j] = CGPoint(x: p.location.x * size.width, y: (1 - p.location.y) * size.height)
            conf[j] = p.confidence
        }
        guard pts.count >= 6 else { return nil }
        points = pts
        confidence = conf
        self.size = size
    }

    /// Exponential smoothing against the previous frame to kill keypoint jitter.
    func smoothed(from prev: Pose?, alpha: CGFloat = 0.5) -> Pose {
        guard let prev, prev.size == size else { return self }
        var out = self
        for (j, p) in points {
            if let q = prev.points[j] {
                out.points[j] = CGPoint(x: q.x + alpha * (p.x - q.x), y: q.y + alpha * (p.y - q.y))
            }
        }
        return out
    }
}

// MARK: - Frame processing (shared by camera and video file)

struct Frame {
    let image: CGImage
    let imageSize: CGSize   // pose coordinate space (upright, full resolution)
    let pose: Pose?
    let time: Double        // seconds (media timestamp)
    var poseUnavailable = false   // Vision failed to run at all (e.g. the iOS Simulator)
}

final class FrameProcessor {
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private let request = VNDetectHumanBodyPoseRequest()
    private var loggedError = false

    func process(_ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, time: Double) -> Frame? {
        var image = CIImage(cvPixelBuffer: buffer).oriented(orientation)
        image = image.transformed(by: .init(translationX: -image.extent.minX, y: -image.extent.minY))
        let size = image.extent.size

        var pose: Pose?
        var failed = false
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation)
        do {
            try handler.perform([request])
            if let best = request.results?.max(by: { $0.confidence < $1.confidence }) {
                pose = Pose(observation: best, size: size)
            }
        } catch {
            failed = true
            #if DEBUG
            if !loggedError { NSLog("FormCoach pose error: \(error)"); loggedError = true }
            #endif
        }

        // Display copy is downscaled; overlay maps from imageSize so the aspect stays identical.
        let scale = min(1, 1280 / max(size.width, size.height))
        if scale < 1 { image = image.transformed(by: .init(scaleX: scale, y: scale)) }
        guard let cg = ci.createCGImage(image, from: image.extent) else { return nil }
        return Frame(image: cg, imageSize: size, pose: pose, time: time, poseUnavailable: failed)
    }
}
