import SwiftUI

enum FrameSourceKind {
    case camera(front: Bool)
    case video(URL)
}

struct SessionConfig: Identifiable {
    let id = UUID()
    let exercise: Exercise
    let source: FrameSourceKind
}

@Observable @MainActor
final class SessionModel {
    let config: SessionConfig
    var exercise: Exercise { config.exercise }

    // Live state
    private(set) var frame: Frame?
    private(set) var output: FormAnalyzer.Output?
    private(set) var wristTrail: [CGPoint] = []
    private(set) var reps: [RepResult] = []
    private(set) var personVisible = false
    private(set) var finished = false
    private(set) var errorMessage: String?
    private(set) var cameraPermissionDenied = false

    private(set) var counting = false
    private(set) var countdown: Int?
    private(set) var saveError: String?
    private let date = Date()
    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var active = false
    @ObservationIgnored private var started = false

    var muted = false { didSet { speaker.muted = muted; if muted { speaker.stop() } } }
    private var countAloud: Bool { UserDefaults.standard.object(forKey: "countAloud") as? Bool ?? true }
    private var sendImages: Bool { UserDefaults.standard.object(forKey: "sendCoachImages") as? Bool ?? true }
    var coachingEnabled: Bool { UserDefaults.standard.object(forKey: "geminiCoaching") as? Bool ?? true }

    enum ReviewState { case idle, loading, done(GeminiCoach.Review), failed(String) }
    private(set) var review: ReviewState = .idle

    var mirrored: Bool {
        if case .camera(let front) = config.source { return front }
        return false
    }
    var isVideo: Bool {
        if case .video = config.source { return true }
        return false
    }

    @ObservationIgnored private let analyzer: FormAnalyzer
    @ObservationIgnored private let speaker = Speaker()
    @ObservationIgnored private var camera: CameraSource?
    @ObservationIgnored private var video: VideoFileSource?
    @ObservationIgnored private var lastFrameTime: Double?
    @ObservationIgnored private var lastSeen = 0.0
    @ObservationIgnored private var announcedView: CameraView?
    @ObservationIgnored private var firstSeen: Double?
    @ObservationIgnored private var lastCue: (text: String, rep: Int)?
    @ObservationIgnored private var peakProgress = 0.0
    @ObservationIgnored private var peakImage: CGImage?
    @ObservationIgnored private var keyframes: [Int: Data] = [:]

    init(config: SessionConfig) {
        self.config = config
        analyzer = FormAnalyzer(exercise: config.exercise)
    }

    func start() async {
        guard !started, !finished else { return }
        started = true
        active = true
        counting = isVideo
        UIApplication.shared.isIdleTimerDisabled = true
        let deliver: (Frame) -> Void = { [weak self] f in
            Task { @MainActor in self?.handle(f) }
        }
        do {
            switch config.source {
            case .camera(let front):
                let cam = CameraSource(front: front)
                cam.onFrame = deliver
                camera = cam
                try await cam.start()
            case .video(let url):
                let v = VideoFileSource(url: url)
                v.onFrame = deliver
                v.onFinish = { [weak self] in Task { @MainActor in self?.finish() } }
                v.onError = { [weak self] message in
                    Task { @MainActor in
                        guard let self, self.active else { return }
                        self.errorMessage = message
                        self.finish()
                    }
                }
                video = v
                try await v.start()
            }
            if !active || Task.isCancelled { stop() }
        } catch {
            guard active else { return }
            errorMessage = error.localizedDescription
            if let cameraError = error as? CoachError, case .cameraDenied = cameraError { cameraPermissionDenied = true }
            stop()
        }
    }

