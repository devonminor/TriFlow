import Foundation
import AVFoundation
import CryptoKit
import TriCore

/// Procedural audio cue + natural AI Coach voice engine using `AVAudioEngine`, `AVAudioPlayer` (Cloud Neural TTS),
/// and `AVSpeechSynthesizer` (seamless offline fallback).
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

    private var neuralAudioPlayer: AVAudioPlayer?
    private let neuralPlayerDelegate = NeuralAudioPlayerDelegate()
    private var activeSpeechTask: Task<Void, Never>?

    private let speechSynthesizer = AVSpeechSynthesizer()
    private let speechDelegate = SpeechDuckingDelegate()

    private let urlSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 5.5
        cfg.timeoutIntervalForResource = 8.0
        return URLSession(configuration: cfg)
    }()

    public var ttsEndpointURL: URL = URL(string: "https://triflow-mcp-393294283768.us-east1.run.app/api/v1/tts")!
    public var coachVoiceStyle: CoachVoiceStyle = .coachAlex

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
            let v = Float(max(0.0, min(1.0, volume)))
            cuePlayer?.volume = v
            neuralAudioPlayer?.volume = max(0.25, v)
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

        neuralPlayerDelegate.onPlaybackFinished = { [weak self] in
            Task { @MainActor in
                self?.neuralAudioPlayer = nil
                self?.restoreAudioSessionAfterSpeech()
            }
        }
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

    public static let coachSampleSentence = "Hey there! I'm your TriFlow coach—ready to keep your watts locked in and push you through every interval."

    /// Plays the bundled sample audio clip for the requested coach voice immediately (0ms offline playback),
    /// falling back to on-device speech for `.deviceOffline` or if a sample file is unavailable.
    public func playCoachVoiceSample(for voice: CoachVoiceStyle? = nil) {
        let selectedVoice = voice ?? coachVoiceStyle
        stopSpeaking()

        guard selectedVoice.usesCloudNeuralVoice else {
            speakWithLocalAppleVoice(Self.coachSampleSentence)
            return
        }

        let resourceName = "coach_\(selectedVoice.rawValue)"
        let bundledURL = Bundle.main.url(forResource: resourceName, withExtension: "mp3")
            ?? Bundle.main.url(forResource: resourceName, withExtension: "mp3", subdirectory: "CoachVoiceSamples")

        if let bundledURL, let data = try? Data(contentsOf: bundledURL), playNeuralAudioData(data) {
            return
        }

        // Graceful fallback to cloud TTS / local voice if bundle file is missing
        let previousVoice = coachVoiceStyle
        coachVoiceStyle = selectedVoice
        speakText(Self.coachSampleSentence)
        coachVoiceStyle = previousVoice
    }

    /// Speaks a short sample phrase (used by the Settings "Test Voice Cue" button regardless of ride state).
    public func speakPreview(_ text: String? = nil) {
        if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            speakText(text)
        } else {
            playCoachVoiceSample(for: coachVoiceStyle)
        }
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
        activeSpeechTask?.cancel()
        activeSpeechTask = nil
        if let player = neuralAudioPlayer {
            player.stop()
            neuralAudioPlayer = nil
        }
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

    // MARK: - Natural AI Neural Speech (Disk-Cached MP3 + Seamless Offline Fallback)

    private func speakText(_ rawText: String) {
        let cleaned = rawText
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        activeSpeechTask?.cancel()
        activeSpeechTask = nil
        if let player = neuralAudioPlayer {
            player.stop()
            neuralAudioPlayer = nil
        }
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }

        let voice = coachVoiceStyle
        guard voice.usesCloudNeuralVoice else {
            speakWithLocalAppleVoice(cleaned)
            return
        }

        // Instant zero-latency playback if this cue is already cached on disk
        if let cachedData = loadCachedTTSData(text: cleaned, voice: voice) {
            if playNeuralAudioData(cachedData) {
                return
            }
        }

        let endpoint = ttsEndpointURL
        let session = urlSession
        activeSpeechTask = Task { [weak self] in
            let fetchedData = await Self.fetchNeuralTTS(
                text: cleaned,
                voice: voice,
                endpoint: endpoint,
                session: session
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                if let data = fetchedData, self.playNeuralAudioData(data) {
                    self.saveCachedTTSData(data, text: cleaned, voice: voice)
                } else {
                    self.speakWithLocalAppleVoice(cleaned)
                }
            }
        }
    }

    private func playNeuralAudioData(_ data: Data) -> Bool {
        activateDuckingAudioSession()
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = neuralPlayerDelegate
            player.volume = Float(max(0.25, min(1.0, volume)))
            player.prepareToPlay()
            guard player.play() else {
                restoreAudioSessionAfterSpeech()
                return false
            }
            neuralAudioPlayer = player
            return true
        } catch {
            restoreAudioSessionAfterSpeech()
            return false
        }
    }

    private func speakWithLocalAppleVoice(_ cleaned: String) {
        activateDuckingAudioSession()
        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = bestVoice()
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * 0.98)
        utterance.pitchMultiplier = 1.0
        utterance.volume = Float(max(0.25, min(1.0, volume)))
        utterance.postUtteranceDelay = 0.15
        speechSynthesizer.speak(utterance)
    }

    private func activateDuckingAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers, .duckOthers])
            try session.setActive(true, options: [])
        } catch {
            // Continue gracefully even if session ducking is unavailable
        }
        #endif
    }

    private func restoreAudioSessionAfterSpeech() {
        #if os(iOS)
        guard !speechSynthesizer.isSpeaking, neuralAudioPlayer?.isPlaying != true else { return }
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

    nonisolated private static func fetchNeuralTTS(
        text: String,
        voice: CoachVoiceStyle,
        endpoint: URL,
        session: URLSession
    ) async -> Data? {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("audio/mpeg", forHTTPHeaderField: "Accept")
        let payload: [String: String] = ["text": String(text.prefix(320)), "voice": voice.rawValue]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return nil }
        req.httpBody = body

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  data.count > 256 else {
                return nil
            }
            return data
        } catch {
            return nil
        }
    }

    private func ttsCacheURL(text: String, voice: CoachVoiceStyle) -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("TriFlow/TTSCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let key = "\(voice.rawValue):\(text)"
        let digest = SHA256.hash(data: Data(key.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent("\(hex).mp3")
    }

    private func loadCachedTTSData(text: String, voice: CoachVoiceStyle) -> Data? {
        guard let url = ttsCacheURL(text: text, voice: voice),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try? Data(contentsOf: url)
    }

    private func saveCachedTTSData(_ data: Data, text: String, voice: CoachVoiceStyle) {
        guard let url = ttsCacheURL(text: text, voice: voice) else { return }
        try? data.write(to: url, options: .atomic)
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

/// Nonisolated delegate bridging `AVAudioPlayerDelegate` back to `RideAudioCueService` cleanly under Swift 6.
private final class NeuralAudioPlayerDelegate: NSObject, AVAudioPlayerDelegate, @unchecked Sendable {
    var onPlaybackFinished: (@Sendable () -> Void)?

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onPlaybackFinished?()
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        onPlaybackFinished?()
    }
}
