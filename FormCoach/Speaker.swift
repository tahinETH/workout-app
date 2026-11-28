import AVFoundation

/// Speaks cues through whatever is connected (AirPods etc.), ducking music while talking.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    var muted = false
    private let synth = AVSpeechSynthesizer()

    override init() {
        super.init()
        synth.delegate = self
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
    }

    func say(_ text: String, interrupt: Bool = false) {
        guard !muted else { return }
        if interrupt { synth.stopSpeaking(at: .immediate) }
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.53
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { releaseAudio(s) }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { releaseAudio(s) }

    /// Un-duck music once nothing is queued.
    private func releaseAudio(_ s: AVSpeechSynthesizer) {
        if !s.isSpeaking {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
