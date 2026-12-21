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

@MainActor
@Observable
final class LocalProgressStore {
    var progressRecords: [UnitProgressRecord] = []
    var attempts: [ExerciseAttemptRecord] = []
    var srsCards: [SRSCardRecord] = []
    var evalRecords: [AutoEvaluationRecord] = []

    func insert(_ record: UnitProgressRecord) {
        progressRecords.removeAll { $0.unitId == record.unitId }
        progressRecords.append(record)
    }

    func insert(_ attempt: ExerciseAttemptRecord) {
        attempts.append(attempt)
    }

    func insert(_ card: SRSCardRecord) {
        srsCards.removeAll { $0.itemId == card.itemId }
        srsCards.append(card)
    }

    func insert(_ eval: AutoEvaluationRecord) {
        evalRecords.removeAll { $0.criterionId == eval.criterionId }
        evalRecords.append(eval)
    }

    func save() throws {}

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
    }

    func resetAll() {
        progressRecords.removeAll()
        attempts.removeAll()
        srsCards.removeAll()
        evalRecords.removeAll()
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
