//
//  Audio.swift
//  Fremd
//
//  Pronunciation through the system voices, and a player for audio clips.
//

import AVFoundation
import Observation

enum AudioSession {
    static func activate() {
        #if os(iOS) || os(visionOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        #endif
    }
}

/// Speaks words and sentences in the language being learned.
@Observable
final class Speaker {
    static let shared = Speaker()

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var voices: [Language: AVSpeechSynthesisVoice] = [:]

    func say(_ text: String, in language: Language, slow: Bool = false) {
        AudioSession.activate()
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice(for: language)
        let rate = UserDefaults.standard.double(forKey: SettingsKey.speechRate)
        utterance.rate = Float(slow ? rate * 0.7 : rate)
        utterance.preUtteranceDelay = 0
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// The best installed voice: premium, then enhanced, then the default.
    private func voice(for language: Language) -> AVSpeechSynthesisVoice? {
        if let cached = voices[language] { return cached }
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language.speechCode }
        let best = candidates.max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: language.speechCode)
        voices[language] = best
        return best
    }
}

/// Plays one audio clip, with seeking, skipping and a slower speed.
@Observable
final class ClipPlayer {
    private(set) var isPlaying = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    private(set) var rate: Float = 1
    /// How often the clip was played to the end.
    private(set) var finishedCount = 0
    private(set) var failed = false

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var task: Task<Void, Never>?

    func load(_ media: Media) {
        guard player == nil else { return }
        let url: URL?
        if media.src.hasPrefix("http") {
            url = nil // Streaming is for a later version; the format already allows it.
        } else {
            let name = (media.src as NSString).deletingPathExtension
            let ext = (media.src as NSString).pathExtension
            url = Bundle.main.url(forResource: name, withExtension: ext)
        }
        duration = media.duration
        guard let url, let player = try? AVAudioPlayer(contentsOf: url) else {
            failed = true
            return
        }
        player.enableRate = true
        player.prepareToPlay()
        self.player = player
        duration = player.duration
    }

    func toggle() { isPlaying ? pause() : play() }

    func play() {
        guard let player else { return }
        AudioSession.activate()
        if currentTime >= duration - 0.2 { player.currentTime = 0 }
        player.rate = rate
        player.play()
        isPlaying = true
        startTicking()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        task?.cancel()
        syncTime()
    }

    func seek(to time: Double) {
        guard let player else { return }
        player.currentTime = min(max(0, time), duration)
        syncTime()
    }

    func skip(by seconds: Double) { seek(to: currentTime + seconds) }

    func setRate(_ rate: Float) {
        self.rate = rate
        player?.rate = rate
    }

    func stop() {
        player?.stop()
        isPlaying = false
        task?.cancel()
    }

    private func startTicking() {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.syncTime()
            }
        }
    }

    private func syncTime() {
        guard let player else { return }
        currentTime = player.currentTime
        if isPlaying && !player.isPlaying {
            // Reached the end.
            isPlaying = false
            currentTime = duration
            finishedCount += 1
            task?.cancel()
        }
    }
}
