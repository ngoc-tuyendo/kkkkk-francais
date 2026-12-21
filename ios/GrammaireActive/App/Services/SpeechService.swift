import Foundation
import AVFoundation
import Observation

struct FrenchVoiceOption: Identifiable, Hashable {
    let id: String
    let name: String
    let language: String
    let qualityRank: Int
    let qualityLabel: String

    var displayLabel: String {
        let region = language.split(separator: "-").last.map(String.init) ?? language
        if qualityLabel.isEmpty {
            return "\(name) (\(region))"
        }
        return "\(name) (\(region) · \(qualityLabel))"
    }
}

@MainActor
@Observable
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private var clipStopTask: Task<Void, Never>?

    var isSpeaking: Bool = false
    var isPlayingCD: Bool = false
    var activeText: String?
    var activeAudioFile: String?
    var availableFrenchVoices: [FrenchVoiceOption] = []

    override init() {
        super.init()
        synthesizer.delegate = self
        configureAudioSession()
        loadAvailableFrenchVoices()
    }

    func loadAvailableFrenchVoices() {
        let voices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.lowercased().hasPrefix("fr") }
            .map { v -> FrenchVoiceOption in
                let rank: Int
                let qLabel: String
                switch v.quality {
                case .premium:
                    rank = 3
                    qLabel = "Premium"
                case .enhanced:
                    rank = 2
                    qLabel = "Enhanced"
                default:
                    rank = 1
                    qLabel = ""
                }
                return FrenchVoiceOption(
                    id: v.identifier,
                    name: v.name,
                    language: v.language,
                    qualityRank: rank,
                    qualityLabel: qLabel
                )
            }
            .sorted { lhs, rhs in
                let lhsFR = lhs.language.lowercased() == "fr-fr"
                let rhsFR = rhs.language.lowercased() == "fr-fr"
                if lhsFR != rhsFR { return lhsFR }
                if lhs.qualityRank != rhs.qualityRank { return lhs.qualityRank > rhs.qualityRank }
                return lhs.name < rhs.name
            }
        self.availableFrenchVoices = voices
    }

    private func preferredSpeedMultiplier(slowOverride: Bool) -> Float {
        if slowOverride { return 0.75 }
        let saved = UserDefaults.standard.double(forKey: "app_speech_speed")
        if saved >= 0.5 && saved <= 1.5 {
            return Float(saved)
        }
        return 1.0
    }

    private func resolveFrenchVoice() -> AVSpeechSynthesisVoice? {
        let preferredId = UserDefaults.standard.string(forKey: "app_voice_id") ?? ""
        if !preferredId.isEmpty, let chosen = AVSpeechSynthesisVoice(identifier: preferredId) {
            return chosen
        }
        if let best = availableFrenchVoices.first, let voice = AVSpeechSynthesisVoice(identifier: best.id) {
            return voice
        }
        return AVSpeechSynthesisVoice(language: "fr-FR")
    }

    private func configureAudioSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        #endif
    }

    private var resourceBundle: Bundle {
        #if MAC_PREVIEW
        return .module
        #else
        return .main
        #endif
    }

    /// Resolves a bundled CD MP3 file (e.g. "a1_cd_01.mp3") inside App Resources.
    func audioURL(for fileName: String) -> URL? {
        let baseName = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension.isEmpty ? "mp3" : (fileName as NSString).pathExtension
        let bundle = resourceBundle
        if let url = bundle.url(forResource: baseName, withExtension: ext, subdirectory: "Resources") {
            return url
        }
        if let url = bundle.url(forResource: baseName, withExtension: ext) {
            return url
        }
        return nil
    }

    /// Plays the real native CD audio clip for an exercise item when bundled,
    /// or seamlessly falls back to AVSpeechSynthesizer (fr-FR) TTS.
    func playExerciseAudio(
        audioFile: String?,
        startSec: Double? = nil,
        endSec: Double? = nil,
        fallbackText: String?,
        slow: Bool = false
    ) {
        if let fileName = audioFile, let url = audioURL(for: fileName) {
            playFile(url: url, fileName: fileName, startSec: startSec, endSec: endSec, slow: slow)
            return
        }
        if let text = fallbackText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            speakFrench(text, slow: slow)
        }
    }

    /// Plays a full bundled CD track (e.g., from the exercise header "CD #N" button or IPA toolbox).
    func playFullTrack(audioFile: String, slow: Bool = false) {
        if isPlayingCD && activeAudioFile == audioFile {
            stop()
            return
        }
        guard let url = audioURL(for: audioFile) else { return }
        playFile(url: url, fileName: audioFile, startSec: 0, endSec: nil, slow: slow)
    }

    private func playFile(
        url: URL,
        fileName: String,
        startSec: Double?,
        endSec: Double?,
        slow: Bool
    ) {
        stop()
        configureAudioSession()

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.enableRate = true
            let playbackRate = preferredSpeedMultiplier(slowOverride: slow)
            player.rate = playbackRate

            let clampedStart = max(0, min(startSec ?? 0, max(0, player.duration - 0.05)))
            player.currentTime = clampedStart
            player.prepareToPlay()
            player.play()

            self.audioPlayer = player
            self.activeAudioFile = fileName
            self.isPlayingCD = true
            self.isSpeaking = true

            if let endSec, endSec > clampedStart {
                let clipDuration = min(endSec, player.duration) - clampedStart
                let wallDuration = max(0.15, clipDuration / Double(playbackRate))
                clipStopTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(wallDuration))
                    guard !Task.isCancelled else { return }
                    self?.stopAudioPlayerOnly()
                }
            }
        } catch {
            self.isPlayingCD = false
            self.isSpeaking = false
            self.activeAudioFile = nil
        }
    }

    func speakFrench(_ text: String, slow: Bool = false) {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = resolveFrenchVoice()
        let multiplier = preferredSpeedMultiplier(slowOverride: slow)
        let baseRate: Float = 0.48
        let computedRate = baseRate * multiplier
        utterance.rate = min(
            AVSpeechUtteranceMaximumSpeechRate,
            max(AVSpeechUtteranceMinimumSpeechRate, computedRate)
        )
        utterance.pitchMultiplier = 1.0
        activeText = text
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    private func stopAudioPlayerOnly() {
        clipStopTask?.cancel()
        clipStopTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        isPlayingCD = false
        activeAudioFile = nil
        if !synthesizer.isSpeaking {
            isSpeaking = false
        }
    }

    func stop() {
        clipStopTask?.cancel()
        clipStopTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isPlayingCD = false
        isSpeaking = false
        activeText = nil
        activeAudioFile = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeText = nil
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.clipStopTask?.cancel()
            self.clipStopTask = nil
            self.audioPlayer = nil
            self.isPlayingCD = false
            self.isSpeaking = false
            self.activeAudioFile = nil
        }
    }
}
