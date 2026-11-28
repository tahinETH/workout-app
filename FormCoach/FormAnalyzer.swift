import Foundation

/// Turns a stream of poses into metrics, live flags and completed reps.
final class FormAnalyzer {
    struct Output {
        var pose: Pose?
        var metrics: FrameMetrics?
        var view: CameraView
        var progress: Double
        var flags = Exercise.LiveFlags()
        var completedRep: RepResult?
        var trackingValid = false
    }

    let exercise: Exercise
    private(set) var view: CameraView = .side
    private var prevPose: Pose?
    private var viewVotes: [CameraView] = []
    private var standing = 0.0
    private var repCount = 0
    private var restSince: Double?        // continuous time at rest; reps only start once "armed"
    private var armed = false
    private var lastUpright: Double?      // last moment fully at rest; reps are timed from here
    private var restBuffer: [Sample] = [] // last ~1 s at rest, used for lockout / full-hang checks
    private var current: (start: Double, rest: [Sample], samples: [Sample])?
    private var lastFrameTime: Double?

    init(exercise: Exercise) { self.exercise = exercise }

    /// Discard an incomplete movement. Keep the count of completed reps.
    func resetTracking() {
        prevPose = nil
        standing = 0
        restSince = nil
        armed = false
        lastUpright = nil
        restBuffer = []
        current = nil
        lastFrameTime = nil
    }

    func process(_ frame: Frame, counting: Bool = true) -> Output {
        if let lastFrameTime, frame.time - lastFrameTime > 0.5 || frame.time <= lastFrameTime {
            resetTracking()
        }
        lastFrameTime = frame.time
        guard let raw = frame.pose else {
            resetTracking()
            return Output(view: view, progress: 0)
        }
        let pose = raw.smoothed(from: prevPose)
        prevPose = pose
        updateView(pose)

        let m = Measure.frame(pose, view: view)
        guard let progress = exercise.progress(m, standing: &standing), progress.isFinite else {
            resetTracking()
            return Output(pose: pose, metrics: m, view: view, progress: 0)
        }

        var out = Output(pose: pose, metrics: m, view: view, progress: progress,
                         flags: exercise.liveFlags(m, progress: progress))
        out.trackingValid = true
        if counting { out.completedRep = trackRep(Sample(time: frame.time, progress: progress, m: m)) }
        return out
    }

    /// Front vs side from how wide the shoulders look relative to trunk length, majority over ~1.5 s.
    private func updateView(_ p: Pose) {
        guard let ls = p[.leftShoulder], let rs = p[.rightShoulder] else { return }
        let hipMid: CGPoint? = {
            if let l = p[.leftHip], let r = p[.rightHip] { return Geo.mid(l, r) }
            return p[.leftHip] ?? p[.rightHip] ?? p[.root]
        }()
        guard let hipMid else { return }
        let trunk = Geo.dist(Geo.mid(ls, rs), hipMid)
        guard trunk > 1 else { return }
        viewVotes.append(Geo.dist(ls, rs) / trunk > 0.45 ? .front : .side)
        if viewVotes.count > 45 { viewVotes.removeFirst() }
        let fronts = viewVotes.filter { $0 == .front }.count
        view = fronts * 2 > viewVotes.count ? .front : .side
    }

    private func trackRep(_ s: Sample) -> RepResult? {
        let ex = exercise
        guard var rep = current else {
            // At rest (or getting into position).
            if s.progress < ex.startAt {
                restSince = restSince ?? s.time
                if s.time - restSince! >= 0.3 { armed = true }
                restBuffer.append(s)
                restBuffer.removeAll { s.time - $0.time > 1.0 }
            } else {
                restSince = nil
            }
            if s.progress < ex.startAt / 2 { lastUpright = s.time }
            if armed && s.progress > ex.startAt {
                let start = lastUpright.map { s.time - $0 < 2 ? $0 : s.time } ?? s.time
                current = (start, restBuffer, [s])
                restBuffer = []
            }
            return nil
        }

        rep.samples.append(s)
        current = rep
        if s.time - rep.start > 20 { current = nil; armed = false; return nil }   // stalled or walked off
        guard s.progress < ex.startAt else { return nil }

        // Back at rest.
        current = nil
        restSince = s.time
        guard let deepest = rep.samples.max(by: { $0.progress < $1.progress }),
              deepest.progress >= ex.peakAt, s.time - rep.start >= 0.4 else { return nil }

        repCount += 1
        let sideVotes = rep.samples.filter { $0.m.view == .side }.count
        let repView: CameraView = sideVotes * 2 >= rep.samples.count ? .side : .front
        return RepResult(number: repCount,
                         descent: deepest.time - rep.start,
                         ascent: s.time - deepest.time,
                         view: repView,
                         checks: ex.evaluate(rep: rep.samples, rest: rep.rest, view: repView))
    }
}
