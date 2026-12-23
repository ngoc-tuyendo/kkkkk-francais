import Foundation
import Observation
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

#if MAC_PREVIEW

// MARK: - macOS Preview In-Memory / JSON-Persisted Store (mirrors SwiftData API)

@Observable
final class UnitProgressRecord: Identifiable {
    var id: String { unitId }
    var unitId: String
    var levelId: String
    var theoryCompleted: Bool
    var completedExerciseIds: [String]
    var totalExercises: Int
    var bestAccuracy: Double
    var xpEarned: Int
    var lastStudiedAt: Date

    init(
        unitId: String,
        levelId: String = "a1",
        theoryCompleted: Bool = false,
        completedExerciseIds: [String] = [],
        totalExercises: Int = 0,
        bestAccuracy: Double = 0,
        xpEarned: Int = 0,
        lastStudiedAt: Date = Date()
    ) {
        self.unitId = unitId
        self.levelId = levelId
        self.theoryCompleted = theoryCompleted
        self.completedExerciseIds = completedExerciseIds
        self.totalExercises = totalExercises
        self.bestAccuracy = bestAccuracy
        self.xpEarned = xpEarned
        self.lastStudiedAt = lastStudiedAt
    }
}

@Observable
final class ExerciseAttemptRecord: Identifiable {
    var id: UUID
    var levelId: String
    var unitId: String
    var exerciseId: String
    var itemId: String
    var grammarTag: String
    var userAnswer: String
    var gradeStatusRaw: String
    var attemptedAt: Date

    init(
        levelId: String = "a1",
        unitId: String,
        exerciseId: String,
        itemId: String,
        grammarTag: String,
        userAnswer: String,
        status: GradeStatus,
        attemptedAt: Date = Date()
    ) {
        self.id = UUID()
        self.levelId = levelId
        self.unitId = unitId
        self.exerciseId = exerciseId
        self.itemId = itemId
        self.grammarTag = grammarTag
        self.userAnswer = userAnswer
        self.gradeStatusRaw = status.rawValue
        self.attemptedAt = attemptedAt
    }
}

@Observable
final class SRSCardRecord: Identifiable {
    var id: String { itemId }
    var itemId: String
    var levelId: String
    var unitId: String
    var exerciseId: String
    var grammarTag: String
    var promptFr: String
    var expectedAnswer: String
    var explanationVi: String
    var easeFactor: Double
    var intervalDays: Int
    var repetitions: Int
    var lapses: Int
    var nextReviewDate: Date
    var lastReviewedAt: Date?

    init(
        itemId: String,
        levelId: String = "a1",
        unitId: String,
        exerciseId: String,
        grammarTag: String,
        promptFr: String,
        expectedAnswer: String,
        explanationVi: String,
        nextReviewDate: Date = Date()
    ) {
        self.itemId = itemId
        self.levelId = levelId
        self.unitId = unitId
        self.exerciseId = exerciseId
        self.grammarTag = grammarTag
        self.promptFr = promptFr
        self.expectedAnswer = expectedAnswer
        self.explanationVi = explanationVi
        self.easeFactor = 2.5
        self.intervalDays = 1
        self.repetitions = 0
        self.lapses = 0
        self.nextReviewDate = nextReviewDate
    }

    func applyReview(quality: SRSReviewQuality, now: Date = Date()) {
        let current = SRSScheduleState(
            easeFactor: easeFactor,
            intervalDays: intervalDays,
            repetitions: repetitions,
            lapses: lapses,
            nextReviewDate: nextReviewDate
        )
        let updated = SRSEngine.nextState(from: current, quality: quality, now: now)
        self.easeFactor = updated.easeFactor
        self.intervalDays = updated.intervalDays
        self.repetitions = updated.repetitions
        self.lapses = updated.lapses
        self.nextReviewDate = updated.nextReviewDate
        self.lastReviewedAt = now
    }
}

