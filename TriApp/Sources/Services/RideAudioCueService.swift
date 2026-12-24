import Foundation
import AVFoundation
import TriCore

/// Lightweight procedural audio cue + text-to-speech coach engine using `AVAudioEngine` & `AVSpeechSynthesizer`.
/// Configures `AVAudioSession` with `.mixWithOthers` (and temporary `.duckOthers` only while a spoken cue plays)
/// so Spotify and other music apps keep playing uninterrupted while cues speak clearly on top.
@MainActor
public final class RideAudioCueService {
    private var engine: AVAudioEngine?
    private var cuePlayer: AVAudioPlayerNode?
    private var ambientPlayer: AVAudioPlayerNode?
    private var format: AVAudioFormat?
    private var isEngineRunning = false
    private var isAmbientPlaying = false

    private let speechSynthesizer = AVSpeechSynthesizer()
    private let speechDelegate = SpeechDuckingDelegate()

    public var isCuesEnabled: Bool = true
    public var isSpokenCuesEnabled: Bool = true {
        didSet {
            if !isSpokenCuesEnabled {
                stopSpeaking()
            }
        }
    }
    public var volume: Double = 0.70 {
        didSet {
            cuePlayer?.volume = Float(max(0.0, min(1.0, volume)))
        }
    }
    public var isAmbientEnabled: Bool = false {
        didSet {
            if !isAmbientEnabled {
                stopAmbient()
            }
        }
    }
    public var preferredLanguageCode: String?

    public init() {
        speechDelegate.onSpeechFinished = { [weak self] in
            Task { @MainActor in
                self?.restoreAudioSessionAfterSpeech()
            }
        }
        speechSynthesizer.delegate = speechDelegate
    }

    public func handleEvent(_ event: RideAudioEvent) {
        switch event {
        case .speakCue(let text):
            guard isSpokenCuesEnabled, volume > 0.01 else { return }
            speakText(text)

        case .countdownTick(let secondsLeft):
            guard isCuesEnabled, volume > 0.01 else { return }
            let freq: Double = (secondsLeft == 1) ? 740.0 : 620.0
            playTones([(freq: freq, duration: 0.085, gain: 0.45)])

        case .intervalStart(let isHardEffort):
            guard isCuesEnabled, volume > 0.01 else { return }
            if isHardEffort {
                playTones([
                    (freq: 880.0, duration: 0.09, gain: 0.55),
                    (freq: 1174.66, duration: 0.16, gain: 0.60)
                ])
            } else {
                playTones([
                    (freq: 659.25, duration: 0.09, gain: 0.45),
                    (freq: 523.25, duration: 0.14, gain: 0.45)
                ])
            }

        case .workoutComplete:
            guard isCuesEnabled, volume > 0.01 else { return }
            playTones([
                (freq: 523.25, duration: 0.10, gain: 0.50),
                (freq: 659.25, duration: 0.10, gain: 0.55),
                (freq: 783.99, duration: 0.12, gain: 0.60),
                (freq: 1046.50, duration: 0.22, gain: 0.65)
            ])

        case .gearShift(let up, _):
            guard isCuesEnabled, volume > 0.01 else { return }
            let freq: Double = up ? 1480.0 : 1080.0
            playTones([(freq: freq, duration: 0.026, gain: 0.30)])
        }
    }

    /// Speaks a short sample phrase (used by the Settings "Test Voice Cue" button regardless of ride state).
    public func speakPreview(_ text: String = "Settle into aero position. Smooth, steady cadence ahead.") {
        speakText(text)
    }

    /// Updates optional subtle wind ambience gain smoothly based on virtual riding speed.
    public func updateAmbient(speedMPS: Double, isRiding: Bool) {
        guard isAmbientEnabled && isRiding && speedMPS > 1.0 else {
            if isAmbientPlaying { stopAmbient() }
            return
        }
        guard ensureEngineStarted(), let ambientPlayer, let format else { return }
        if !isAmbientPlaying {
            if let buffer = makeWindNoiseBuffer(format: format, duration: 2.0) {
                ambientPlayer.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
                ambientPlayer.play()
                isAmbientPlaying = true
            }
        }
        let speedFactor = Float(max(0.0, min(1.0, (speedMPS - 1.5) / 14.0)))
        ambientPlayer.volume = speedFactor * Float(max(0.0, min(1.0, volume))) * 0.22
    }

    public func stopSpeaking() {
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        restoreAudioSessionAfterSpeech()
    }

    public func stopAll() {
        stopAmbient()
        cuePlayer?.stop()
        stopSpeaking()
    }

    // MARK: - Spoken Text Cues (with Temporary Spotify Ducking)

