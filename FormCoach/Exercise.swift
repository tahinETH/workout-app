import CoreGraphics
import Foundation

enum CameraView: String, Codable { case side = "Side view", front = "Front view" }

struct Segment: Hashable {
    let a: Joint, b: Joint
    init(_ a: Joint, _ b: Joint) { self.a = a; self.b = b }
}

typealias Metric = KeyPath<FrameMetrics, Double?>

/// Everything measured on one frame. Angles in degrees. nil = joints not visible.
/// Side-view values use the side facing the camera; front-view values average both sides.
struct FrameMetrics {
    var view: CameraView = .side
    var side: BodySide = .left
    // legs / trunk
    var hip: Double?            // shoulder–hip–knee, 180 = straight
    var knee: Double?           // hip–knee–ankle, 180 = straight
    var kneeMin: Double?        // most-bent knee of the two (lunges)
    var torso: Double?          // trunk lean from vertical
    var shin: Double?           // shin lean from vertical
    var head: Double?           // neck line vs trunk line, 0 = neutral
    var handDrift: Double?      // wrist horizontal distance from ankle / leg length
    var bodyLine: Double?       // hip off the shoulder–ankle line / body length; + = sagging, − = piking
    // arms
    var elbow: Double?          // shoulder–elbow–wrist, 180 = straight
    var elbowMin: Double?       // most-bent elbow (curls, works for alternating)
    var shoulderAngle: Double?  // hip–shoulder–elbow: arm away from trunk (0 = at side, 90 = horizontal)
    var forearm: Double?        // forearm off vertical, 0–90
    var wristLift: Double?      // wrists above shoulders, in upper-arm lengths
    var chinClear: Double?      // wrists below nose, in upper-arm lengths (≥ 0 = chin at/over the bar)
    var wristOverShoulder: Double? // horizontal wrist–shoulder distance, upper-arm lengths
    // front view
    var shift: Double?          // hip centre vs feet centre, fraction of stance; + = toward their left
    var tilt: Double?           // shoulder line tilt; + = left shoulder lower
    var kneeRatio: Double?      // knee width / ankle width (< 1 = knees caving)
    var elbowDiff: Double?      // left − right elbow angle
    var shoulderDiff: Double?   // left − right arm raise angle
    // rep signals (shin lengths above ankles)
    var hipHeight: Double?
    var shoulderHeight: Double?
}

struct Check: Identifiable, Codable {
    var id: String { name }
    let name: String
    let value: String
    let ok: Bool
    let cue: String?
}

struct RepResult: Identifiable, Codable {
    let number: Int
    let descent: Double     // start → peak of the movement
    let ascent: Double      // peak → back to start
    let view: CameraView
    let checks: [Check]
    var id: Int { number }
    var faults: [Check] { checks.filter { !$0.ok } }
}

struct Sample {
    let time: Double
    let progress: Double
    let m: FrameMetrics
}

// MARK: - Geometry

enum Geo {
    static func angle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Double {
        vectorAngle(CGVector(dx: a.x - b.x, dy: a.y - b.y), CGVector(dx: c.x - b.x, dy: c.y - b.y))
    }
    static func vectorAngle(_ v1: CGVector, _ v2: CGVector) -> Double {
        let m = Double(hypot(v1.dx, v1.dy) * hypot(v2.dx, v2.dy))
        guard m > 0 else { return 0 }
        return acos(max(-1, min(1, Double(v1.dx * v2.dx + v1.dy * v2.dy) / m))) * 180 / .pi
    }
    /// 0 = `upper` straight above `lower`, 90 = horizontal.
    static func fromVertical(_ lower: CGPoint, _ upper: CGPoint) -> Double {
        Double(atan2(abs(upper.x - lower.x), lower.y - upper.y)) * 180 / .pi
    }
    static func dist(_ a: CGPoint, _ b: CGPoint) -> Double { Double(hypot(a.x - b.x, a.y - b.y)) }
    static func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    static func avg(_ xs: [Double?]) -> Double? {
        let v = xs.compactMap { $0 }
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }
}

