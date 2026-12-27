import Foundation

// MARK: - CEFR Levels (A1 -> B2)

public enum CEFRLevel: String, Codable, CaseIterable, Identifiable, Sendable, Comparable {
    case a1 = "A1"
    case a2 = "A2"
    case b1 = "B1"
    case b2 = "B2"

    public var id: String { rawValue.lowercased() }

    public var levelId: String { rawValue.lowercased() }

    public var order: Int {
        switch self {
        case .a1: return 1
        case .a2: return 2
        case .b1: return 3
        case .b2: return 4
        }
    }

    public static func < (lhs: CEFRLevel, rhs: CEFRLevel) -> Bool {
        lhs.order < rhs.order
    }

    public init?(levelId: String) {
        self.init(rawValue: levelId.uppercased())
    }
}

// MARK: - Master Catalog (data/catalog.json)

public struct MasterCatalog: Codable, Sendable {
    public let schemaVersion: String
    public let appTitle: String
    public let seriesAuthor: String
    public let levels: [LevelSummary]
    public let concepts: [GrammarConcept]
}

public struct LevelSummary: Codable, Identifiable, Sendable, Hashable {
    public let id: String               // "a1", "a2", "b1", "b2"
    public let code: String             // "A1", "A2", "B1", "B2"
    public let order: Int
    public let bookTitle: String
    public let subtitleFr: String
    public let subtitleVi: String
    public let accentHex: String
    public let manifestResource: String // e.g. "level_a1"
    public let plannedUnitCount: Int
    public let availableUnitIds: [String]

    public var cefr: CEFRLevel {
        CEFRLevel(rawValue: code) ?? .a1
    }
}

public struct GrammarConcept: Codable, Identifiable, Sendable, Hashable {
    public let id: String
    public let order: Int
    public let titleFr: String
    public let titleVi: String
    public let iconSymbol: String
    public let descriptionVi: String
}

// MARK: - Per-Level Manifest (data/levels/<lvl>/level.json)

public struct LevelManifest: Codable, Identifiable, Sendable {
    public var id: String { levelId }
    public let schemaVersion: String
    public let levelId: String
    public let cefrLevel: String
    public let bookTitle: String
    public let author: String
    public let modules: [CurriculumModule]
    public let unitsIndex: [UnitIndexEntry]
    public let autoEvaluation: [AutoEvaluationCriterion]

    public var cefr: CEFRLevel {
        CEFRLevel(rawValue: cefrLevel) ?? .a1
    }
}

public struct CurriculumModule: Codable, Identifiable, Sendable {
    public let id: String
    public let order: Int
    public let titleFr: String
    public let titleVi: String
    public let descriptionVi: String
    public let accentHex: String
}

public struct UnitIndexEntry: Codable, Identifiable, Sendable, Hashable {
    public let id: String
    public let unitNumber: Int
    public let levelId: String
    public let moduleId: String
    public let titleFr: String
    public let titleVi: String
    public let sourcePage: Int
    public let isAvailable: Bool
    public let conceptIds: [String]
    public let prerequisiteUnitIds: [String]
    public let nextInSpiralUnitIds: [String]

    public var cefr: CEFRLevel {
        CEFRLevel(levelId: levelId) ?? .a1
    }

    public var shortCode: String {
        "\(cefr.rawValue) · U\(unitNumber)"
    }
}

public struct AutoEvaluationCriterion: Codable, Identifiable, Sendable {
    public let id: String
    public let order: Int
    public let statementFr: String
    public let statementVi: String
    public let linkedUnitIds: [String]
}

public enum SelfEvaluationLevel: String, Codable, CaseIterable, Sendable {
    case pasEncore = "pas_encore"
    case souvent = "souvent"
    case toujours = "toujours"

    public var labelFr: String {
        switch self {
        case .pasEncore: return "Pas encore"
        case .souvent: return "Souvent"
        case .toujours: return "Toujours"
        }
    }

    public var labelVi: String {
        switch self {
        case .pasEncore: return "Chưa vững"
        case .souvent: return "Khá ổn"
        case .toujours: return "Thành thạo"
        }
    }

    public var scoreWeight: Double {
        switch self {
        case .pasEncore: return 0.0
        case .souvent: return 0.5
        case .toujours: return 1.0
        }
    }
}

