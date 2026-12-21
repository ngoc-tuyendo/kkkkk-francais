import Foundation
import AVFoundation
import Observation
import GrammaireCore
#if os(iOS)
import MediaPlayer
import UIKit
#endif

// MARK: - Chunk Card & Commute Playback Models

struct AudioChunkCard: Identifiable, Hashable, Sendable {
    let id: String
    let levelId: String
    let trackNumber: Int
    let unitNumber: Int
    let exerciseNumber: Int
    let moduleId: String
    let moduleOrder: Int
    let unitTitleFr: String
    let unitTitleVi: String
    let exerciseInstructionFr: String?
    let exerciseInstructionVi: String?
    let chunkIndex: Int
    let chunkTotal: Int
    let textFr: String
    let linesFr: [String]
    let noteVi: String?
    let audioFile: String
    let startSec: Double
    let endSec: Double
    let trackDurationSec: Double
    let isExactChunk: Bool
    let isIPATrack: Bool

    var durationSec: Double {
        let span = endSec - startSec
        if span > 0.1 { return span }
        return max(0.5, trackDurationSec)
    }

    var cefr: CEFRLevel {
        CEFRLevel(levelId: levelId) ?? .a1
    }

    var shortBadge: String {
        let lvl = cefr.rawValue
        if isIPATrack {
            return "\(lvl) · CD #\(trackNumber) · IPA"
        }
        return "\(lvl) · CD #\(String(format: "%02d", trackNumber)) · U\(unitNumber) Ex \(exerciseNumber)"
    }

    var trackKey: String {
        "\(levelId)_cd_\(String(format: "%02d", trackNumber))"
    }

    var chunkBadge: String {
        if isIPATrack {
            return "Full IPA"
        }
        if isExactChunk {
            return "\(chunkIndex) / \(chunkTotal)"
        }
        return "Full Track"
    }

    var timeRangeLabel: String {
        "\(Self.formatClock(startSec)) – \(Self.formatClock(endSec))"
    }

    static func formatClock(_ seconds: Double) -> String {
        let clamped = max(0, Int(seconds.rounded(.down)))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

enum CardRepeatCount: Int, CaseIterable, Identifiable, Sendable {
    case x1 = 1
    case x2 = 2
    case x3 = 3
    case x5 = 5

    var id: Int { rawValue }

    var label: String { "\(rawValue)×" }

    var next: CardRepeatCount {
        switch self {
        case .x1: return .x2
        case .x2: return .x3
        case .x3: return .x5
        case .x5: return .x1
        }
    }
}

enum DeckLoopMode: String, CaseIterable, Identifiable, Sendable {
    case loopDeck = "loop_deck"
    case loopCard = "loop_card"
    case playOnce = "play_once"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .loopDeck: return "repeat"
        case .loopCard: return "repeat.1"
        case .playOnce: return "arrow.right.to.line"
        }
    }

    var shortLabel: String {
        switch self {
        case .loopDeck: return "Loop Deck"
        case .loopCard: return "Loop 1 Card"
        case .playOnce: return "Play Once"
        }
    }

    var next: DeckLoopMode {
        switch self {
        case .loopDeck: return .loopCard
        case .loopCard: return .playOnce
        case .playOnce: return .loopDeck
        }
    }
}

enum AudioPauseGap: Double, CaseIterable, Identifiable, Sendable {
    case none = 0.0
    case short = 0.8
    case medium = 1.5
    case shadowing = 3.0

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .none: return "0s"
        case .short: return "0.8s"
        case .medium: return "1.5s"
        case .shadowing: return "3s"
        }
    }

    var next: AudioPauseGap {
        switch self {
        case .none: return .short
        case .short: return .medium
        case .medium: return .shadowing
        case .shadowing: return .none
        }
    }
}

// MARK: - Pure Deck Builder