// MARK: - Per-frame measurement (shared by all exercises)

enum Measure {
    static func frame(_ p: Pose, view: CameraView) -> FrameMetrics {
        var m = FrameMetrics(view: view)
        let score: (BodySide) -> Float = { s in
            [Part.shoulder, .elbow, .wrist, .hip, .knee, .ankle].reduce(0) { $0 + (p.confidence[.of($1, s)] ?? 0) }
        }
        m.side = score(.left) >= score(.right) ? .left : .right
        let sides: [BodySide] = view == .side ? [m.side] : [.left, .right]

        func elbowAngle(_ s: BodySide) -> Double? {
            guard let sh = p.at(.shoulder, s), let el = p.at(.elbow, s), let wr = p.at(.wrist, s) else { return nil }
            return Geo.angle(sh, el, wr)
        }
        func raise(_ s: BodySide) -> Double? {
            guard let hip = p.at(.hip, s), let sh = p.at(.shoulder, s), let el = p.at(.elbow, s) else { return nil }
            return Geo.angle(hip, sh, el)
        }
        func upperArm(_ s: BodySide) -> Double? {
            guard let sh = p.at(.shoulder, s), let el = p.at(.elbow, s) else { return nil }
            let d = Geo.dist(sh, el)
            return d > 1 ? d : nil
        }
        func kneeAngle(_ s: BodySide) -> Double? {
            guard let hip = p.at(.hip, s), let kn = p.at(.knee, s), let an = p.at(.ankle, s) else { return nil }
            return Geo.angle(hip, kn, an)
        }

        // Arms (both views)
        m.elbow = Geo.avg(sides.map(elbowAngle))
        m.elbowMin = [BodySide.left, .right].compactMap(elbowAngle).min()
        m.shoulderAngle = Geo.avg(sides.map(raise))
        m.wristLift = Geo.avg(sides.map { s -> Double? in
            guard let sh = p.at(.shoulder, s), let wr = p.at(.wrist, s), let ua = upperArm(s) else { return nil }
            return Double(sh.y - wr.y) / ua
        })
        let face = p[.nose] ?? {
            if let l = p[.leftEar], let r = p[.rightEar] { return Geo.mid(l, r) }
            return p[.leftEar] ?? p[.rightEar]
        }()
        if let face {
            m.chinClear = Geo.avg([BodySide.left, .right].map { s -> Double? in
                guard let wr = p.at(.wrist, s), let ua = upperArm(s) else { return nil }
                return Double(wr.y - face.y) / ua
            })
        }

        let s = m.side
        if view == .side {
            let sh = p.at(.shoulder, s), hip = p.at(.hip, s), kn = p.at(.knee, s), an = p.at(.ankle, s)
            let el = p.at(.elbow, s), wr = p.at(.wrist, s)
            if let sh, let hip, let kn { m.hip = Geo.angle(sh, hip, kn) }
            m.knee = kneeAngle(s)
            m.kneeMin = [BodySide.left, .right].compactMap(kneeAngle).min()
            if let hip, let sh { m.torso = Geo.fromVertical(hip, sh) }
            if let an, let kn { m.shin = Geo.fromVertical(an, kn) }
            if let hip, let sh, let ear = p.at(.ear, s) {
                m.head = Geo.vectorAngle(CGVector(dx: sh.x - hip.x, dy: sh.y - hip.y),
                                         CGVector(dx: ear.x - sh.x, dy: ear.y - sh.y))
            }
            if let wr, let an, let hip, let kn {
                let leg = Geo.dist(hip, kn) + Geo.dist(kn, an)
                if leg > 1 { m.handDrift = Double(abs(wr.x - an.x)) / leg }
            }
            if let sh, let hip, let an {
                // Signed distance of the hip from the shoulder→ankle line; + = below it (sag).
                let dx = Double(an.x - sh.x), dy = Double(an.y - sh.y)
                let len = hypot(dx, dy)
                if len > 1 {
                    let cross = (dx * Double(hip.y - sh.y) - dy * Double(hip.x - sh.x)) / len
                    m.bodyLine = (dx >= 0 ? cross : -cross) / len
                }
            }
            if let el, let wr { m.forearm = min(Geo.fromVertical(el, wr), Geo.fromVertical(wr, el)) }
            if let sh, let wr, let ua = upperArm(s) { m.wristOverShoulder = Double(abs(wr.x - sh.x)) / ua }
        } else {
            if let la = p[.leftAnkle], let ra = p[.rightAnkle], let lh = p[.leftHip], let rh = p[.rightHip] {
                let ax = Double(la.x - ra.x), ay = Double(la.y - ra.y)
                let w2 = ax * ax + ay * ay
                let hm = Geo.mid(lh, rh), am = Geo.mid(la, ra)
                let dx = Double(hm.x - am.x), dy = Double(hm.y - am.y)
                if w2 > 1 { m.shift = (dx * ax + dy * ay) / w2 }
            }
            if let ls = p[.leftShoulder], let rs = p[.rightShoulder] {
                m.tilt = Double(atan2(ls.y - rs.y, abs(ls.x - rs.x))) * 180 / .pi
                if let lh = p[.leftHip], let rh = p[.rightHip] { m.torso = Geo.fromVertical(Geo.mid(lh, rh), Geo.mid(ls, rs)) }
            }
            if let lk = p[.leftKnee], let rk = p[.rightKnee], let la = p[.leftAnkle], let ra = p[.rightAnkle] {
                let aw = Double(abs(la.x - ra.x))
                if aw > 1 { m.kneeRatio = Double(abs(lk.x - rk.x)) / aw }
            }
            if let l = elbowAngle(.left), let r = elbowAngle(.right) { m.elbowDiff = l - r }
            if let l = raise(.left), let r = raise(.right) { m.shoulderDiff = l - r }
        }

        // Heights in shin lengths, so walking toward/away from the camera doesn't look like a rep.
        // Uses the longer shin: a shin only looks shorter when it tips (e.g. the back leg in a lunge).
        let shinLen = [BodySide.left, .right].compactMap { s -> Double? in
            guard let a = p.at(.ankle, s), let k = p.at(.knee, s) else { return nil }
            return Geo.dist(k, a)
        }.max() ?? 0
        func height(_ part: Part) -> Double? {
            guard shinLen > 1 else { return nil }
            return Geo.avg([BodySide.left, .right].map { side -> Double? in
                guard let a = p.at(.ankle, side), let t = p.at(part, side) else { return nil }
                return Double(a.y - t.y) / shinLen
            })
        }
        m.hipHeight = height(.hip)
        m.shoulderHeight = height(.shoulder)
        return m
    }
}