    private func speakText(_ rawText: String) {
        let cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers, .duckOthers])
            try session.setActive(true, options: [])
        } catch {
            // Continue gracefully even if session ducking is unavailable
        }
        #endif

        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .word)
        }

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = bestVoice()
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * 1.02)
        utterance.pitchMultiplier = 1.0
        utterance.volume = Float(max(0.25, min(1.0, volume)))
        utterance.postUtteranceDelay = 0.15
        speechSynthesizer.speak(utterance)
    }

    private func restoreAudioSessionAfterSpeech() {
        #if os(iOS)
        guard !speechSynthesizer.isSpeaking else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            // Restore mixWithOthers without duckOthers so Spotify returns cleanly to full volume
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true, options: [.notifyOthersOnDeactivation])
        } catch {
            // Non-fatal
        }
        #endif
    }

    private func bestVoice() -> AVSpeechSynthesisVoice? {
        let targetLang: String
        if let code = preferredLanguageCode, !code.isEmpty, code != "system" {
            targetLang = code
        } else {
            targetLang = Locale.current.language.languageCode?.identifier ?? "en"
        }

        let matching = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            voice.language.lowercased().hasPrefix(targetLang.lowercased())
        }
        if let premium = matching.first(where: { $0.quality == .premium }) {
            return premium
        }
        if let enhanced = matching.first(where: { $0.quality == .enhanced }) {
            return enhanced
        }
        if let usDefault = matching.first(where: { $0.language == "en-US" }) {
            return usDefault
        }
        return AVSpeechSynthesisVoice(language: targetLang == "en" ? "en-US" : targetLang)
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    // MARK: - Private Synthesis

    private func ensureEngineStarted() -> Bool {
        if isEngineRunning, engine?.isRunning == true {
            return true
        }

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true, options: [])
        } catch {
            return false
        }
        #endif

        let eng = engine ?? AVAudioEngine()
        let cue = cuePlayer ?? AVAudioPlayerNode()
        let amb = ambientPlayer ?? AVAudioPlayerNode()
        let fmt = format ?? AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
        guard let fmt else { return false }

        if engine == nil {
            eng.attach(cue)
            eng.attach(amb)
            eng.connect(cue, to: eng.mainMixerNode, format: fmt)
            eng.connect(amb, to: eng.mainMixerNode, format: fmt)
            self.engine = eng
            self.cuePlayer = cue
            self.ambientPlayer = amb
            self.format = fmt
        }

        cue.volume = Float(max(0.0, min(1.0, volume)))

        do {
            if !eng.isRunning {
                try eng.start()
            }
            isEngineRunning = true
            return true
        } catch {
            isEngineRunning = false
            return false
        }
    }

    private func stopAmbient() {
        ambientPlayer?.stop()
        isAmbientPlaying = false
    }

    private func playTones(_ notes: [(freq: Double, duration: Double, gain: Double)]) {
        guard ensureEngineStarted(), let cuePlayer, let format else { return }
        guard let buffer = makeChimeBuffer(notes: notes, format: format) else { return }
        if !cuePlayer.isPlaying {
            cuePlayer.play()
        }
        cuePlayer.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    }

    private func makeChimeBuffer(
        notes: [(freq: Double, duration: Double, gain: Double)],
        format: AVAudioFormat
    ) -> AVAudioPCMBuffer? {
        let sr = format.sampleRate
        let gapSamples = Int(sr * 0.015)
        let totalSamples = notes.reduce(0) { $0 + Int(sr * $1.duration) + gapSamples }
        guard totalSamples > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalSamples)),
              let ch = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(totalSamples)

        var cursor = 0
        for note in notes {
            let count = Int(sr * note.duration)
            let attack = max(1, Int(Double(count) * 0.12))
            let release = max(1, Int(Double(count) * 0.35))
            for i in 0..<count {
                let t = Double(i) / sr
                let env: Double
                if i < attack {
                    env = Double(i) / Double(attack)
                } else if i > count - release {
                    env = Double(count - i) / Double(release)
                } else {
                    env = 1.0
                }
                let wave = sin(2.0 * .pi * note.freq * t) * 0.82 + sin(4.0 * .pi * note.freq * t) * 0.18
                ch[cursor + i] = Float(wave * env * note.gain)
            }
            for g in 0..<gapSamples {
                ch[cursor + count + g] = 0
            }
            cursor += count + gapSamples
        }
        return buffer
    }

    private func makeWindNoiseBuffer(format: AVAudioFormat, duration: Double) -> AVAudioPCMBuffer? {
        let count = Int(format.sampleRate * duration)
        guard count > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let ch = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(count)

        var lp: Float = 0.0
        var raw = [Float](repeating: 0, count: count)
        var seed: UInt64 = 0x5EED_CAFE_1234_5678
        for i in 0..<count {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let rand = Float(Int32(truncatingIfNeeded: seed >> 32)) / Float(Int32.max)
            lp = lp * 0.965 + rand * 0.035
            raw[i] = lp * 2.4
        }
        let fade = min(2000, count / 8)
        for i in 0..<count {
            var s = raw[i]
            if i < fade {
                let blend = Float(i) / Float(fade)
                s = raw[i] * blend + raw[count - fade + i] * (1.0 - blend)
            }
            ch[i] = max(-0.5, min(0.5, s))
        }
        return buffer
    }
}

/// Nonisolated delegate bridging `AVSpeechSynthesizerDelegate` back to `RideAudioCueService` cleanly under Swift 6.
private final class SpeechDuckingDelegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    var onSpeechFinished: (@Sendable () -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        onSpeechFinished?()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        onSpeechFinished?()
    }
}