enum BookAudioDeckBuilder {
    static func buildCards(
        catalog: CDTranscriptCatalog,
        manifest: LevelManifest?,
        loadedUnits: [String: GrammarUnit],
        ipaCatalog: IPASoundsCatalog?
    ) -> [AudioChunkCard] {
        var unitMetaByNumber: [Int: UnitIndexEntry] = [:]
        var moduleOrderById: [String: Int] = [:]

        if let manifest {
            for mod in manifest.modules {
                moduleOrderById[mod.id] = mod.order
            }
            for entry in manifest.unitsIndex {
                unitMetaByNumber[entry.unitNumber] = entry
            }
        }

        var loadedByUnitNumber: [Int: GrammarUnit] = [:]
        for unit in loadedUnits.values where unit.levelId == catalog.levelId.lowercased() {
            loadedByUnitNumber[unit.unitNumber] = unit
        }

        var cards: [AudioChunkCard] = []

        for track in catalog.tracks.sorted(by: { $0.trackNumber < $1.trackNumber }) {
            guard let audioFile = track.audioFile, !audioFile.isEmpty else { continue }
            let unitMeta = unitMetaByNumber[track.unitNumber]
            let moduleId = unitMeta?.moduleId ?? "\(catalog.levelId)_m01"
            let moduleOrder = moduleOrderById[moduleId] ?? 1
            let unitTitleFr = unitMeta?.titleFr ?? "Unité \(track.unitNumber)"
            let unitTitleVi = unitMeta?.titleVi ?? "Bài \(track.unitNumber)"
            let trackDur = track.durationSec ?? 0

            let matchedExercise = loadedByUnitNumber[track.unitNumber]?
                .exercises
                .first(where: { $0.exerciseNumber == track.exerciseNumber })
            let explanationsByIndex = extractExplanationsByIndex(from: matchedExercise)

            if let timings = track.itemTimings, !timings.isEmpty {
                let sortedTimings = timings.sorted(by: { $0.itemIndex < $1.itemIndex })
                let total = sortedTimings.count
                for (offset, timing) in sortedTimings.enumerated() {
                    let displayIndex = offset + 1
                    let cleanText = timing.textFr.trimmingCharacters(in: .whitespacesAndNewlines)
                    let text = cleanText.isEmpty ? "Item \(timing.itemIndex)" : cleanText
                    cards.append(
                        AudioChunkCard(
                            id: "\(catalog.levelId)_cd_\(String(format: "%02d", track.trackNumber))_c\(String(format: "%02d", timing.itemIndex))",
                            levelId: catalog.levelId,
                            trackNumber: track.trackNumber,
                            unitNumber: track.unitNumber,
                            exerciseNumber: track.exerciseNumber,
                            moduleId: moduleId,
                            moduleOrder: moduleOrder,
                            unitTitleFr: unitTitleFr,
                            unitTitleVi: unitTitleVi,
                            exerciseInstructionFr: matchedExercise?.instructionFr,
                            exerciseInstructionVi: matchedExercise?.instructionVi,
                            chunkIndex: displayIndex,
                            chunkTotal: total,
                            textFr: text,
                            linesFr: [text],
                            noteVi: explanationsByIndex[timing.itemIndex],
                            audioFile: audioFile,
                            startSec: max(0, timing.startSec),
                            endSec: max(timing.startSec + 0.25, timing.endSec),
                            trackDurationSec: trackDur,
                            isExactChunk: true,
                            isIPATrack: false
                        )
                    )
                }
            } else {
                let lines = track.expandedTranscriptItems
                let joinedText = lines.isEmpty
                    ? "Track \(track.trackNumber) · Unité \(track.unitNumber) Ex \(track.exerciseNumber)"
                    : lines.enumerated().map { idx, line in
                        lines.count > 1 ? "\(idx + 1). \(line)" : line
                    }.joined(separator: "\n")

                cards.append(
                    AudioChunkCard(
                        id: "\(catalog.levelId)_cd_\(String(format: "%02d", track.trackNumber))_full",
                        levelId: catalog.levelId,
                        trackNumber: track.trackNumber,
                        unitNumber: track.unitNumber,
                        exerciseNumber: track.exerciseNumber,
                        moduleId: moduleId,
                        moduleOrder: moduleOrder,
                        unitTitleFr: unitTitleFr,
                        unitTitleVi: unitTitleVi,
                        exerciseInstructionFr: matchedExercise?.instructionFr,
                        exerciseInstructionVi: matchedExercise?.instructionVi,
                        chunkIndex: 1,
                        chunkTotal: 1,
                        textFr: joinedText,
                        linesFr: lines,
                        noteVi: nil,
                        audioFile: audioFile,
                        startSec: 0,
                        endSec: max(1.0, trackDur),
                        trackDurationSec: trackDur,
                        isExactChunk: false,
                        isIPATrack: false
                    )
                )
            }
        }

        if let ipa = catalog.ipaAudio, !ipa.audioFile.isEmpty {
            let ipaLines: [String] = ipaCatalog?.categories.flatMap { cat in
                cat.sounds.map { "\($0.ipa)  ·  \($0.examples.joined(separator: ", "))" }
            } ?? ["Les sons du français — Bảng phát âm chuẩn sách A1"]

            cards.append(
                AudioChunkCard(
                    id: "\(catalog.levelId)_cd_\(String(format: "%02d", ipa.trackNumber))_ipa",
                    levelId: catalog.levelId,
                    trackNumber: ipa.trackNumber,
                    unitNumber: 0,
                    exerciseNumber: 0,
                    moduleId: "ipa",
                    moduleOrder: 6,
                    unitTitleFr: ipaCatalog?.titleFr ?? "Les sons du français",
                    unitTitleVi: ipaCatalog?.titleVi ?? "Bảng phiên âm chuẩn sách A1",
                    exerciseInstructionFr: "Écoutez et répétez tous les sons du français.",
                    exerciseInstructionVi: "Nghe và lặp lại toàn bộ hệ thống âm tiếng Pháp (Track 43).",
                    chunkIndex: 1,
                    chunkTotal: 1,
                    textFr: ipaLines.joined(separator: "\n"),
                    linesFr: ipaLines,
                    noteVi: nil,
                    audioFile: ipa.audioFile,
                    startSec: 0,
                    endSec: max(1.0, ipa.durationSec ?? 166.38),
                    trackDurationSec: ipa.durationSec ?? 166.38,
                    isExactChunk: false,
                    isIPATrack: true
                )
            )
        }

        return cards
    }