// MARK: - Rules

/// Which segments turn red when a rule fails. Resolved against the side facing the camera.
enum Seg {
    case near(Part, Part)     // side view: facing side only
    case both(Part, Part)     // left and right
    case across(Part)         // left–right line (shoulders, hips)
    case hand                 // wrist dot / trail
}

struct Rule {
    enum Phase { case rest, peak, rep }       // before the rep / around its deepest point / whole rep
    enum Agg { case min, max, maxAbs, range }

    let name: String
    let view: CameraView?                     // nil = both views
    let phase: Phase
    let metric: Metric
    let agg: Agg
    var atLeast: Double? = nil
    var atMost: Double? = nil
    let show: (Double) -> String
    let cue: (Double) -> String
    var segs: [Seg] = []

    /// "Reach at least this far" rules (depth, lockout, chin over bar). They can only be judged once the
    /// rep is over, so they never colour the live overlay — a clean rep would be red until it got there.
    var isTarget: Bool {
        (agg == .min && atMost != nil && atLeast == nil) || (agg == .max && atLeast != nil && atMost == nil)
    }

    func passes(_ v: Double) -> Bool {
        let x = agg == .maxAbs ? abs(v) : v
        if let lo = atLeast, x < lo { return false }
        if let hi = atMost, x > hi { return false }
        return true
    }