// MARK: - Reference Toolbox Models (Shared across A1–B2)

public struct IPASoundsCatalog: Codable, Sendable {
    public let sourcePage: Int
    public let titleFr: String
    public let titleVi: String
    public let categories: [IPACategory]
    public let minimalPairs: [IPAMinimalPairGroup]?
}

public struct IPAMinimalPairGroup: Codable, Identifiable, Sendable, Hashable {
    public let id: String
    public let label: String
    public let titleFr: String
    public let titleVi: String
    public let tipVi: String
    public let items: [IPAMinimalPairItem]
}

public struct IPAMinimalPairItem: Codable, Identifiable, Sendable, Hashable {
    public let id: String
    public let options: [IPAMinimalPairOption]
}

public struct IPAMinimalPairOption: Codable, Identifiable, Sendable, Hashable {
    public var id: String { "\(word)_\(ipa)" }
    public let word: String
    public let ipa: String
    public let targetSound: String
    public let meaningVi: String
}

public struct IPACategory: Codable, Identifiable, Sendable {
    public let id: String
    public let titleFr: String
    public let titleVi: String
    public let sounds: [IPASound]
}

public struct IPASound: Codable, Identifiable, Sendable {
    public let id: String
    public let ipa: String
    public let examples: [String]
    public let tipVi: String
}

public struct ConjugationCatalog: Codable, Sendable {
    public let sourcePages: [Int]
    public let titleFr: String
    public let titleVi: String
    public let verbs: [VerbConjugation]
}

public struct VerbConjugation: Codable, Identifiable, Sendable {
    public var id: String { infinitive }
    public let infinitive: String
    public let group: Int
    public let meaningVi: String
    public let unitRef: Int
    public let present: PresentForms
    public let imperatif: [String]
    public let notesVi: String

    public struct PresentForms: Codable, Sendable {
        public let je: String
        public let tu: String
        public let il: String
        public let nous: String
        public let vous: String
        public let ils: String

        public var orderedRows: [(pronoun: String, form: String)] {
            let isImpersonal = je.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && tu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && nous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && vous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && ils.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if isImpersonal && !il.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return [("il", il)]
            }
            return [
                ("je / j'", je),
                ("tu", tu),
                ("il / elle / on", il),
                ("nous", nous),
                ("vous", vous),
                ("ils / elles", ils)
            ].filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
    }
}

// MARK: - Book CD Audio Transcripts & Chunk Alignment Models

public struct CDTranscriptCatalog: Codable, Sendable {
    public let schemaVersion: String
    public let levelId: String
    public let bookTitle: String
    public let sourcePages: [Int]
    public let tracks: [CDTrack]
    public let ipaAudio: CDIPAAudio?
}

public struct CDIPAAudio: Codable, Sendable, Hashable {
    public let trackNumber: Int
    public let sourceFile: String?
    public let audioFile: String
    public let durationSec: Double?
}

public struct CDTrack: Codable, Identifiable, Sendable, Hashable {
    public var id: String {
        audioFile ?? "track_\(trackNumber)_u\(unitNumber)_ex\(exerciseNumber)"
    }
    public let trackNumber: Int
    public let unitNumber: Int
    public let exerciseNumber: Int
    public let sourcePage: Int
    public let items: [String]
    public let sourceFile: String?
    public let audioFile: String?
    public let durationSec: Double?
    public let itemTimings: [CDTrackItemTiming]?

    public var hasExactChunkTimings: Bool {
        !(itemTimings ?? []).isEmpty
    }

    /// Expands bullet-joined word lists (e.g. "heureuse • bon • grand") into individual clean lines.
    public var expandedTranscriptItems: [String] {
        if items.count == 1, items[0].contains("•") {
            return items[0]
                .components(separatedBy: "•")
                .map { raw -> String in
                    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.replacingOccurrences(
                        of: #"^\d+\.?\s*"#,
                        with: "",
                        options: .regularExpression
                    )
                }
                .filter { !$0.isEmpty }
        }
        return items
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

public struct CDTrackItemTiming: Codable, Identifiable, Sendable, Hashable {
    public var id: Int { itemIndex }
    public let itemIndex: Int
    public let textFr: String
    public let startSec: Double
    public let endSec: Double

    public var durationSec: Double {
        max(0, endSec - startSec)
    }
}