    private static func extractExplanationsByIndex(from exercise: Exercise?) -> [Int: String] {
        guard let exercise else { return [:] }
        var map: [Int: String] = [:]
        switch exercise.payload {
        case .inlineChoice(let payload):
            for (idx, item) in payload.items.enumerated() {
                if !item.explanationVi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    map[idx + 1] = item.explanationVi
                }
            }
        case .fillInBlank(let payload):
            for (idx, item) in payload.items.enumerated() {
                if !item.explanationVi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    map[idx + 1] = item.explanationVi
                }
            }
        case .wordOrder(let payload):
            for (idx, item) in payload.items.enumerated() {
                if !item.explanationVi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    map[idx + 1] = item.explanationVi
                }
            }
        default:
            break
        }
        return map
    }
}

// MARK: - Commute-Ready Book Audio Deck Service

@MainActor
@Observable
final class BookAudioPlayerService: NSObject, AVAudioPlayerDelegate {
    // Active Playback Deck
    private(set) var deck: [AudioChunkCard] = []
    private(set) var currentIndex: Int = 0
    private(set) var isPlaying: Bool = false
    private(set) var isWaitingGap: Bool = false
    private(set) var hasActiveSession: Bool = false
    private(set) var currentRepeatIteration: Int = 1

    // Live Scrubber / Progress
    private(set) var chunkElapsedSec: Double = 0
    private(set) var chunkDurationSec: Double = 1
    private(set) var chunkProgress: Double = 0

    // Commute & Loop Settings (persisted)
    var repeatPerCard: CardRepeatCount {
        didSet {
            UserDefaults.standard.set(repeatPerCard.rawValue, forKey: Keys.repeatPerCard)
            if currentRepeatIteration > repeatPerCard.rawValue {
                currentRepeatIteration = 1
            }
        }
    }

    var loopMode: DeckLoopMode {
        didSet {
            UserDefaults.standard.set(loopMode.rawValue, forKey: Keys.loopMode)
        }
    }

    var autoAdvance: Bool {
        didSet {
            UserDefaults.standard.set(autoAdvance, forKey: Keys.autoAdvance)
        }
    }

    var pauseGap: AudioPauseGap {
        didSet {
            UserDefaults.standard.set(pauseGap.rawValue, forKey: Keys.pauseGap)
        }
    }

    var playbackRate: SpeechSpeedPreset {
        didSet {
            UserDefaults.standard.set(playbackRate.rawValue, forKey: Keys.playbackRate)
            if let player = audioPlayer {
                player.rate = Float(playbackRate.rawValue)
            }
            updateNowPlayingInfo()
        }
    }

    var blindListeningMode: Bool {
        didSet {
            UserDefaults.standard.set(blindListeningMode, forKey: Keys.blindMode)
        }
    }