    func aggregate(_ samples: [Sample]) -> Double? {
        let vals = samples.compactMap { $0.m[keyPath: metric] }
        guard let lo = vals.min(), let hi = vals.max() else { return nil }
        switch agg {
        case .min: return lo
        case .max: return hi
        case .maxAbs: return abs(lo) > abs(hi) ? lo : hi
        case .range: return hi - lo
        }
    }
}

// Formatting helpers
enum Fmt {
    static func deg(_ v: Double) -> String { "\(Int(v.rounded()))°" }
    static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    static func side(_ v: Double) -> String { v > 0 ? "left" : "right" }
    static func sidedPct(_ v: Double) -> String { "\(Int((abs(v) * 100).rounded()))% \(side(v))" }
    static func sidedDeg(_ v: Double) -> String { "\(Int(abs(v).rounded()))° \(side(v))" }
    static func ratio(_ v: Double) -> String { String(format: "%.2f×", v) }
}

/// Overlay label: metric shown next to a joint (or between two).
struct AngleLabel {
    let name: String
    let metric: Metric
    let at: Part
    var to: Part? = nil
    var format: (Double) -> String = Fmt.deg
}

// MARK: - Exercise

struct Exercise: Identifiable, Hashable {
    enum Signal {
        case drop(Metric)                           // body height falls (squat-like). Progress = fraction of standing height lost.
        case angle(Metric, rest: Double, work: Double)  // a joint moves from rest to work. Progress 0 → 1.
    }

    let id: String
    let title: String
    let group: String
    let setupTip: String
    let signal: Signal
    let startAt: Double       // progress that starts a rep
    let peakAt: Double        // progress a rep must reach to count
    let target: Double        // "deep enough" marker on the range bar
    let rules: [Rule]
    var sideLabels: [AngleLabel] = []
    var frontLabels: [AngleLabel] = []
    var plumbLine = false     // dashed vertical line over the foot (weight path)
    var handTrail = false     // trail of the wrist (bar path)

    static func == (a: Exercise, b: Exercise) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    func progress(_ m: FrameMetrics, standing: inout Double) -> Double? {
        switch signal {
        case .drop(let k):
            guard let h = m[keyPath: k], h > 0 else { return nil }
            standing = max(h, standing * 0.9993)   // slow decay so it re-calibrates
            return max(0, 1 - h / standing)
        case .angle(let k, let rest, let work):
            guard let v = m[keyPath: k] else { return nil }
            return max(0, (v - rest) / (work - rest))
        }
    }

    // MARK: Live colouring

    struct LiveFlags {
        var bad: Set<Segment> = []
        var badMetrics: Set<Metric> = []
        var handBad = false
    }

    func liveFlags(_ m: FrameMetrics, progress: Double) -> LiveFlags {
        var f = LiveFlags()
        for r in rules where r.agg != .range && r.phase != .rest && !r.isTarget && (r.view == nil || r.view == m.view) {
            if r.phase == .peak && progress < peakAt { continue }
            guard let v = m[keyPath: r.metric], !r.passes(v) else { continue }
            f.badMetrics.insert(r.metric)
            for s in r.segs {
                switch s {
                case .near(let a, let b): f.bad.insert(Segment(.of(a, m.side), .of(b, m.side)))
                case .both(let a, let b): f.bad.formUnion([Segment(.of(a, .left), .of(b, .left)), Segment(.of(a, .right), .of(b, .right))])
                case .across(let p): f.bad.insert(Segment(.of(p, .left), .of(p, .right)))
                case .hand: f.handBad = true
                }
            }
        }
        return f
    }

    // MARK: Rep verdict

    func evaluate(rep samples: [Sample], rest: [Sample], view: CameraView) -> [Check] {
        let peakP = samples.map(\.progress).max() ?? 0
        let peak = samples.filter { $0.progress >= peakP * 0.7 }
        return rules.compactMap { r in
            guard r.view == nil || r.view == view else { return nil }
            let set: [Sample] = switch r.phase { case .rest: rest; case .peak: peak; case .rep: samples }
            guard let v = r.aggregate(set) else { return nil }
            let ok = r.passes(v)
            return Check(name: r.name, value: r.show(v), ok: ok, cue: ok ? nil : r.cue(v))
        }
    }
}