@Observable
final class AutoEvaluationRecord: Identifiable {
    var id: String { criterionId }
    var criterionId: String
    var levelId: String
    var levelRaw: String
    var updatedAt: Date

    init(
        criterionId: String,
        levelId: String = "a1",
        level: SelfEvaluationLevel = .pasEncore,
        updatedAt: Date = Date()
    ) {
        self.criterionId = criterionId
        self.levelId = levelId
        self.levelRaw = level.rawValue
        self.updatedAt = updatedAt
    }

    var level: SelfEvaluationLevel {
        get { SelfEvaluationLevel(rawValue: levelRaw) ?? .pasEncore }
        set {
            levelRaw = newValue.rawValue
            updatedAt = Date()
        }
    }
}

struct LocalProgressBackup {
    let progressRecords: [UnitProgressRecord]
    let attempts: [ExerciseAttemptRecord]
    let srsCards: [SRSCardRecord]
    let evalRecords: [AutoEvaluationRecord]
}

private struct LocalProgressDiskSnapshot: Codable {
    struct AttemptSnapshot: Codable {
        let id: UUID
        let levelId: String
        let unitId: String
        let exerciseId: String
        let itemId: String
        let grammarTag: String
        let userAnswer: String
        let gradeStatusRaw: String
        let attemptedAt: Date
    }

    let schemaVersion: Int
    let savedAt: Date
    let progressRecords: [AppBackupPayload.UnitProgressSnapshot]
    let attempts: [AttemptSnapshot]
    let srsCards: [AppBackupPayload.SRSCardSnapshot]
    let evalRecords: [AppBackupPayload.AutoEvalSnapshot]
}

@MainActor
@Observable
final class LocalProgressStore {
    var progressRecords: [UnitProgressRecord] = []
    var attempts: [ExerciseAttemptRecord] = []
    var srsCards: [SRSCardRecord] = []
    var evalRecords: [AutoEvaluationRecord] = []

    private let maxPersistedAttempts = 2000

    init() {
        loadFromDisk()
    }

    private var storageFileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("GrammaireActive", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("local_progress.json")
    }

    func insert(_ record: UnitProgressRecord) {
        progressRecords.removeAll { $0.unitId == record.unitId }
        progressRecords.append(record)
        try? save()
    }

    func insert(_ attempt: ExerciseAttemptRecord) {
        attempts.append(attempt)
        if attempts.count > maxPersistedAttempts {
            attempts = Array(attempts.suffix(maxPersistedAttempts))
        }
        try? save()
    }

    func insert(_ card: SRSCardRecord) {
        srsCards.removeAll { $0.itemId == card.itemId }
        srsCards.append(card)
        try? save()
    }

    func delete(_ card: SRSCardRecord) {
        srsCards.removeAll { $0.itemId == card.itemId }
        try? save()
    }

    func insert(_ eval: AutoEvaluationRecord) {
        evalRecords.removeAll { $0.criterionId == eval.criterionId }
        evalRecords.append(eval)
        try? save()
    }