    /// Callback to stop SpeechService (TTS / exercise clip) when book audio begins.
    var onWillStartPlayback: (() -> Void)?

    private var audioPlayer: AVAudioPlayer?
    private var loadedAudioFile: String?
    private var monitorTask: Task<Void, Never>?
    private var gapTask: Task<Void, Never>?
    private var pausedOffsetSec: Double?
    private var wasPlayingBeforeInterruption: Bool = false
    #if os(iOS)
    private var gapBackgroundTaskId: UIBackgroundTaskIdentifier = .invalid
    #endif

    private enum Keys {
        static let repeatPerCard = "book_audio_repeat_per_card"
        static let loopMode = "book_audio_loop_mode"
        static let autoAdvance = "book_audio_auto_advance"
        static let pauseGap = "book_audio_pause_gap"
        static let playbackRate = "book_audio_playback_rate"
        static let blindMode = "book_audio_blind_mode"
        static let lastCardId = "book_audio_last_card_id"
    }

    var currentCard: AudioChunkCard? {
        guard currentIndex >= 0 && currentIndex < deck.count else { return nil }
        return deck[currentIndex]
    }

    var lastSavedCardId: String? {
        UserDefaults.standard.string(forKey: Keys.lastCardId)
    }

    override init() {
        let savedRepeat = UserDefaults.standard.integer(forKey: Keys.repeatPerCard)
        self.repeatPerCard = CardRepeatCount(rawValue: savedRepeat) ?? .x1

        if let rawLoop = UserDefaults.standard.string(forKey: Keys.loopMode),
           let mode = DeckLoopMode(rawValue: rawLoop) {
            self.loopMode = mode
        } else {
            self.loopMode = .loopDeck
        }

        if UserDefaults.standard.object(forKey: Keys.autoAdvance) == nil {
            self.autoAdvance = true
        } else {
            self.autoAdvance = UserDefaults.standard.bool(forKey: Keys.autoAdvance)
        }

        if UserDefaults.standard.object(forKey: Keys.pauseGap) != nil,
           let gap = AudioPauseGap(rawValue: UserDefaults.standard.double(forKey: Keys.pauseGap)) {
            self.pauseGap = gap
        } else {
            self.pauseGap = .short
        }

        let savedRate = UserDefaults.standard.double(forKey: Keys.playbackRate)
        self.playbackRate = SpeechSpeedPreset(rawValue: savedRate) ?? .normal
        self.blindListeningMode = UserDefaults.standard.bool(forKey: Keys.blindMode)

        super.init()
        setupRemoteControlsAndNotifications()
    }

    // MARK: - Resource Lookup

    private var resourceBundle: Bundle {
        #if MAC_PREVIEW
        return .module
        #else
        return .main
        #endif
    }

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

    // MARK: - Deck Loading & Control

    /// Prepares the deck when the Audio tab opens or filter changes while idle.
    func prepareDeckIfIdle(_ cards: [AudioChunkCard]) {
        guard !isPlaying && !isWaitingGap else { return }
        guard !cards.isEmpty else {
            if !hasActiveSession {
                deck = []
                currentIndex = 0
            }
            return
        }

        if let activeId = currentCard?.id, let idx = cards.firstIndex(where: { $0.id == activeId }) {
            deck = cards
            currentIndex = idx
            chunkDurationSec = cards[idx].durationSec
            return
        }

        deck = cards
        if !hasActiveSession,
           let savedId = lastSavedCardId,
           let savedIdx = cards.firstIndex(where: { $0.id == savedId }) {
            currentIndex = savedIdx
        } else {
            currentIndex = 0
        }
        pausedOffsetSec = nil
        chunkElapsedSec = 0
        chunkProgress = 0
        chunkDurationSec = cards[currentIndex].durationSec
        currentRepeatIteration = 1
    }

    /// Loads `cards` as the active playback deck and starts playing from `card` immediately.
    func play(card: AudioChunkCard, in cards: [AudioChunkCard], forceLoopSingle: Bool = false) {
        let targetDeck = cards.isEmpty ? [card] : cards
        let targetIndex = targetDeck.firstIndex(where: { $0.id == card.id }) ?? 0
        deck = targetDeck
        currentIndex = targetIndex
        if forceLoopSingle {
            loopMode = .loopCard
        }
        currentRepeatIteration = 1
        pausedOffsetSec = nil
        startPlayingCurrentCard(fromOffset: 0)
    }

