import Foundation

// All thresholds are first guesses from common coaching cues. Tune them on real sets.

private enum R {
    // Shared front-view checks
    static let shift = Rule(name: "Centered", view: .front, phase: .peak, metric: \.shift, agg: .maxAbs, atMost: 0.12,
                            show: Fmt.sidedPct, cue: { "You're shifting to your \(Fmt.side($0)). Keep your weight centered." },
                            segs: [.across(.hip)])
    static let tilt = Rule(name: "Shoulders level", view: .front, phase: .rep, metric: \.tilt, agg: .maxAbs, atMost: 6,
                           show: Fmt.sidedDeg, cue: { "Your \(Fmt.side($0)) shoulder is dropping. Stay level." },
                           segs: [.across(.shoulder)])
    static let kneesOut = Rule(name: "Knees out", view: .front, phase: .peak, metric: \.kneeRatio, agg: .min, atLeast: 0.85,
                               show: Fmt.ratio, cue: { _ in "Knees are caving in. Push them out over your toes." },
                               segs: [.both(.hip, .knee)])
    static func evenArms(_ verb: String) -> Rule {
        Rule(name: "Arms even", view: .front, phase: .rep, metric: \.elbowDiff, agg: .maxAbs, atMost: 18,
             show: Fmt.sidedDeg, cue: { _ in "\(verb) evenly with both arms." }, segs: [.both(.elbow, .wrist)])
    }
    static let neck = Rule(name: "Neck neutral", view: .side, phase: .rep, metric: \.head, agg: .max, atMost: 30,
                           show: Fmt.deg, cue: { _ in "Keep your neck neutral, in line with your back." },
                           segs: [.near(.shoulder, .ear)])
    static func still(_ cue: String, max: Double = 10) -> Rule {
        Rule(name: "Torso still", view: nil, phase: .rep, metric: \.torso, agg: .range, atMost: max,
             show: Fmt.deg, cue: { _ in cue })
    }
}

extension Exercise {
    static let all: [Exercise] = [squat, rdl, deadlift, lunge, hipThrust,
                                  bench, pushUp, dip, overheadPress,
                                  pullUp, latPulldown, row,
                                  curl, lateralRaise, pushdown]

    // MARK: Legs & hinge

