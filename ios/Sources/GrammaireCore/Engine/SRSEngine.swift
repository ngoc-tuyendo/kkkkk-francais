import Foundation

/// Pure-Swift SM-2 Spaced Repetition scheduler for grammar mistake review cards.
public struct SRSScheduleState: Codable, Sendable, Equatable {
    public let easeFactor: Double
    public let intervalDays: Int
    public let repetitions: Int
    public let lapses: Int
    public let nextReviewDate: Date

    public init(
        easeFactor: Double = 2.5,
        intervalDays: Int = 1,
        repetitions: Int = 0,
        lapses: Int = 0,
        nextReviewDate: Date = Date()
    ) {
        self.easeFactor = easeFactor
        self.intervalDays = intervalDays
        self.repetitions = repetitions
        self.lapses = lapses
        self.nextReviewDate = nextReviewDate
    }
}

public enum SRSReviewQuality: Int, Sendable {
    case again = 1      // Incorrect
    case hard = 3       // Correct with accent warning or hesitation
    case good = 4       // Correct
    case easy = 5       // Instant mastery
}

public enum SRSEngine {
    public static func nextState(
        from current: SRSScheduleState,
        quality: SRSReviewQuality,
        now: Date = Date()
    ) -> SRSScheduleState {
        let q = Double(quality.rawValue)
        var ef = current.easeFactor + (0.1 - (5.0 - q) * (0.08 + (5.0 - q) * 0.02))
        ef = max(1.3, ef)

        let newReps: Int
        let newInterval: Int
        let newLapses: Int

        if quality.rawValue < 3 {
            newReps = 0
            newInterval = 1
            newLapses = current.lapses + 1
        } else {
            newReps = current.repetitions + 1
            newLapses = current.lapses
            switch newReps {
            case 1:
                newInterval = 1
            case 2:
                newInterval = 6
            default:
                newInterval = max(1, Int((Double(current.intervalDays) * ef).rounded()))
            }
        }

        let nextDate = Calendar.current.date(byAdding: .day, value: newInterval, to: now) ?? now.addingTimeInterval(Double(newInterval) * 86400)

        return SRSScheduleState(
            easeFactor: (ef * 100).rounded() / 100,
            intervalDays: newInterval,
            repetitions: newReps,
            lapses: newLapses,
            nextReviewDate: nextDate
        )
    }
}