    func togglePlayPause(fallbackCards: [AudioChunkCard] = []) {
        if isPlaying || isWaitingGap {
            pause()
            return
        }

        if deck.isEmpty && !fallbackCards.isEmpty {
            prepareDeckIfIdle(fallbackCards)
        }
        guard currentCard != nil else { return }

        if let offset = pausedOffsetSec {
            startPlayingCurrentCard(fromOffset: offset)
        } else {
            startPlayingCurrentCard(fromOffset: 0)
        }
    }

    func pause() {
        cancelTimers()
        if let card = currentCard, let player = audioPlayer, loadedAudioFile == card.audioFile {
            let elapsed = max(0, player.currentTime - card.startSec)
            pausedOffsetSec = elapsed < card.durationSec - 0.15 ? elapsed : 0
            player.pause()
        }
        isPlaying = false
        isWaitingGap = false
        updateNowPlayingInfo()
    }

    func stop() {
        cancelTimers()
        audioPlayer?.stop()
        audioPlayer = nil
        loadedAudioFile = nil
        isPlaying = false
        isWaitingGap = false
        hasActiveSession = false
        pausedOffsetSec = nil
        chunkElapsedSec = 0
        chunkProgress = 0
        currentRepeatIteration = 1
        clearNowPlayingInfo()
    }

    func replayCurrentCard() {
        guard currentCard != nil else { return }
        pausedOffsetSec = nil
        currentRepeatIteration = 1
        startPlayingCurrentCard(fromOffset: 0)
    }

    func nextCard(autoPlayIfIdle: Bool = false) {
        guard !deck.isEmpty else { return }
        let shouldPlay = isPlaying || isWaitingGap || autoPlayIfIdle
        cancelTimers()
        audioPlayer?.pause()

        if currentIndex + 1 < deck.count {
            currentIndex += 1
        } else {
            currentIndex = 0
        }
        pausedOffsetSec = nil
        currentRepeatIteration = 1
        syncCardMetricsForCurrentIndex()

        if shouldPlay {
            startPlayingCurrentCard(fromOffset: 0)
        } else {
            updateNowPlayingInfo()
        }
    }

    func previousCard(autoPlayIfIdle: Bool = false) {
        guard !deck.isEmpty else { return }
        let shouldPlay = isPlaying || isWaitingGap || autoPlayIfIdle
        // If > 2.2s into a long card, restart current card first (standard podcast/player behavior)
        if chunkElapsedSec > 2.2 && (currentCard?.durationSec ?? 0) > 6.0 {
            replayCurrentCard()
            return
        }

        cancelTimers()
        audioPlayer?.pause()

        if currentIndex > 0 {
            currentIndex -= 1
        } else {
            currentIndex = deck.count - 1
        }
        pausedOffsetSec = nil
        currentRepeatIteration = 1
        syncCardMetricsForCurrentIndex()

        if shouldPlay {
            startPlayingCurrentCard(fromOffset: 0)
        } else {
            updateNowPlayingInfo()
        }
    }

    func seek(toProgress fraction: Double) {
        guard let card = currentCard else { return }
        let clamped = min(0.99, max(0, fraction))
        let offset = clamped * card.durationSec
        chunkElapsedSec = offset
        chunkDurationSec = card.durationSec
        chunkProgress = clamped

        if isPlaying {
            startPlayingCurrentCard(fromOffset: offset)
        } else {
            pausedOffsetSec = offset
            if let player = audioPlayer, loadedAudioFile == card.audioFile {
                player.currentTime = min(player.duration, card.startSec + offset)
            }
            updateNowPlayingInfo()
        }
    }

    // MARK: - Internal Audio Engine

    private func syncCardMetricsForCurrentIndex() {
        guard let card = currentCard else { return }
        chunkElapsedSec = 0
        chunkDurationSec = card.durationSec
        chunkProgress = 0
        UserDefaults.standard.set(card.id, forKey: Keys.lastCardId)
    }