    func save() throws {
        guard let url = storageFileURL else { return }
        let snapshot = LocalProgressDiskSnapshot(
            schemaVersion: 1,
            savedAt: Date(),
            progressRecords: progressRecords.map {
                AppBackupPayload.UnitProgressSnapshot(
                    unitId: $0.unitId,
                    levelId: $0.levelId,
                    theoryCompleted: $0.theoryCompleted,
                    completedExerciseIds: $0.completedExerciseIds,
                    totalExercises: $0.totalExercises,
                    bestAccuracy: $0.bestAccuracy,
                    xpEarned: $0.xpEarned,
                    lastStudiedAt: $0.lastStudiedAt
                )
            },
            attempts: attempts.suffix(maxPersistedAttempts).map {
                LocalProgressDiskSnapshot.AttemptSnapshot(
                    id: $0.id,
                    levelId: $0.levelId,
                    unitId: $0.unitId,
                    exerciseId: $0.exerciseId,
                    itemId: $0.itemId,
                    grammarTag: $0.grammarTag,
                    userAnswer: $0.userAnswer,
                    gradeStatusRaw: $0.gradeStatusRaw,
                    attemptedAt: $0.attemptedAt
                )
            },
            srsCards: srsCards.map {
                AppBackupPayload.SRSCardSnapshot(
                    itemId: $0.itemId,
                    levelId: $0.levelId,
                    unitId: $0.unitId,
                    exerciseId: $0.exerciseId,
                    grammarTag: $0.grammarTag,
                    promptFr: $0.promptFr,
                    expectedAnswer: $0.expectedAnswer,
                    explanationVi: $0.explanationVi,
                    easeFactor: $0.easeFactor,
                    intervalDays: $0.intervalDays,
                    repetitions: $0.repetitions,
                    lapses: $0.lapses,
                    nextReviewDate: $0.nextReviewDate,
                    lastReviewedAt: $0.lastReviewedAt
                )
            },
            evalRecords: evalRecords.map {
                AppBackupPayload.AutoEvalSnapshot(
                    criterionId: $0.criterionId,
                    levelId: $0.levelId,
                    levelRaw: $0.levelRaw,
                    updatedAt: $0.updatedAt
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snapshot)
        try data.write(to: url, options: .atomic)
    }

    private func loadFromDisk() {
        guard let url = storageFileURL,
              let data = try? Data(contentsOf: url) else { return }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(LocalProgressDiskSnapshot.self, from: data) else {
            return
        }

        self.progressRecords = snapshot.progressRecords.map { snap in
            UnitProgressRecord(
                unitId: snap.unitId,
                levelId: snap.levelId,
                theoryCompleted: snap.theoryCompleted,
                completedExerciseIds: snap.completedExerciseIds,
                totalExercises: snap.totalExercises,
                bestAccuracy: snap.bestAccuracy,
                xpEarned: snap.xpEarned,
                lastStudiedAt: snap.lastStudiedAt
            )
        }

        self.attempts = snapshot.attempts.map { snap in
            let rec = ExerciseAttemptRecord(
                levelId: snap.levelId,
                unitId: snap.unitId,
                exerciseId: snap.exerciseId,
                itemId: snap.itemId,
                grammarTag: snap.grammarTag,
                userAnswer: snap.userAnswer,
                status: GradeStatus(rawValue: snap.gradeStatusRaw) ?? .incorrect,
                attemptedAt: snap.attemptedAt
            )
            rec.id = snap.id
            return rec
        }

        self.srsCards = snapshot.srsCards.map { snap in
            let card = SRSCardRecord(
                itemId: snap.itemId,
                levelId: snap.levelId,
                unitId: snap.unitId,
                exerciseId: snap.exerciseId,
                grammarTag: snap.grammarTag,
                promptFr: snap.promptFr,
                expectedAnswer: snap.expectedAnswer,
                explanationVi: snap.explanationVi,
                nextReviewDate: snap.nextReviewDate
            )
            card.easeFactor = snap.easeFactor
            card.intervalDays = snap.intervalDays
            card.repetitions = snap.repetitions
            card.lapses = snap.lapses
            card.lastReviewedAt = snap.lastReviewedAt
            return card
        }

        self.evalRecords = snapshot.evalRecords.map { snap in
            AutoEvaluationRecord(
                criterionId: snap.criterionId,
                levelId: snap.levelId,
                level: SelfEvaluationLevel(rawValue: snap.levelRaw) ?? .pasEncore,
                updatedAt: snap.updatedAt
            )
        }
    }

    func captureBackup() -> LocalProgressBackup {
        LocalProgressBackup(
            progressRecords: progressRecords,
            attempts: attempts,
            srsCards: srsCards,
            evalRecords: evalRecords
        )
    }

    func restoreBackup(_ backup: LocalProgressBackup) {
        progressRecords = backup.progressRecords
        attempts = backup.attempts
        srsCards = backup.srsCards
        evalRecords = backup.evalRecords
        try? save()
    }

    func resetAll() {
        progressRecords.removeAll()
        attempts.removeAll()
        srsCards.removeAll()
        evalRecords.removeAll()
        try? save()
    }
}

#else

// MARK: - iOS SwiftData Persistent Models (Multi-Level A1–B2)

@Model
final class UnitProgressRecord {
    @Attribute(.unique) var unitId: String
    var levelId: String
    var theoryCompleted: Bool
    var completedExerciseIds: [String]
    var totalExercises: Int
    var bestAccuracy: Double
    var xpEarned: Int
    var lastStudiedAt: Date

    init(
        unitId: String,
        levelId: String = "a1",
        theoryCompleted: Bool = false,
        completedExerciseIds: [String] = [],
        totalExercises: Int = 0,
        bestAccuracy: Double = 0,
        xpEarned: Int = 0,
        lastStudiedAt: Date = Date()
    ) {
        self.unitId = unitId
        self.levelId = levelId
        self.theoryCompleted = theoryCompleted
        self.completedExerciseIds = completedExerciseIds
        self.totalExercises = totalExercises
        self.bestAccuracy = bestAccuracy
        self.xpEarned = xpEarned
        self.lastStudiedAt = lastStudiedAt
    }
}

@Model
final class ExerciseAttemptRecord {
    var id: UUID
    var levelId: String
    var unitId: String
    var exerciseId: String
    var itemId: String
    var grammarTag: String
    var userAnswer: String
    var gradeStatusRaw: String
    var attemptedAt: Date

    init(
        levelId: String = "a1",
        unitId: String,
        exerciseId: String,
        itemId: String,
        grammarTag: String,
        userAnswer: String,
        status: GradeStatus,
        attemptedAt: Date = Date()
    ) {
        self.id = UUID()
        self.levelId = levelId
        self.unitId = unitId
        self.exerciseId = exerciseId
        self.itemId = itemId
        self.grammarTag = grammarTag
        self.userAnswer = userAnswer
        self.gradeStatusRaw = status.rawValue
        self.attemptedAt = attemptedAt
    }
}

@Model
final class SRSCardRecord {
    @Attribute(.unique) var itemId: String
    var levelId: String
    var unitId: String
    var exerciseId: String
    var grammarTag: String
    var promptFr: String
    var expectedAnswer: String
    var explanationVi: String
    var easeFactor: Double
    var intervalDays: Int
    var repetitions: Int
    var lapses: Int
    var nextReviewDate: Date
    var lastReviewedAt: Date?

    init(
        itemId: String,
        levelId: String = "a1",
        unitId: String,
        exerciseId: String,
        grammarTag: String,
        promptFr: String,
        expectedAnswer: String,
        explanationVi: String,
        nextReviewDate: Date = Date()
    ) {
        self.itemId = itemId
        self.levelId = levelId
        self.unitId = unitId
        self.exerciseId = exerciseId
        self.grammarTag = grammarTag
        self.promptFr = promptFr
        self.expectedAnswer = expectedAnswer
        self.explanationVi = explanationVi
        self.easeFactor = 2.5
        self.intervalDays = 1
        self.repetitions = 0
        self.lapses = 0
        self.nextReviewDate = nextReviewDate
    }

    func applyReview(quality: SRSReviewQuality, now: Date = Date()) {
        let current = SRSScheduleState(
            easeFactor: easeFactor,
            intervalDays: intervalDays,
            repetitions: repetitions,
            lapses: lapses,
            nextReviewDate: nextReviewDate
        )
        let updated = SRSEngine.nextState(from: current, quality: quality, now: now)
        self.easeFactor = updated.easeFactor
        self.intervalDays = updated.intervalDays
        self.repetitions = updated.repetitions
        self.lapses = updated.lapses
        self.nextReviewDate = updated.nextReviewDate
        self.lastReviewedAt = now
    }
}

@Model
final class AutoEvaluationRecord {
    @Attribute(.unique) var criterionId: String
    var levelId: String
    var levelRaw: String
    var updatedAt: Date

    init(
        criterionId: String,
        levelId: String = "a1",
        level: SelfEvaluationLevel = .pasEncore,
        updatedAt: Date = Date()
    ) {
        self.criterionId = criterionId
        self.levelId = levelId
        self.levelRaw = level.rawValue
        self.updatedAt = updatedAt
    }

    var level: SelfEvaluationLevel {
        get { SelfEvaluationLevel(rawValue: levelRaw) ?? .pasEncore }
        set {
            levelRaw = newValue.rawValue
            updatedAt = Date()
        }
    }
}

#endif

// MARK: - Portable JSON Backup Payload (iOS & macOS)

struct AppBackupPayload: Codable {
    struct ProfileSnapshot: Codable {
        let userName: String
        let avatarBase64: String?
        let themeRaw: String
        let speechSpeed: Double
        let preferredVoiceId: String
        let showFloatingDictionary: Bool
        let speechEngineRaw: String?
        let geminiVoiceName: String?

        init(
            userName: String,
            avatarBase64: String?,
            themeRaw: String,
            speechSpeed: Double,
            preferredVoiceId: String,
            showFloatingDictionary: Bool,
            speechEngineRaw: String? = nil,
            geminiVoiceName: String? = nil
        ) {
            self.userName = userName
            self.avatarBase64 = avatarBase64
            self.themeRaw = themeRaw
            self.speechSpeed = speechSpeed
            self.preferredVoiceId = preferredVoiceId
            self.showFloatingDictionary = showFloatingDictionary
            self.speechEngineRaw = speechEngineRaw
            self.geminiVoiceName = geminiVoiceName
        }
    }

    struct UnitProgressSnapshot: Codable {
        let unitId: String
        let levelId: String
        let theoryCompleted: Bool
        let completedExerciseIds: [String]
        let totalExercises: Int
        let bestAccuracy: Double
        let xpEarned: Int
        let lastStudiedAt: Date
    }

    struct SRSCardSnapshot: Codable {
        let itemId: String
        let levelId: String
        let unitId: String
        let exerciseId: String
        let grammarTag: String
        let promptFr: String
        let expectedAnswer: String
        let explanationVi: String
        let easeFactor: Double
        let intervalDays: Int
        let repetitions: Int
        let lapses: Int
        let nextReviewDate: Date
        let lastReviewedAt: Date?
    }

    struct AutoEvalSnapshot: Codable {
        let criterionId: String
        let levelId: String
        let levelRaw: String
        let updatedAt: Date
    }

    let schemaVersion: Int
    let exportedAt: Date
    let profile: ProfileSnapshot
    let progressRecords: [UnitProgressSnapshot]
    let srsCards: [SRSCardSnapshot]
    let evalRecords: [AutoEvalSnapshot]
    let cachedDictionary: [DictionaryEntry]
    let savedVocab: [SavedVocabWord]?

    init(
        schemaVersion: Int,
        exportedAt: Date,
        profile: ProfileSnapshot,
        progressRecords: [UnitProgressSnapshot],
        srsCards: [SRSCardSnapshot],
        evalRecords: [AutoEvalSnapshot],
        cachedDictionary: [DictionaryEntry],
        savedVocab: [SavedVocabWord]? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.profile = profile
        self.progressRecords = progressRecords
        self.srsCards = srsCards
        self.evalRecords = evalRecords
        self.cachedDictionary = cachedDictionary
        self.savedVocab = savedVocab
    }

    static func encode(_ payload: AppBackupPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(payload)
    }

    static func decode(from data: Data) throws -> AppBackupPayload {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AppBackupPayload.self, from: data)
    }

    static func defaultFilename(date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return "grammaire-active-backup-\(fmt.string(from: date)).json"
    }
}
