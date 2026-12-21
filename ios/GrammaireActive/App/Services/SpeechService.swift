import Foundation
import AVFoundation
import CryptoKit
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
    private var geminiFetchTask: Task<Void, Never>?
    private var requestSequence: Int = 0

    private let geminiTTSModels = ["gemini-3.8-flash-lite-tts", "gemini-3.8-flash-tts"]
    private let maxCachedClips = 500
    private let maxCacheBytes: Int64 = 60 * 1024 * 1024 // 60 MB

    var isSpeaking: Bool = false
    var isPlayingCD: Bool = false
    var isFetchingGeminiTTS: Bool = false
    var activeText: String?
    var activeAudioFile: String?
    var availableFrenchVoices: [FrenchVoiceOption] = []

    // Offline Gemini TTS Cache & Quota Protection State
    var cachedClipCount: Int = 0
    var cachedSizeBytes: Int64 = 0
    var quotaPausedUntil: Date?
    var lastStatusNotice: String?

    /// Optional hook to pause/stop BookAudioPlayerService before speaking or playing a clip.
    var onWillStartPlayback: (() -> Void)?

    var isQuotaCooldownActive: Bool {
        guard let until = quotaPausedUntil else { return false }
        return until > Date()
    }

    var formattedCacheSize: String {
        let bytes = Double(cachedSizeBytes)
        if bytes < 1024 * 1024 {
            return String(format: "%.0f KB", max(1, bytes / 1024.0))
        }
        return String(format: "%.1f MB", bytes / (1024.0 * 1024.0))
    }

    override init() {
        super.init()
        synthesizer.delegate = self
        configureAudioSession()
        loadAvailableFrenchVoices()
        refreshCacheStats()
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

    func resetQuotaCooldown() {
        quotaPausedUntil = nil
        lastStatusNotice = nil
    }

    // MARK: - Settings Readers

    private var preferredEngineMode: SpeechEngineMode {
        if let raw = UserDefaults.standard.string(forKey: "app_speech_engine"),
           let mode = SpeechEngineMode(rawValue: raw) {
            return mode
        }
        return .gemini
    }

    private var preferredGeminiVoice: String {
        let saved = UserDefaults.standard.string(forKey: "app_gemini_voice") ?? ""
        return saved.isEmpty ? "Kore" : saved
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

    func resolvedGeminiAPIKey() -> String? {
        let userKey = (UserDefaults.standard.string(forKey: "app_gemini_api_key") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !userKey.isEmpty { return userKey }

        if let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envKey.isEmpty {
            return envKey
        }
        if let envKey = ProcessInfo.processInfo.environment["GOOGLE_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envKey.isEmpty {
            return envKey
        }

        #if MAC_PREVIEW
        let candidates = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".env"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).deletingLastPathComponent().appendingPathComponent(".env"),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // Services
                .deletingLastPathComponent() // App
                .deletingLastPathComponent() // GrammaireActive
                .deletingLastPathComponent() // ios
                .deletingLastPathComponent() // repo root
                .appendingPathComponent(".env")
        ]
        for url in candidates {
            if let content = try? String(contentsOf: url, encoding: .utf8) {
                for line in content.components(separatedBy: .newlines) {
                    let clean = line.trimmingCharacters(in: .whitespaces)
                    if clean.hasPrefix("#") || !clean.contains("=") { continue }
                    let parts = clean.split(separator: "=", maxSplits: 1).map(String.init)
                    guard parts.count == 2 else { continue }
                    let k = parts[0].trimmingCharacters(in: .whitespaces)
                    if k == "GEMINI_API_KEY" || k == "GOOGLE_API_KEY" {
                        let v = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                        if !v.isEmpty { return v }
                    }
                }
            }
        }
        #endif
        return nil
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

    // MARK: - Book CD Audio Playback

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
    /// or seamlessly falls back to configured TTS (Gemini + Cache / Apple).
    func playExerciseAudio(
        audioFile: String?,
        startSec: Double? = nil,
        endSec: Double? = nil,
        fallbackText: String?,
        slow: Bool = false
    ) {
        if let fileName = audioFile, let url = audioURL(for: fileName) {
            playFile(url: url, fileName: fileName, startSec: startSec, endSec: endSec, slow: slow, isCDTrack: true)
            return
        }
        if let text = fallbackText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            speakFrench(text, slow: slow)
        }
    }

    /// Plays a full bundled CD track (e.g., from the exercise header "CD #N" button).
    func playFullTrack(audioFile: String, slow: Bool = false) {
        if isPlayingCD && activeAudioFile == audioFile {
            stop()
            return
        }
        guard let url = audioURL(for: audioFile) else { return }
        playFile(url: url, fileName: audioFile, startSec: 0, endSec: nil, slow: slow, isCDTrack: true)
    }

    private func playFile(
        url: URL,
        fileName: String?,
        startSec: Double?,
        endSec: Double?,
        slow: Bool,
        isCDTrack: Bool,
        spokenText: String? = nil
    ) {
        onWillStartPlayback?()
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
            self.activeText = spokenText
            self.isPlayingCD = isCDTrack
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
            self.activeText = nil
        }
    }

    // MARK: - French Speech (Gemini 3.8 TTS + Offline WAV Cache + Apple Fallback)

    func speakFrench(_ text: String, slow: Bool = false) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        onWillStartPlayback?()
        stop()

        let engine = preferredEngineMode
        let voiceName = preferredGeminiVoice

        // Mode 1: Always Apple TTS (0 API calls, ignores Gemini cache)
        if engine == .apple {
            speakWithAppleTTS(cleaned, slow: slow)
            return
        }

        // Check offline Gemini WAV cache first (instant 0ms, works offline & even if quota exhausted!)
        if let cachedURL = cachedWavURL(text: cleaned, voice: voiceName),
           FileManager.default.fileExists(atPath: cachedURL.path) {
            touchCacheFile(cachedURL)
            playFile(
                url: cachedURL,
                fileName: nil,
                startSec: 0,
                endSec: nil,
                slow: slow,
                isCDTrack: false,
                spokenText: cleaned
            )
            return
        }

        // Mode 2: Cache + Apple (0 new API calls — protects quota 100%)
        if engine == .offline {
            speakWithAppleTTS(cleaned, slow: slow)
            return
        }

        // Mode 3: Gemini TTS -> Cache WAV -> Play (auto-fallback to Apple on no key / quota / offline)
        guard let apiKey = resolvedGeminiAPIKey(), !apiKey.isEmpty else {
            lastStatusNotice = "No Gemini API key — using Apple voice"
            speakWithAppleTTS(cleaned, slow: slow)
            return
        }

        if isQuotaCooldownActive {
            speakWithAppleTTS(cleaned, slow: slow)
            return
        }

        requestSequence += 1
        let mySeq = requestSequence
        activeText = cleaned
        isFetchingGeminiTTS = true
        isSpeaking = true

        geminiFetchTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let wavData = try await self.fetchGeminiTTSAudio(
                    text: cleaned,
                    voice: voiceName,
                    apiKey: apiKey
                )
                guard !Task.isCancelled, self.requestSequence == mySeq else { return }
                self.isFetchingGeminiTTS = false
                self.lastStatusNotice = nil

                if let saveURL = self.saveToCache(data: wavData, text: cleaned, voice: voiceName) {
                    self.playFile(
                        url: saveURL,
                        fileName: nil,
                        startSec: 0,
                        endSec: nil,
                        slow: slow,
                        isCDTrack: false,
                        spokenText: cleaned
                    )
                } else {
                    self.speakWithAppleTTS(cleaned, slow: slow)
                }
            } catch let ttsErr as GeminiTTSError {
                guard !Task.isCancelled, self.requestSequence == mySeq else { return }
                self.isFetchingGeminiTTS = false
                if ttsErr.isQuotaOrRateLimit {
                    self.quotaPausedUntil = Date().addingTimeInterval(600) // 10 min cooldown
                    self.lastStatusNotice = "Gemini quota reached — auto-switched to Apple voice"
                } else if ttsErr.isAuthError {
                    self.quotaPausedUntil = Date().addingTimeInterval(600)
                    self.lastStatusNotice = "Gemini API key rejected — using Apple voice"
                } else {
                    self.lastStatusNotice = "Gemini TTS unavailable — using Apple voice"
                }
                self.speakWithAppleTTS(cleaned, slow: slow)
            } catch {
                guard !Task.isCancelled, self.requestSequence == mySeq else { return }
                self.isFetchingGeminiTTS = false
                self.lastStatusNotice = "Offline — using Apple voice"
                self.speakWithAppleTTS(cleaned, slow: slow)
            }
        }
    }

    private func speakWithAppleTTS(_ text: String, slow: Bool) {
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

    // MARK: - Gemini 3.8 TTS Interactions API Client

    private func fetchGeminiTTSAudio(text: String, voice: String, apiKey: String) async throws -> Data {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions") else {
            throw GeminiTTSError(message: "Invalid Gemini URL", isQuotaOrRateLimit: false, isAuthError: false, isTransient: false)
        }

        var lastError: Error = GeminiTTSError(
            message: "Gemini TTS failed",
            isQuotaOrRateLimit: false,
            isAuthError: false,
            isTransient: true
        )

        for model in geminiTTSModels {
            do {
                return try await performSingleGeminiTTSCall(
                    url: url,
                    model: model,
                    text: text,
                    voice: voice,
                    apiKey: apiKey
                )
            } catch let err as GeminiTTSError {
                lastError = err
                if err.isAuthError {
                    throw err
                }
                if err.isTransient || err.isQuotaOrRateLimit {
                    continue
                }
                throw err
            } catch {
                lastError = error
                continue
            }
        }
        throw lastError
    }

    private func performSingleGeminiTTSCall(
        url: URL,
        model: String,
        text: String,
        voice: String,
        apiKey: String
    ) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 18
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let body: [String: Any] = [
            "model": model,
            "input": [[
                "type": "user_input",
                "content": [[
                    "type": "text",
                    "text": text,
                    "annotations": [[
                        "type": "speech_metadata",
                        "style": "Clear, natural Parisian French pronunciation for a language learner"
                    ]]
                ]]
            ]],
            "response_format": [
                "type": "audio"
            ],
            "generation_config": [
                "speech_config": [
                    ["voice": voice]
                ]
            ],
            "store": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GeminiTTSError(message: "Invalid response", isQuotaOrRateLimit: false, isAuthError: false, isTransient: true)
        }

        if http.statusCode == 429 {
            throw GeminiTTSError(message: "Quota exceeded (429)", isQuotaOrRateLimit: true, isAuthError: false, isTransient: true)
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            let bodyText = String(data: data, encoding: .utf8)?.lowercased() ?? ""
            let looksLikeQuota = bodyText.contains("quota") || bodyText.contains("resource_exhausted")
            throw GeminiTTSError(
                message: "API error (\(http.statusCode))",
                isQuotaOrRateLimit: looksLikeQuota,
                isAuthError: !looksLikeQuota,
                isTransient: false
            )
        }
        if http.statusCode == 500 || http.statusCode == 503 || http.statusCode == 504 {
            throw GeminiTTSError(message: "Service busy (\(http.statusCode))", isQuotaOrRateLimit: false, isAuthError: false, isTransient: true)
        }
        guard (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            let isQuota = bodyText.lowercased().contains("resource_exhausted") || bodyText.lowercased().contains("quota")
            throw GeminiTTSError(
                message: "HTTP \(http.statusCode): \(bodyText.prefix(120))",
                isQuotaOrRateLimit: isQuota,
                isAuthError: false,
                isTransient: false
            )
        }

        guard let audioBytes = extractAudioData(from: data), !audioBytes.isEmpty else {
            throw GeminiTTSError(message: "Missing audio payload", isQuotaOrRateLimit: false, isAuthError: false, isTransient: true)
        }
        return audioBytes
    }

    private func extractAudioData(from responseData: Data) -> Data? {
        guard let root = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            return nil
        }

        // Interactions API steps schema: last audio part inside model_output
        if let steps = root["steps"] as? [[String: Any]] {
            for step in steps.reversed() {
                let type = step["type"] as? String ?? ""
                guard type == "model_output",
                      let content = step["content"] as? [[String: Any]] else { continue }
                for part in content.reversed() {
                    if (part["type"] as? String) == "audio",
                       let b64 = part["data"] as? String,
                       let decoded = Data(base64Encoded: b64) {
                        return decoded
                    }
                }
            }
        }

        // Fallback if outputs array format is returned
        if let outputs = root["outputs"] as? [[String: Any]] {
            for out in outputs.reversed() {
                if (out["type"] as? String) == "audio",
                   let b64 = out["data"] as? String,
                   let decoded = Data(base64Encoded: b64) {
                    return decoded
                }
            }
        }
        return nil
    }

    // MARK: - Offline WAV Cache

    private var ttsCacheDirectoryURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base
            .appendingPathComponent("GrammaireActive", isDirectory: true)
            .appendingPathComponent("tts_cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func cacheKey(text: String, voice: String) -> String {
        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let input = "\(voice.lowercased())|\(normalized)"
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private func cachedWavURL(text: String, voice: String) -> URL? {
        ttsCacheDirectoryURL?.appendingPathComponent("\(cacheKey(text: text, voice: voice)).wav")
    }

    private func saveToCache(data: Data, text: String, voice: String) -> URL? {
        guard let url = cachedWavURL(text: text, voice: voice) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            pruneCacheIfNeeded()
            refreshCacheStats()
            return url
        } catch {
            return nil
        }
    }

    private func touchCacheFile(_ url: URL) {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    func refreshCacheStats() {
        guard let dir = ttsCacheDirectoryURL,
              let files = try? FileManager.default.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.fileSizeKey],
                  options: [.skipsHiddenFiles]
              ) else {
            cachedClipCount = 0
            cachedSizeBytes = 0
            return
        }
        let wavs = files.filter { $0.pathExtension.lowercased() == "wav" }
        var total: Int64 = 0
        for file in wavs {
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        cachedClipCount = wavs.count
        cachedSizeBytes = total
    }

    func clearTTSCache() {
        guard let dir = ttsCacheDirectoryURL,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }
        for file in files where file.pathExtension.lowercased() == "wav" {
            try? FileManager.default.removeItem(at: file)
        }
        refreshCacheStats()
    }

    private func pruneCacheIfNeeded() {
        guard let dir = ttsCacheDirectoryURL,
              let files = try? FileManager.default.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return
        }
        var entries: [(url: URL, size: Int64, date: Date)] = files
            .filter { $0.pathExtension.lowercased() == "wav" }
            .map { url in
                let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                return (
                    url,
                    Int64(vals?.fileSize ?? 0),
                    vals?.contentModificationDate ?? .distantPast
                )
            }
            .sorted { $0.date < $1.date } // oldest first

        var totalBytes = entries.reduce(Int64(0)) { $0 + $1.size }
        while entries.count > maxCachedClips || totalBytes > maxCacheBytes {
            guard let oldest = entries.first else { break }
            try? FileManager.default.removeItem(at: oldest.url)
            totalBytes -= oldest.size
            entries.removeFirst()
        }
    }

    // MARK: - Stop & Delegates

    private func stopAudioPlayerOnly() {
        clipStopTask?.cancel()
        clipStopTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        isPlayingCD = false
        activeAudioFile = nil
        if !synthesizer.isSpeaking && !isFetchingGeminiTTS {
            isSpeaking = false
            activeText = nil
        }
    }

    func stop() {
        requestSequence += 1
        geminiFetchTask?.cancel()
        geminiFetchTask = nil
        isFetchingGeminiTTS = false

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
            self.activeText = nil
        }
    }
}

private struct GeminiTTSError: LocalizedError {
    let message: String
    let isQuotaOrRateLimit: Bool
    let isAuthError: Bool
    let isTransient: Bool
    var errorDescription: String? { message }
}
