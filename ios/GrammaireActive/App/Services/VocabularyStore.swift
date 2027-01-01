import Foundation
import Observation
import GrammaireCore

// MARK: - Personal Vocabulary Notebook Models

enum VocabMasteryStage: String, Codable, CaseIterable, Identifiable, Sendable {
    case new = "new"
    case learning = "learning"
    case mastered = "mastered"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .new: return "New"
        case .learning: return "Learning"
        case .mastered: return "Mastered"
        }
    }
}

enum VocabPOSCategory: String, CaseIterable, Identifiable, Sendable {
    case noun
    case verb
    case adjective
    case phrase
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .noun: return "Nouns"
        case .verb: return "Verbs"
        case .adjective: return "Adj"
        case .phrase: return "Phrases"
        case .other: return "Other"
        }
    }
}

struct SavedVocabWord: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var headword: String
    var article: String?
    var gender: String?
    var partOfSpeech: String
    var ipa: String?
    var meaningVi: String
    var formsNote: String?
    var exampleFr: String?
    var exampleVi: String?
    var source: String

    // Smart Lookup Tracking & Context
    var contextUnitCode: String?
    var lookupCount: Int
    var firstLookedUpAt: Date
    var lastLookedUpAt: Date
    var isPinned: Bool
    var isManuallyMastered: Bool

    // Dedicated Vocabulary SM-2 State
    var easeFactor: Double
    var intervalDays: Int
    var repetitions: Int
    var lapses: Int
    var nextReviewDate: Date
    var lastReviewedAt: Date?

    var displayFrench: String {
        guard let art = article, !art.isEmpty else { return headword }
        if art.hasSuffix("'") || art.hasSuffix("’") {
            return "\(art)\(headword)"
        }
        return "\(art) \(headword)"
    }

    var normalizedArticle: String? {
        guard let raw = article?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty else { return nil }
        let cleaned = raw.replacingOccurrences(of: "’", with: "'")
        if ["le", "la", "l'", "les"].contains(cleaned) {
            return cleaned
        }
        return nil
    }

    var isNounWithArticle: Bool {
        normalizedArticle != nil
    }

    var isFeminine: Bool {
        if let g = gender?.lowercased(), g.contains("f") && !g.contains("m") {
            return true
        }
        return normalizedArticle == "la"
    }

    var isMasculine: Bool {
        if let g = gender?.lowercased(), g.contains("m") && !g.contains("f") {
            return true
        }
        return normalizedArticle == "le"
    }

    var posCategory: VocabPOSCategory {
        let p = partOfSpeech.lowercased()
        if p.contains("nom") || p.contains("noun") { return .noun }
        if p.contains("verb") { return .verb }
        if p.contains("adj") { return .adjective }
        if p.contains("phrase") || p.contains("expr") || headword.contains(" ") { return .phrase }
        return .other
    }

    var masteryStage: VocabMasteryStage {
        if isManuallyMastered || (repetitions >= 3 && intervalDays >= 14) {
            return .mastered
        }
        if repetitions > 0 || lastReviewedAt != nil {
            return .learning
        }
        return .new
    }

    var isDueForReview: Bool {
        !isManuallyMastered && nextReviewDate <= Date()
    }

    var isFrequentlyForgotten: Bool {
        lookupCount >= 2 || lapses >= 2
    }

    var genderPalette: DomainPalette {
        if isFeminine { return .rose }
        if isMasculine { return .blue }
        switch posCategory {
        case .verb: return .violet
        case .phrase: return .teal
        case .adjective: return .amber
        default: return .indigo
        }
    }

    var srsState: SRSScheduleState {
        SRSScheduleState(
            easeFactor: easeFactor,
            intervalDays: intervalDays,
            repetitions: repetitions,
            lapses: lapses,
            nextReviewDate: nextReviewDate
        )
    }

    static func canonicalId(for entry: DictionaryEntry) -> String {
        let slug = DictionaryMatcher.normalize(entry.headword)
            .replacingOccurrences(of: #"\s+"#, with: "_", options: .regularExpression)
            .prefix(48)
        return "vocab_\(slug)"
    }
}

// MARK: - Persistent Personal Vocabulary Store (iOS & macOS)

@MainActor
@Observable
final class VocabularyStore {
    var words: [SavedVocabWord] = []

    private var hasLoadedFromDisk = false

    init() {
        loadFromDisk()
    }

    private var storageFileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("GrammaireActive", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("vocab_notebook.json")
    }

    // MARK: - Live Stats

