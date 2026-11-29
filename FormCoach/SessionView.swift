import SwiftUI

private let good = Color(red: 0.25, green: 0.85, blue: 0.45)
private let bad = Color(red: 1.0, green: 0.32, blue: 0.27)
private let neutral = Color.white.opacity(0.55)

struct SessionView: View {
    @State private var model: SessionModel
    @State private var showSummary = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(config: SessionConfig) { _model = State(initialValue: SessionModel(config: config)) }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topBar
                if let err = model.errorMessage {
                    ScrollView {
                        VStack(spacing: 16) {
                            Image(systemName: "camera.badge.ellipsis").font(.largeTitle)
                            Text(err).multilineTextAlignment(.center)
                            if model.cameraPermissionDenied {
                                Button("Open Settings") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                                }.buttonStyle(.borderedProminent)
                            }
                            Button { endOrClose() } label: {
                                SessionActionLabel(title: model.reps.isEmpty ? "Back to exercises" : "Review set", symbol: "arrow.left", primary: false)
                            }
                            .buttonStyle(ActionPressStyle())
                        }
                        .padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, 20).padding(.top, 20)
                    }
                } else {
                    Spacer()
                    if model.frame != nil && !model.personVisible {
                        pill("Step into frame — head to feet visible", color: .orange)
                    }
                    Spacer()
                    bottomPanel
                }
            }

            if model.errorMessage == nil, model.output?.trackingValid == true {
                HStack {
                    Spacer()
                    RangeBar(progress: model.output?.progress ?? 0, target: model.exercise.target)
                        .padding(.trailing, 10)
                }
                .allowsHitTesting(false)
            }
        }
        .background {
            // Video fills the whole screen; controls stay inside the safe area.
            ZStack { Color.black; StageView(model: model) }.ignoresSafeArea()
        }
        .task { await model.start() }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, !showSummary {
                endOrClose()
            }
        }
        .onChange(of: model.finished) { _, done in if done { showSummary = true } }
        .sheet(isPresented: $showSummary, onDismiss: { dismiss() }) {
            SummaryView(model: model)
        }
    }

    private func endOrClose() {
        if !model.reps.isEmpty || (model.errorMessage == nil && (model.counting || model.isVideo)) {
            model.finish()
        } else {
            model.stop()
            dismiss()
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                endOrClose()
            } label: {
                Image(systemName: "xmark").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                    .background(.black.opacity(0.5), in: .circle)
            }
            .accessibilityLabel(model.counting || model.isVideo ? "End set" : "Close camera")
            VStack(alignment: .leading, spacing: 2) {
                Text(model.exercise.title).font(.headline.weight(.heavy)).lineLimit(2)
                Text(model.errorMessage != nil ? "Session unavailable" : (model.output?.pose == nil ? "Looking for you…" : (model.output?.view.rawValue ?? "")))
                    .font(.caption).foregroundStyle(.white.opacity(0.65))
            }
            Spacer()
            Button { model.muted.toggle() } label: {
                Image(systemName: model.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                    .background(.black.opacity(0.5), in: .circle)
            }
            .accessibilityLabel(model.muted ? "Enable voice" : "Mute voice")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.top, 8)
    }

    @ViewBuilder private var bottomPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.isVideo && !model.counting {
                if let seconds = model.countdown {
                    Text("Start in \(seconds)").font(.largeTitle.bold().monospacedDigit())
                    Text("Move to the start position.").font(.subheadline)
                    Button("Cancel countdown") { model.cancelCountdown() }.buttonStyle(.bordered)
                } else {
                    Button { model.beginCountdown() } label: {
                        SessionActionLabel(title: "Start set · 10 seconds", symbol: "timer", primary: true)
                            .environment(\.colorScheme, .dark)
                    }
                    .buttonStyle(ActionPressStyle())
                    .disabled(model.frame == nil || model.errorMessage != nil)
                }
            }
            if let rep = model.reps.last {
                HStack(alignment: .firstTextBaseline) {
                    Text("Rep \(rep.number)").font(.title2.weight(.bold).monospacedDigit())
                    Spacer()
                    Text("peak \(rep.descent, specifier: "%.1f")s · return \(rep.ascent, specifier: "%.1f")s")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.white.opacity(0.65))
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), alignment: .leading)], spacing: 8) {
                    ForEach(rep.checks) { c in
                        HStack(spacing: 6) {
                            Circle().fill(c.ok ? good : bad).frame(width: 10, height: 10)
                            Text("\(c.name): ").font(.footnote.weight(.semibold)) +
                                Text(c.value).font(.footnote.monospacedDigit())
                        }
                    }
                }
            } else {
                Text(model.isVideo ? "Analyzing video…" : (model.counting ? "Set in progress" : "Set up the camera")).font(.headline)
                Text(model.exercise.setupTip).font(.footnote).foregroundStyle(.white.opacity(0.65))
            }
            if model.counting || model.isVideo {
                Button { model.finish() } label: {
                    SessionActionLabel(title: "Finish set", symbol: "stop.fill", primary: false)
                        .environment(\.colorScheme, .dark)
                }
                .buttonStyle(ActionPressStyle())
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.72), in: .rect(cornerRadius: 16))
        .padding(.horizontal, 12).padding(.bottom, 8)
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(color.opacity(0.85), in: .capsule)
            .padding(.horizontal, 24)
            .multilineTextAlignment(.center)
    }
}