    private func startPlayingCurrentCard(fromOffset offset: Double) {
        guard let card = currentCard else { return }
        guard let url = audioURL(for: card.audioFile) else {
            isPlaying = false
            return
        }

        cancelTimers()
        onWillStartPlayback?()
        configureBackgroundAudioSession()

        do {
            let player: AVAudioPlayer
            if let existing = audioPlayer, loadedAudioFile == card.audioFile {
                player = existing
            } else {
                audioPlayer?.stop()
                let fresh = try AVAudioPlayer(contentsOf: url)
                fresh.delegate = self
                fresh.enableRate = true
                audioPlayer = fresh
                loadedAudioFile = card.audioFile
                player = fresh
            }

            let fileDuration = max(0.2, player.duration)
            let start = max(0, min(card.startSec, fileDuration - 0.1))
            let end = card.isExactChunk
                ? min(fileDuration, max(start + 0.2, card.endSec))
                : fileDuration
            let effectiveDuration = max(0.2, end - start)
            let clampedOffset = max(0, min(offset, max(0, effectiveDuration - 0.08)))

            player.rate = Float(playbackRate.rawValue)
            player.currentTime = start + clampedOffset
            player.prepareToPlay()
            player.play()

            self.hasActiveSession = true
            self.isPlaying = true
            self.isWaitingGap = false
            self.pausedOffsetSec = nil
            self.chunkDurationSec = effectiveDuration
            self.chunkElapsedSec = clampedOffset
            self.chunkProgress = min(1, max(0, clampedOffset / effectiveDuration))
            UserDefaults.standard.set(card.id, forKey: Keys.lastCardId)
            updateNowPlayingInfo()

            startProgressMonitor(cardId: card.id, start: start, end: end, effectiveDuration: effectiveDuration)
        } catch {
            self.isPlaying = false
            self.isWaitingGap = false
        }
    }

    private func startProgressMonitor(cardId: String, start: Double, end: Double, effectiveDuration: Double) {
        monitorTask?.cancel()
        monitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(45))
                guard let self, !Task.isCancelled else { return }
                guard self.isPlaying, !self.isWaitingGap else { return }
                guard self.currentCard?.id == cardId, let player = self.audioPlayer else { return }

                let nowTime = player.currentTime
                let elapsed = max(0, min(effectiveDuration, nowTime - start))
                self.chunkElapsedSec = elapsed
                self.chunkDurationSec = effectiveDuration
                self.chunkProgress = min(1, max(0, elapsed / effectiveDuration))