    var dueWords: [SavedVocabWord] {
        let now = Date()
        return words
            .filter { !$0.isManuallyMastered && $0.nextReviewDate <= now }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
                if lhs.isFrequentlyForgotten != rhs.isFrequentlyForgotten { return lhs.isFrequentlyForgotten }
                return lhs.nextReviewDate < rhs.nextReviewDate
            }
    }

    var dueCount: Int { dueWords.count }
    var masteredCount: Int { words.filter { $0.masteryStage == .mastered }.count }
    var learningCount: Int { words.filter { $0.masteryStage == .learning }.count }
    var newCount: Int { words.filter { $0.masteryStage == .new }.count }
    var frequentCount: Int { words.filter(\.isFrequentlyForgotten).count }
    var pinnedCount: Int { words.filter(\.isPinned).count }

    func contains(_ entry: DictionaryEntry) -> Bool {
        let id = SavedVocabWord.canonicalId(for: entry)
        return words.contains(where: { $0.id == id })
    }

    // MARK: - Capture & Enrichment

    @discardableResult
    func recordLookup(
        _ entry: DictionaryEntry,
        contextUnitCode: String? = nil,
        pinIfNew: Bool = false
    ) -> SavedVocabWord {
        let now = Date()
        let id = SavedVocabWord.canonicalId(for: entry)

        if let idx = words.firstIndex(where: { $0.id == id }) {
            var existing = words[idx]
            existing.lookupCount += 1
            existing.lastLookedUpAt = now
            if let code = contextUnitCode, !code.isEmpty, existing.contextUnitCode == nil {
                existing.contextUnitCode = code
            }
            if pinIfNew {
                existing.isPinned = true
            }
            // Enrich missing metadata if the newer entry (e.g. Gemini) has richer fields
            if (existing.article ?? "").isEmpty, let art = entry.article, !art.isEmpty {
                existing.article = art
            }
            if (existing.gender ?? "").isEmpty, let g = entry.gender, !g.isEmpty {
                existing.gender = g
            }
            if (existing.ipa ?? "").isEmpty, let ipa = entry.ipa, !ipa.isEmpty {
                existing.ipa = ipa
            }
            if (existing.formsNote ?? "").isEmpty, let forms = entry.formsNote, !forms.isEmpty {
                existing.formsNote = forms
            }
            if (existing.exampleFr ?? "").isEmpty, let ex = entry.exampleFr, !ex.isEmpty {
                existing.exampleFr = ex
                existing.exampleVi = entry.exampleVi
            }
            if entry.source == "gemini" && !entry.meaningVi.isEmpty {
                existing.meaningVi = entry.meaningVi
                existing.source = "gemini"
            }
            // If user looked up a previously "mastered" word again, gently bring it back to due review!
            if existing.isManuallyMastered || existing.masteryStage == .mastered {
                existing.isManuallyMastered = false
                existing.nextReviewDate = now
            }
            words[idx] = existing
            sortAndSave()
            return existing
        }

        let fresh = SavedVocabWord(
            id: id,
            headword: entry.headword.trimmingCharacters(in: .whitespacesAndNewlines),
            article: entry.article,
            gender: entry.gender,
            partOfSpeech: entry.partOfSpeech,
            ipa: entry.ipa,
            meaningVi: entry.meaningVi,
            formsNote: entry.formsNote,
            exampleFr: entry.exampleFr,
            exampleVi: entry.exampleVi,
            source: entry.source ?? "offline",
            contextUnitCode: contextUnitCode,
            lookupCount: 1,
            firstLookedUpAt: now,
            lastLookedUpAt: now,
            isPinned: pinIfNew,
            isManuallyMastered: false,
            easeFactor: 2.5,
            intervalDays: 0,
            repetitions: 0,
            lapses: 0,
            nextReviewDate: now,
            lastReviewedAt: nil
        )
        words.insert(fresh, at: 0)
        sortAndSave()
        return fresh
    }

    private let migrationDoneKey = "vocab_notebook_legacy_seeded_v1"

    /// One-time migration helper so previously cached Gemini AI lookups & dictionary SRS cards
    /// immediately populate the dedicated Vocab Notebook on first launch only.
    func seedFromExistingHistoryIfNeeded(
        cachedAIEntries: [DictionaryEntry],
        legacyDictionarySRSCards: [SRSCardRecord]
    ) {
        if UserDefaults.standard.bool(forKey: migrationDoneKey) {
            return
        }
        // If vocab_notebook.json already exists on disk (even if emptied by user),
        // never resurrect deleted words from legacy caches.
        if let url = storageFileURL, FileManager.default.fileExists(atPath: url.path) {
            UserDefaults.standard.set(true, forKey: migrationDoneKey)
            return
        }

        var didAdd = false
        for entry in cachedAIEntries {
            let id = SavedVocabWord.canonicalId(for: entry)
            if !words.contains(where: { $0.id == id }) {
                _ = recordLookup(entry)
                didAdd = true
            }
        }
        for card in legacyDictionarySRSCards where card.exerciseId == "dictionary_quick" {
            let rawFr = card.expectedAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawFr.isEmpty else { continue }
            let parts = splitArticleAndHeadword(rawFr)
            let entry = DictionaryEntry(
                id: card.itemId,
                headword: parts.headword,
                article: parts.article,
                gender: parts.article == "la" ? "f." : (parts.article == "le" ? "m." : nil),
                partOfSpeech: card.grammarTag.replacingOccurrences(of: "vocabulary_", with: ""),
                ipa: nil,
                meaningVi: card.promptFr.replacingOccurrences(of: #"\s*\([^)]*\)$"#, with: "", options: .regularExpression),
                formsNote: card.explanationVi,
                exampleFr: nil,
                exampleVi: nil,
                source: "offline"
            )
            let id = SavedVocabWord.canonicalId(for: entry)
            if !words.contains(where: { $0.id == id }) {
                var saved = recordLookup(entry)
                saved.easeFactor = card.easeFactor
                saved.intervalDays = card.intervalDays
                saved.repetitions = card.repetitions
                saved.lapses = card.lapses
                saved.nextReviewDate = card.nextReviewDate
                saved.lastReviewedAt = card.lastReviewedAt
                if let idx = words.firstIndex(where: { $0.id == saved.id }) {
                    words[idx] = saved
                }
                didAdd = true
            }
        }
        UserDefaults.standard.set(true, forKey: migrationDoneKey)
        if didAdd {
            sortAndSave()
        }
    }

    private func splitArticleAndHeadword(_ phrase: String) -> (article: String?, headword: String) {
        let lower = phrase.lowercased()
        for prefix in ["l'", "l’"] {
            if lower.hasPrefix(prefix), phrase.count > prefix.count {
                return ("l'", String(phrase.dropFirst(prefix.count)))
            }
        }
        for prefix in ["le ", "la ", "les "] {
            if lower.hasPrefix(prefix), phrase.count > prefix.count {
                let art = String(prefix.dropLast())
                return (art, String(phrase.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces))
            }
        }
        return (nil, phrase)
    }

    // MARK: - Review & Management Actions

    func applyReview(wordId: String, quality: SRSReviewQuality, now: Date = Date()) {
        guard let idx = words.firstIndex(where: { $0.id == wordId }) else { return }
        var word = words[idx]
        let updated = SRSEngine.nextState(from: word.srsState, quality: quality, now: now)
        word.easeFactor = updated.easeFactor
        word.intervalDays = updated.intervalDays
        word.repetitions = updated.repetitions
        word.lapses = updated.lapses
        word.nextReviewDate = updated.nextReviewDate
        word.lastReviewedAt = now
        word.isManuallyMastered = false
        words[idx] = word
        saveToDisk()
    }

    func togglePin(wordId: String) {
        guard let idx = words.firstIndex(where: { $0.id == wordId }) else { return }
        words[idx].isPinned.toggle()
        sortAndSave()
    }

    func toggleMastered(wordId: String) {
        guard let idx = words.firstIndex(where: { $0.id == wordId }) else { return }
        var word = words[idx]
        if word.masteryStage == .mastered {
            word.isManuallyMastered = false
            word.repetitions = 1
            word.intervalDays = 1
            word.nextReviewDate = Date()
        } else {
            word.isManuallyMastered = true
        }
        words[idx] = word
        saveToDisk()
    }

    @discardableResult
    func remove(_ entry: DictionaryEntry) -> SavedVocabWord? {
        removeWord(wordId: SavedVocabWord.canonicalId(for: entry))
    }

    @discardableResult
    func removeWord(wordId: String) -> SavedVocabWord? {
        guard let idx = words.firstIndex(where: { $0.id == wordId }) else { return nil }
        let removed = words.remove(at: idx)
        saveToDisk()
        return removed
    }

    func restoreWord(_ word: SavedVocabWord) {
        words.removeAll { $0.id == word.id }
        words.insert(word, at: 0)
        sortAndSave()
    }

    func replaceAll(_ newWords: [SavedVocabWord]) {
        UserDefaults.standard.set(true, forKey: migrationDoneKey)
        words = newWords
        sortAndSave()
    }

    func resetAll() {
        UserDefaults.standard.set(true, forKey: migrationDoneKey)
        words.removeAll()
        saveToDisk()
    }

    // MARK: - Persistence

    private func sortAndSave() {
        words.sort { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.lastLookedUpAt > rhs.lastLookedUpAt
        }
        saveToDisk()
    }

    private func saveToDisk() {
        guard let url = storageFileURL else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(words) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func loadFromDisk() {
        guard !hasLoadedFromDisk else { return }
        hasLoadedFromDisk = true
        guard let url = storageFileURL,
              let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([SavedVocabWord].self, from: data) {
            self.words = decoded
        }
    }
}