    func stop() {
        active = false
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
        camera?.stop()
        video?.stop()
        speaker.stop()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func beginCountdown() {
        guard active, !isVideo, !counting, countdown == nil, errorMessage == nil else { return }
        countdown = 10
        countdownTask = Task { [weak self] in
            for remaining in stride(from: 10, through: 1, by: -1) {
                guard let self, !Task.isCancelled, self.active else { return }
                self.countdown = remaining
                if remaining <= 3 { self.speaker.say("\(remaining)", interrupt: true) }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
            guard let self, self.active, !Task.isCancelled else { return }
            self.analyzer.resetTracking()
            self.peakProgress = 0
            self.peakImage = nil
            self.countdown = nil
            self.counting = true
            self.speaker.say("Start the set.", interrupt: true)
        }
    }

    func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
        speaker.stop()
    }

    func finish() {
        guard !finished else { return }
        stop()
        finished = true
        counting = false
        saveSession()
    }

    func saveSession() {
        let feedback: GeminiCoach.Review?
        if case .done(let result) = review { feedback = result } else { feedback = nil }
        let saved = SessionHistory.shared.save(SavedSession(id: config.id, date: date,
            exerciseID: exercise.id, exerciseTitle: exercise.title,
            source: isVideo ? "Video" : "Camera", reps: reps, review: feedback))
        saveError = saved ? nil : SessionHistory.shared.errorMessage
    }

    private func handle(_ f: Frame) {
        guard active, !finished else { return }
        if let lastFrameTime, f.time - lastFrameTime > 0.5 || f.time <= lastFrameTime {
            peakProgress = 0
            peakImage = nil
            wristTrail.removeAll()
        }
        lastFrameTime = f.time
        frame = f
        if f.poseUnavailable, errorMessage == nil {
            #if targetEnvironment(simulator)
            errorMessage = "Body tracking is unavailable in the simulator. Run the app on your iPhone."
            #else
            errorMessage = "Body tracking failed. End this set and try again."
            #endif
        }
        let out = analyzer.process(f, counting: counting)
        output = out


        if let pose = out.pose, out.trackingValid {
            personVisible = true
            lastSeen = f.time
            if let w = pose.at(.wrist, out.metrics?.side ?? .left) {
                wristTrail.append(w)
                if wristTrail.count > 90 { wristTrail.removeFirst() }
            }
            // Announce the detected camera angle once it has settled (and again if it changes before rep 1).
            if firstSeen == nil { firstSeen = f.time }
            if counting, reps.isEmpty, f.time - (firstSeen ?? f.time) > 1.5, announcedView != out.view {
                announcedView = out.view
                speaker.say("Got you. \(out.view.rawValue).", interrupt: true)
            }
        } else if f.time - lastSeen > 1.5 {
            personVisible = false
            wristTrail.removeAll()
        }

        guard counting, out.trackingValid else {
            peakProgress = 0
            peakImage = nil
            return
        }
        if let rep = out.completedRep {
            reps.append(rep)
            if sendImages, let img = peakImage, let jpeg = Self.jpeg(img) { keyframes[rep.number] = jpeg }
            peakProgress = 0; peakImage = nil
            coach(rep)
        } else if out.progress > peakProgress {
            // Keep the deepest/peak frame of the current rep as a keyframe for Gemini.
            peakProgress = out.progress; peakImage = f.image
        } else if out.progress < exercise.startAt / 4 {
            peakProgress = 0; peakImage = nil
        }
    }

    /// Ask Gemini for a coaching review of the set (measurements + up to 6 keyframes, faulty reps first).
    func requestReview() async {
        guard finished, !reps.isEmpty else { return }
        if case .loading = review { return }
        review = .loading
        let faulty = reps.filter { !$0.faults.isEmpty }.map(\.number)
        let clean = reps.filter { $0.faults.isEmpty }.map(\.number)
        let picked = Array((faulty + clean).prefix(6)).sorted()
        let frames = (sendImages ? picked : []).compactMap { n in keyframes[n].map { GeminiCoach.Keyframe(rep: n, jpeg: $0) } }
        do {
            let r = try await GeminiCoach.review(exercise: exercise, reps: reps, keyframes: frames)
            try Task.checkCancellation()
            review = .done(r)
            saveSession()
            speaker.say(r.spoken, interrupt: true)
        } catch is CancellationError {
            review = .idle
        } catch {
            review = Task.isCancelled ? .idle : .failed(error.localizedDescription)
        }
    }

    private static func jpeg(_ img: CGImage) -> Data? {
        let maxSide: CGFloat = 768
        let size = CGSize(width: img.width, height: img.height)
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        let small = UIGraphicsImageRenderer(size: target, format: fmt).image { _ in
            UIImage(cgImage: img).draw(in: CGRect(origin: .zero, size: target))
        }
        return small.jpegData(compressionQuality: 0.6)
    }

    /// One spoken line per rep: the most important fault, unless it was just said; otherwise the count.
    private func coach(_ rep: RepResult) {
        let prevHadFault = reps.dropLast().last.map { !$0.faults.isEmpty } ?? false
        if let cue = rep.faults.first?.cue {
            if lastCue?.text != cue || rep.number - (lastCue?.rep ?? 0) >= 3 {
                lastCue = (cue, rep.number)
                speaker.say(cue, interrupt: true)
                return
            }
        } else if prevHadFault {
            speaker.say("\(rep.number). Better.", interrupt: true)
            return
        }
        if countAloud { speaker.say("\(rep.number)", interrupt: true) }
    }
}