                if nowTime >= end - 0.035 || !player.isPlaying {
                    self.beginGapBackgroundTask()
                    player.pause()
                    self.chunkElapsedSec = effectiveDuration
                    self.chunkProgress = 1.0
                    self.handleChunkCompleted()
                    return
                }
            }
        }
    }

    private func handleChunkCompleted() {
        monitorTask?.cancel()
        monitorTask = nil
        guard !deck.isEmpty else {
            isPlaying = false
            return
        }

        // 1. Single-card endless loop
        if loopMode == .loopCard {
            scheduleNextPlayback(afterGap: pauseGap.rawValue) { [weak self] in
                guard let self else { return }
                self.currentRepeatIteration += 1
                self.startPlayingCurrentCard(fromOffset: 0)
            }
            return
        }

        // 2. Per-card repeat count (2x / 3x / 5x)
        if currentRepeatIteration < repeatPerCard.rawValue {
            let nextRep = currentRepeatIteration + 1
            scheduleNextPlayback(afterGap: pauseGap.rawValue) { [weak self] in
                guard let self else { return }
                self.currentRepeatIteration = nextRep
                self.startPlayingCurrentCard(fromOffset: 0)
            }
            return
        }

        // 3. Auto-advance disabled -> stop cleanly at end of this card
        guard autoAdvance else {
            isPlaying = false
            isWaitingGap = false
            pausedOffsetSec = 0
            chunkElapsedSec = 0
            chunkProgress = 0
            currentRepeatIteration = 1
            updateNowPlayingInfo()
            return
        }

        // 4. Advance to next card in deck
        if currentIndex + 1 < deck.count {
            let nextIdx = currentIndex + 1
            scheduleNextPlayback(afterGap: pauseGap.rawValue) { [weak self] in
                guard let self, nextIdx < self.deck.count else { return }
                self.currentIndex = nextIdx
                self.currentRepeatIteration = 1
                self.startPlayingCurrentCard(fromOffset: 0)
            }
            return
        }

        // 5. End of deck reached -> loop deck or finish
        if loopMode == .loopDeck {
            scheduleNextPlayback(afterGap: pauseGap.rawValue) { [weak self] in
                guard let self, !self.deck.isEmpty else { return }
                self.currentIndex = 0
                self.currentRepeatIteration = 1
                self.startPlayingCurrentCard(fromOffset: 0)
            }
        } else {
            isPlaying = false
            isWaitingGap = false
            pausedOffsetSec = 0
            chunkElapsedSec = 0
            chunkProgress = 0
            currentRepeatIteration = 1
            updateNowPlayingInfo()
        }
    }

    private func scheduleNextPlayback(afterGap seconds: Double, action: @escaping @MainActor () -> Void) {
        gapTask?.cancel()
        if seconds <= 0.01 {
            action()
            return
        }
        beginGapBackgroundTask()
        isWaitingGap = true
        updateNowPlayingInfo()
        gapTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int((seconds * 1000).rounded())))
            guard let self, !Task.isCancelled, self.isPlaying else {
                self?.endGapBackgroundTask()
                return
            }
            self.isWaitingGap = false
            action()
        }
    }

    private func beginGapBackgroundTask() {
        #if os(iOS)
        guard gapBackgroundTaskId == .invalid else { return }
        gapBackgroundTaskId = UIApplication.shared.beginBackgroundTask(withName: "BookAudioChunkGap") { [weak self] in
            Task { @MainActor in
                self?.endGapBackgroundTask()
            }
        }
        #endif
    }

    private func endGapBackgroundTask() {
        #if os(iOS)
        if gapBackgroundTaskId != .invalid {
            UIApplication.shared.endBackgroundTask(gapBackgroundTaskId)
            gapBackgroundTaskId = .invalid
        }
        #endif
    }

    private func cancelTimers() {
        monitorTask?.cancel()
        monitorTask = nil
        gapTask?.cancel()
        gapTask = nil
        endGapBackgroundTask()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self, self.isPlaying, !self.isWaitingGap else { return }
            self.handleChunkCompleted()
        }
    }

    // MARK: - iOS Background Audio, Lock Screen & AirPods Remote Controls

    private func configureBackgroundAudioSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [])
        try? session.setActive(true)
        #endif
    }

    private func setupRemoteControlsAndNotifications() {
        #if os(iOS)
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if !self.isPlaying {
                    self.togglePlayPause()
                }
            }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.pause()
            }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.togglePlayPause()
            }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.nextCard(autoPlayIfIdle: true)
            }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.previousCard(autoPlayIfIdle: true)
            }
            return .success
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
                return
            }
            let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch type {
                case .began:
                    self.wasPlayingBeforeInterruption = self.isPlaying || self.isWaitingGap
                    if self.wasPlayingBeforeInterruption {
                        self.pause()
                    }
                case .ended:
                    if self.wasPlayingBeforeInterruption && options.contains(.shouldResume) {
                        self.wasPlayingBeforeInterruption = false
                        self.togglePlayPause()
                    } else {
                        self.wasPlayingBeforeInterruption = false
                    }
                @unknown default:
                    break
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let info = notification.userInfo,
                  let reasonRaw = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw),
                  reason == .oldDeviceUnavailable else {
                return
            }
            Task { @MainActor [weak self] in
                self?.pause()
            }
        }
        #endif
    }

    private func updateNowPlayingInfo() {
        #if os(iOS)
        guard let card = currentCard else {
            clearNowPlayingInfo()
            return
        }
        let firstLine = card.linesFr.first ?? card.textFr
        let subtitle = "\(card.shortBadge) · \(card.unitTitleFr)"
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: firstLine,
            MPMediaItemPropertyArtist: subtitle,
            MPMediaItemPropertyAlbumTitle: "Grammaire Active \(card.levelId.uppercased()) · CD Audio",
            MPMediaItemPropertyPlaybackDuration: chunkDurationSec,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: chunkElapsedSec,
            MPNowPlayingInfoPropertyPlaybackRate: (isPlaying && !isWaitingGap) ? playbackRate.rawValue : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: playbackRate.rawValue,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: currentIndex,
            MPNowPlayingInfoPropertyPlaybackQueueCount: deck.count
        ]
        if card.isExactChunk {
            info[MPMediaItemPropertyAlbumTrackNumber] = card.chunkIndex
            info[MPMediaItemPropertyAlbumTrackCount] = card.chunkTotal
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        #endif
    }

    private func clearNowPlayingInfo() {
        #if os(iOS)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        #endif
    }
}