// MARK: - Video + skeleton overlay

struct StageView: View {
    let model: SessionModel

    var body: some View {
        Canvas { ctx, size in
            guard let frame = model.frame else { return }
            let isz = frame.imageSize
            let scale = min(size.width / isz.width, size.height / isz.height)
            let rect = CGRect(x: (size.width - isz.width * scale) / 2, y: (size.height - isz.height * scale) / 2,
                              width: isz.width * scale, height: isz.height * scale)
            let mirrored = model.mirrored

            var imageCtx = ctx
            if mirrored { imageCtx.translateBy(x: rect.midX * 2, y: 0); imageCtx.scaleBy(x: -1, y: 1) }
            imageCtx.draw(Image(decorative: frame.image, scale: 1), in: rect)

            guard let out = model.output, let pose = out.pose, let m = out.metrics else { return }
            let map = { (p: CGPoint) in
                CGPoint(x: rect.minX + (mirrored ? isz.width - p.x : p.x) * scale, y: rect.minY + p.y * scale)
            }
            let isBad = { (a: Joint, b: Joint) in out.flags.bad.contains(Segment(a, b)) || out.flags.bad.contains(Segment(b, a)) }

            func line(_ a: Joint, _ b: Joint, color: Color? = nil, width: CGFloat = 5) {
                guard let p = pose[a], let q = pose[b] else { return }
                var path = Path(); path.move(to: map(p)); path.addLine(to: map(q))
                ctx.stroke(path, with: .color(color ?? (isBad(a, b) ? bad : good)),
                           style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            func dot(_ j: Joint, radius: CGFloat = 6, fill: Color = .white) {
                guard let p = pose[j] else { return }
                let c = map(p)
                let r = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
                ctx.fill(Path(ellipseIn: r), with: .color(fill))
                ctx.stroke(Path(ellipseIn: r), with: .color(.black.opacity(0.6)), lineWidth: 1.5)
            }
            func label(_ text: String, at point: CGPoint?, ok: Bool) {
                guard let point else { return }
                let p = map(point)
                let t = ctx.resolve(Text(text).font(.system(size: 14, weight: .bold)).foregroundColor(ok ? good : bad))
                let ts = t.measure(in: CGSize(width: 300, height: 40))
                let x = p.x < rect.midX ? p.x + 14 : p.x - ts.width - 22
                let box = CGRect(x: x, y: p.y - ts.height / 2 - 4, width: ts.width + 12, height: ts.height + 8)
                ctx.fill(Path(roundedRect: box, cornerRadius: 6), with: .color(.black.opacity(0.65)))
                ctx.draw(t, at: CGPoint(x: box.midX, y: box.midY))
            }
            let ex = model.exercise
            func show(_ l: AngleLabel) {
                guard let v = m[keyPath: l.metric] else { return }
                let anchor: CGPoint?
                if m.view == .side {
                    let a = pose.at(l.at, m.side)
                    if let to = l.to, let a, let b = pose.at(to, m.side) { anchor = Geo.mid(a, b) } else { anchor = a }
                } else if let a = pose.at(l.at, .left), let b = pose.at(l.at, .right) {
                    anchor = Geo.mid(a, b)
                } else {
                    anchor = pose.at(l.at, .left) ?? pose.at(l.at, .right)
                }
                label("\(l.name) \(l.format(v))", at: anchor, ok: !out.flags.badMetrics.contains(l.metric))
            }

            if m.view == .side {
                let s = m.side
                let ear = Joint.of(.ear, s), sh = Joint.of(.shoulder, s), el = Joint.of(.elbow, s)
                let wr = Joint.of(.wrist, s), hip = Joint.of(.hip, s), kn = Joint.of(.knee, s), an = Joint.of(.ankle, s)

                if ex.plumbLine, let a = pose[an] {
                    // Plumb line over the foot: where the weight should travel.
                    let x = map(a).x
                    var plumb = Path(); plumb.move(to: CGPoint(x: x, y: map(a).y)); plumb.addLine(to: CGPoint(x: x, y: rect.minY + rect.height * 0.15))
                    ctx.stroke(plumb, with: .color(good.opacity(0.8)), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                }
                if ex.handTrail, model.wristTrail.count > 1 {
                    var trail = Path(); trail.addLines(model.wristTrail.map(map))
                    ctx.stroke(trail, with: .color((out.flags.handBad ? bad : good).opacity(0.7)), lineWidth: 3)
                }

                line(sh, el, width: 4); line(el, wr, width: 4)
                line(sh, ear); line(hip, sh, width: 6); line(hip, kn); line(kn, an)
                [ear, sh, el, hip, kn, an].forEach { dot($0) }
                dot(wr, radius: 9, fill: out.flags.handBad ? bad : good)
                ex.sideLabels.forEach(show)
            } else {
                for s in [BodySide.left, .right] {
                    line(.of(.shoulder, s), .of(.elbow, s), width: 4); line(.of(.elbow, s), .of(.wrist, s), width: 4)
                    line(.of(.shoulder, s), .of(.hip, s)); line(.of(.hip, s), .of(.knee, s)); line(.of(.knee, s), .of(.ankle, s))
                }
                line(.leftShoulder, .rightShoulder, width: 6); line(.leftHip, .rightHip, width: 6)
                [Joint.nose, .leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftHip, .rightHip,
                 .leftKnee, .rightKnee, .leftAnkle, .rightAnkle].forEach { dot($0) }
                [Joint.leftWrist, .rightWrist].forEach { dot($0, radius: 8, fill: out.flags.handBad ? bad : good) }
                ex.frontLabels.forEach(show)
                if let v = m.tilt, abs(v) > 3 {
                    show(AngleLabel(name: "Shoulders", metric: \.tilt, at: .shoulder, format: { "\(Fmt.sidedDeg($0)) low" }))
                }
            }
        }
    }
}

// MARK: - Range bar

struct RangeBar: View {
    let progress: Double
    let target: Double

    var body: some View {
        let full = target * 1.5
        let frac = min(1, progress / full)
        VStack(spacing: 6) {
            Text("RANGE").font(.caption2.weight(.heavy))
            GeometryReader { g in
                ZStack(alignment: .top) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(progress >= target ? good : .white.opacity(0.8))
                        .frame(height: max(8, g.size.height * frac))
                    Rectangle().fill(.yellow).frame(height: 2)
                        .offset(y: g.size.height * (target / full))
                }
            }
            .frame(width: 14, height: 220)
            .animation(.linear(duration: 0.08), value: frac)
        }
        .foregroundStyle(.white)
        .padding(.vertical, 10).padding(.horizontal, 8)
        .background(.black.opacity(0.5), in: .capsule)
    }
}

// MARK: - Summary

struct SummaryView: View {
    let model: SessionModel
    @State private var reviewAttempt = 0
    @State private var showSettings = false
    @State private var hasAPIKey = !(Keychain.get(Keychain.geminiKey) ?? "").isEmpty
    @Environment(\.dismiss) private var dismiss
    private var exercise: Exercise { model.exercise }
    private var reps: [RepResult] { model.reps }

    var body: some View {
        NavigationStack {
            List {
                if let error = model.errorMessage {
                    Section { Text(error).foregroundStyle(.orange) }
                }
                if reps.isEmpty {
                    ContentUnavailableView("No complete reps", systemImage: "figure.strengthtraining.traditional",
                        description: Text("Keep the required joints in view. Start at rest and complete the movement."))
                } else {
                    RepSections(reps: reps)
                    coachSection
                    if let error = model.saveError {
                        Section {
                            Text(error).foregroundStyle(.red)
                            Button("Save again") { model.saveSession() }
                        }
                    }
                }
            }
            .navigationTitle(exercise.title)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented: $showSettings, onDismiss: {
                hasAPIKey = !(Keychain.get(Keychain.geminiKey) ?? "").isEmpty
            }) { SettingsView() }
            .task(id: reviewAttempt) {
                if hasAPIKey, reviewAttempt > 0 || model.coachingEnabled {
                    switch model.review {
                    case .idle, .failed: await model.requestReview()
                    default: break
                    }
                }
            }
        }
    }

    @ViewBuilder private var coachSection: some View {
        Section("Coach · Gemini") {
            switch model.review {
            case .idle:
                if hasAPIKey {
                    Button("Get coaching feedback") { reviewAttempt += 1 }
                } else {
                    Button("Set up Gemini") { showSettings = true }
                }
            case .loading:
                HStack(spacing: 12) { ProgressView(); Text("Reviewing your set…").foregroundStyle(.secondary) }
            case .failed(let msg):
                Text(msg).foregroundStyle(bad)
                Button("Try again") { reviewAttempt += 1 }
            case .done(let r):
                ReviewDetails(review: r)
            }
        }
    }

}