    static let squat = Exercise(
        id: "squat", title: "Squat", group: "Legs",
        setupTip: "Side view checks depth and chest angle. Front view checks knees caving in and left/right shift.",
        signal: .drop(\.hipHeight), startAt: 0.08, peakAt: 0.25, target: 0.4,
        rules: [
            Rule(name: "Depth", view: .side, phase: .peak, metric: \.knee, agg: .min, atMost: 100,
                 show: Fmt.deg, cue: { _ in "Go a bit deeper. Hips down to knee height." }),
            Rule(name: "Chest up", view: .side, phase: .peak, metric: \.torso, agg: .max, atMost: 55,
                 show: Fmt.deg, cue: { _ in "Keep your chest up." }, segs: [.near(.hip, .shoulder)]),
            R.kneesOut, R.shift, R.tilt,
        ],
        sideLabels: [AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder), AngleLabel(name: "Hip", metric: \.hip, at: .hip),
                     AngleLabel(name: "Knee", metric: \.knee, at: .knee), AngleLabel(name: "Shin", metric: \.shin, at: .knee, to: .ankle)],
        frontLabels: [AngleLabel(name: "Shift", metric: \.shift, at: .hip, format: Fmt.sidedPct),
                      AngleLabel(name: "Knees", metric: \.kneeRatio, at: .knee, format: Fmt.ratio)])

    static let rdl = Exercise(
        id: "rdl", title: "Romanian Deadlift", group: "Legs",
        setupTip: "Side view is best: hip hinge, knee bend, back and neck, weight path. Front view checks left/right balance.",
        signal: .drop(\.shoulderHeight), startAt: 0.06, peakAt: 0.15, target: 0.25,
        rules: [
            Rule(name: "Soft knees", view: .side, phase: .peak, metric: \.knee, agg: .min, atLeast: 125,
                 show: Fmt.deg, cue: { _ in "Too much knee bend, that's a squat. Hips back, knees soft." },
                 segs: [.near(.hip, .knee), .near(.knee, .ankle)]),
            Rule(name: "Weight close", view: .side, phase: .rep, metric: \.handDrift, agg: .max, atMost: 0.22,
                 show: Fmt.pct, cue: { _ in "Keep the weight close, drag it down your legs." }, segs: [.hand]),
            Rule(name: "Hinge depth", view: .side, phase: .peak, metric: \.hip, agg: .min, atMost: 110,
                 show: Fmt.deg, cue: { _ in "Push your hips further back." }),
            Rule(name: "Lockout", view: .side, phase: .rest, metric: \.hip, agg: .max, atLeast: 165,
                 show: Fmt.deg, cue: { _ in "Stand all the way up and squeeze your glutes." }),
            Rule(name: "Shins vertical", view: .side, phase: .rep, metric: \.shin, agg: .max, atMost: 12,
                 show: Fmt.deg, cue: { _ in "Keep your shins vertical." }, segs: [.near(.knee, .ankle)]),
            R.neck, R.shift, R.tilt,
        ],
        sideLabels: [AngleLabel(name: "Head", metric: \.head, at: .ear), AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder),
                     AngleLabel(name: "Hip", metric: \.hip, at: .hip), AngleLabel(name: "Knee", metric: \.knee, at: .knee),
                     AngleLabel(name: "Shin", metric: \.shin, at: .knee, to: .ankle)],
        frontLabels: [AngleLabel(name: "Shift", metric: \.shift, at: .hip, format: Fmt.sidedPct)],
        plumbLine: true, handTrail: true)

    static let deadlift = Exercise(
        id: "deadlift", title: "Deadlift", group: "Legs",
        setupTip: "Side view. Checks the bar staying over mid-foot, neck position and full lockout.",
        signal: .drop(\.shoulderHeight), startAt: 0.08, peakAt: 0.25, target: 0.35,
        rules: [
            Rule(name: "Bar close", view: .side, phase: .rep, metric: \.handDrift, agg: .max, atMost: 0.2,
                 show: Fmt.pct, cue: { _ in "Keep the bar against your legs, over mid-foot." }, segs: [.hand]),
            Rule(name: "Lockout", view: .side, phase: .rest, metric: \.hip, agg: .max, atLeast: 165,
                 show: Fmt.deg, cue: { _ in "Finish tall. Hips through, squeeze your glutes." }),
            R.neck, R.shift, R.tilt,
        ],
        sideLabels: [AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder), AngleLabel(name: "Hip", metric: \.hip, at: .hip),
                     AngleLabel(name: "Knee", metric: \.knee, at: .knee)],
        frontLabels: [AngleLabel(name: "Shift", metric: \.shift, at: .hip, format: Fmt.sidedPct)],
        plumbLine: true, handTrail: true)

    static let lunge = Exercise(
        id: "lunge", title: "Lunge / Split Squat", group: "Legs",
        setupTip: "Side view checks depth and staying upright. Front view checks shoulders staying level.",
        signal: .drop(\.hipHeight), startAt: 0.06, peakAt: 0.18, target: 0.3,
        rules: [
            Rule(name: "Depth", view: .side, phase: .peak, metric: \.kneeMin, agg: .min, atMost: 100,
                 show: Fmt.deg, cue: { _ in "Drop lower, back knee toward the floor." }),
            Rule(name: "Upright", view: .side, phase: .peak, metric: \.torso, agg: .max, atMost: 25,
                 show: Fmt.deg, cue: { _ in "Stay tall through your chest." }, segs: [.near(.hip, .shoulder)]),
            R.tilt,
        ],
        sideLabels: [AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder), AngleLabel(name: "Knee", metric: \.kneeMin, at: .knee)])

    static let hipThrust = Exercise(
        id: "hipthrust", title: "Hip Thrust / Glute Bridge", group: "Legs",
        setupTip: "Side view, whole body in frame. Checks full hip extension and shin angle at the top.",
        signal: .angle(\.hip, rest: 105, work: 172), startAt: 0.2, peakAt: 0.5, target: 1,
        rules: [
            Rule(name: "Full extension", view: .side, phase: .peak, metric: \.hip, agg: .max, atLeast: 165,
                 show: Fmt.deg, cue: { _ in "Drive your hips all the way up and squeeze at the top." }),
            Rule(name: "Shins vertical", view: .side, phase: .peak, metric: \.shin, agg: .min, atMost: 18,
                 show: Fmt.deg, cue: { _ in "Adjust your feet so your shins are vertical at the top." },
                 segs: [.near(.knee, .ankle)]),
        ],
        sideLabels: [AngleLabel(name: "Hip", metric: \.hip, at: .hip), AngleLabel(name: "Shin", metric: \.shin, at: .knee, to: .ankle)])

    // MARK: Push

    static let bench = Exercise(
        id: "bench", title: "Bench Press", group: "Push",
        setupTip: "Side view at bench height, whole upper body in frame. Lying poses track less reliably — keep the camera level.",
        signal: .angle(\.elbow, rest: 165, work: 85), startAt: 0.2, peakAt: 0.45, target: 1,
        rules: [
            Rule(name: "Depth", view: .side, phase: .peak, metric: \.elbow, agg: .min, atMost: 95,
                 show: Fmt.deg, cue: { _ in "Bring the bar all the way down to your chest." }),
            Rule(name: "Wrists over elbows", view: .side, phase: .peak, metric: \.forearm, agg: .max, atMost: 20,
                 show: Fmt.deg, cue: { _ in "Stack your wrists over your elbows at the bottom." },
                 segs: [.near(.elbow, .wrist)]),
            Rule(name: "Lockout", view: nil, phase: .rest, metric: \.elbow, agg: .max, atLeast: 158,
                 show: Fmt.deg, cue: { _ in "Lock out fully at the top." }),
            R.evenArms("Press"),
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Forearm", metric: \.forearm, at: .elbow, to: .wrist)],
        frontLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow)],
        handTrail: true)

    static let pushUp = Exercise(
        id: "pushup", title: "Push-up", group: "Push",
        setupTip: "Side view, head to feet in frame. Checks depth, lockout and a straight body line.",
        signal: .angle(\.elbow, rest: 165, work: 90), startAt: 0.2, peakAt: 0.45, target: 1,
        rules: [
            Rule(name: "Body line", view: .side, phase: .rep, metric: \.bodyLine, agg: .maxAbs, atMost: 0.07,
                 show: { $0 > 0 ? "sag \(Fmt.pct(abs($0)))" : "pike \(Fmt.pct(abs($0)))" },
                 cue: { $0 > 0 ? "Hips are sagging. Brace your core and squeeze your glutes." : "Hips are too high. Make a straight line." },
                 segs: [.near(.hip, .shoulder), .near(.hip, .knee)]),
            Rule(name: "Depth", view: .side, phase: .peak, metric: \.elbow, agg: .min, atMost: 100,
                 show: Fmt.deg, cue: { _ in "Go lower, chest close to the floor." }),
            Rule(name: "Lockout", view: .side, phase: .rest, metric: \.elbow, agg: .max, atLeast: 158,
                 show: Fmt.deg, cue: { _ in "Push all the way up." }),
            R.neck,
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Hip", metric: \.hip, at: .hip)])

    static let dip = Exercise(
        id: "dip", title: "Dip", group: "Push",
        setupTip: "Side view, whole body in frame. Checks depth and full lockout.",
        signal: .angle(\.elbow, rest: 165, work: 90), startAt: 0.2, peakAt: 0.45, target: 1,
        rules: [
            Rule(name: "Depth", view: .side, phase: .peak, metric: \.elbow, agg: .min, atMost: 95,
                 show: Fmt.deg, cue: { _ in "Go deeper, upper arms to parallel." }),
            Rule(name: "Lockout", view: nil, phase: .rest, metric: \.elbow, agg: .max, atLeast: 158,
                 show: Fmt.deg, cue: { _ in "Lock your arms out at the top." }),
            R.evenArms("Push"), R.tilt,
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder)],
        frontLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow)])

    static let overheadPress = Exercise(
        id: "ohp", title: "Overhead Press", group: "Push",
        setupTip: "Side view checks lockout, bar path and leaning back. Front view checks both arms pressing evenly.",
        signal: .angle(\.wristLift, rest: 0.3, work: 1.7), startAt: 0.2, peakAt: 0.5, target: 1,
        rules: [
            Rule(name: "Lockout", view: nil, phase: .peak, metric: \.elbow, agg: .max, atLeast: 158,
                 show: Fmt.deg, cue: { _ in "Press to a full lockout overhead." }),
            Rule(name: "Over shoulders", view: .side, phase: .peak, metric: \.wristOverShoulder, agg: .min, atMost: 0.4,
                 show: Fmt.ratio, cue: { _ in "Finish with the weight over your shoulders. Head through." }, segs: [.hand]),
            Rule(name: "No lean back", view: .side, phase: .rep, metric: \.torso, agg: .max, atMost: 15,
                 show: Fmt.deg, cue: { _ in "Don't lean back. Squeeze your glutes and brace." }, segs: [.near(.hip, .shoulder)]),
            R.evenArms("Press"), R.tilt,
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder)],
        frontLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow)],
        handTrail: true)

    // MARK: Pull

    static let pullUp = Exercise(
        id: "pullup", title: "Pull-up / Chin-up", group: "Pull",
        setupTip: "Front, back or side view with the bar and your feet in frame. Checks full hang, chin over bar and kipping.",
        signal: .angle(\.elbow, rest: 165, work: 70), startAt: 0.2, peakAt: 0.45, target: 1,
        rules: [
            Rule(name: "Chin over bar", view: nil, phase: .peak, metric: \.chinClear, agg: .max, atLeast: 0,
                 show: { $0 >= 0 ? "yes" : "short" }, cue: { _ in "Get your chin over the bar." }, segs: [.hand]),
            Rule(name: "Full hang", view: nil, phase: .rest, metric: \.elbow, agg: .max, atLeast: 155,
                 show: Fmt.deg, cue: { _ in "Start each rep from a full hang." }),
            Rule(name: "No kipping", view: .side, phase: .rep, metric: \.hip, agg: .min, atLeast: 140,
                 show: Fmt.deg, cue: { _ in "Don't kip. Keep your body still." }, segs: [.near(.hip, .knee)]),
            R.evenArms("Pull"),
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Hip", metric: \.hip, at: .hip)],
        frontLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow)])

    static let latPulldown = Exercise(
        id: "pulldown", title: "Lat Pulldown", group: "Pull",
        setupTip: "Side or front view, seated, arms and head in frame. Checks range and swinging back.",
        signal: .angle(\.elbow, rest: 165, work: 75), startAt: 0.2, peakAt: 0.45, target: 1,
        rules: [
            Rule(name: "To upper chest", view: nil, phase: .peak, metric: \.chinClear, agg: .max, atLeast: 0.25,
                 show: { $0 >= 0.25 ? "yes" : "short" }, cue: { _ in "Pull the bar down to your upper chest." }, segs: [.hand]),
            Rule(name: "Full stretch", view: nil, phase: .rest, metric: \.elbow, agg: .max, atLeast: 155,
                 show: Fmt.deg, cue: { _ in "Let your arms go all the way up between reps." }),
            Rule(name: "No swinging", view: .side, phase: .rep, metric: \.torso, agg: .max, atMost: 30,
                 show: Fmt.deg, cue: { _ in "Don't swing back. Stay tall and pull with your back." }, segs: [.near(.hip, .shoulder)]),
            R.evenArms("Pull"),
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder)],
        frontLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow)])

    static let row = Exercise(
        id: "row", title: "Barbell / Dumbbell Row", group: "Pull",
        setupTip: "Side view. Checks hinge angle, range and keeping the torso still.",
        signal: .angle(\.elbow, rest: 165, work: 85), startAt: 0.2, peakAt: 0.45, target: 1,
        rules: [
            R.still("Keep your torso still. Don't heave the weight up.", max: 15),
            Rule(name: "Row height", view: .side, phase: .peak, metric: \.elbow, agg: .min, atMost: 95,
                 show: Fmt.deg, cue: { _ in "Row higher, elbows past your torso." }),
            Rule(name: "Hinged over", view: .side, phase: .rep, metric: \.torso, agg: .min, atLeast: 25,
                 show: Fmt.deg, cue: { _ in "Hinge over more, chest toward the floor." }, segs: [.near(.hip, .shoulder)]),
            R.neck,
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Torso", metric: \.torso, at: .hip, to: .shoulder)],
        handTrail: true)

    // MARK: Arms & shoulders

    static let curl = Exercise(
        id: "curl", title: "Biceps Curl", group: "Arms & shoulders",
        setupTip: "Side view checks elbows staying pinned and swinging. Works for both-arm or alternating curls.",
        signal: .angle(\.elbowMin, rest: 160, work: 50), startAt: 0.2, peakAt: 0.45, target: 1,
        rules: [
            Rule(name: "Elbows pinned", view: .side, phase: .rep, metric: \.shoulderAngle, agg: .max, atMost: 25,
                 show: Fmt.deg, cue: { _ in "Keep your elbows pinned at your sides." }, segs: [.near(.shoulder, .elbow)]),
            R.still("Don't swing your body. Lighter weight if needed."),
            Rule(name: "Full curl", view: nil, phase: .peak, metric: \.elbowMin, agg: .min, atMost: 60,
                 show: Fmt.deg, cue: { _ in "Curl all the way up." }),
            Rule(name: "Full extension", view: nil, phase: .rest, metric: \.elbowMin, agg: .max, atLeast: 150,
                 show: Fmt.deg, cue: { _ in "Straighten your arms at the bottom." }),
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbowMin, at: .elbow), AngleLabel(name: "Upper arm", metric: \.shoulderAngle, at: .shoulder)],
        frontLabels: [AngleLabel(name: "Elbow", metric: \.elbowMin, at: .elbow)])

    static let lateralRaise = Exercise(
        id: "lateral", title: "Lateral Raise", group: "Arms & shoulders",
        setupTip: "Front view. Checks height, both arms even, arm bend and swinging.",
        signal: .angle(\.shoulderAngle, rest: 15, work: 85), startAt: 0.2, peakAt: 0.5, target: 1,
        rules: [
            R.still("Don't swing. Lift with your shoulders, not momentum."),
            Rule(name: "To shoulder height", view: nil, phase: .peak, metric: \.shoulderAngle, agg: .max, atLeast: 75,
                 show: Fmt.deg, cue: { _ in "Raise to shoulder height." }),
            Rule(name: "Not too high", view: nil, phase: .peak, metric: \.shoulderAngle, agg: .max, atMost: 105,
                 show: Fmt.deg, cue: { _ in "Stop at shoulder height." }, segs: [.both(.shoulder, .elbow)]),
            Rule(name: "Arms even", view: .front, phase: .peak, metric: \.shoulderDiff, agg: .maxAbs, atMost: 15,
                 show: Fmt.sidedDeg, cue: { _ in "Raise both arms evenly." }, segs: [.both(.shoulder, .elbow)]),
            Rule(name: "Long arms", view: nil, phase: .rep, metric: \.elbow, agg: .min, atLeast: 135,
                 show: Fmt.deg, cue: { _ in "Keep your arms long, just a slight bend." }, segs: [.both(.elbow, .wrist)]),
        ],
        sideLabels: [AngleLabel(name: "Arm", metric: \.shoulderAngle, at: .shoulder)],
        frontLabels: [AngleLabel(name: "Arm", metric: \.shoulderAngle, at: .shoulder),
                      AngleLabel(name: "Even", metric: \.shoulderDiff, at: .elbow, format: Fmt.sidedDeg)])

    static let pushdown = Exercise(
        id: "pushdown", title: "Triceps Pushdown / Extension", group: "Arms & shoulders",
        setupTip: "Side view. Checks full lockout, elbows pinned and leaning into it.",
        signal: .angle(\.elbow, rest: 90, work: 165), startAt: 0.2, peakAt: 0.5, target: 1,
        rules: [
            Rule(name: "Elbows pinned", view: .side, phase: .rep, metric: \.shoulderAngle, agg: .max, atMost: 25,
                 show: Fmt.deg, cue: { _ in "Keep your elbows pinned to your sides." }, segs: [.near(.shoulder, .elbow)]),
            Rule(name: "Lockout", view: nil, phase: .peak, metric: \.elbow, agg: .max, atLeast: 160,
                 show: Fmt.deg, cue: { _ in "Fully straighten your arms at the bottom." }),
            R.still("Stay still. Don't lean into the weight."),
        ],
        sideLabels: [AngleLabel(name: "Elbow", metric: \.elbow, at: .elbow), AngleLabel(name: "Upper arm", metric: \.shoulderAngle, at: .shoulder)])
}
