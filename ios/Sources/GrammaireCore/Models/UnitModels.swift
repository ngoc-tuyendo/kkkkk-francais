import Foundation

public struct GrammarUnit: Codable, Identifiable, Sendable {
    public let schemaVersion: String
    public let id: String
    public let unitNumber: Int
    public let moduleId: String
    public let titleFr: String
    public let titleVi: String
    public let subtitleVi: String?
    public let cefrLevel: String
    public let sourcePages: [Int]
    public let estimatedMinutes: Int
    public let conceptIds: [String]?
    public let prerequisiteUnitIds: [String]?
    public let nextInSpiralUnitIds: [String]?
    public let autoEvaluationIds: [String]?
    public let grammarLesson: GrammarLesson
    public let exercises: [Exercise]

    public var levelId: String {
        cefrLevel.lowercased()
    }

    public var cefr: CEFRLevel {
        CEFRLevel(rawValue: cefrLevel) ?? .a1
    }
}

public struct GrammarLesson: Codable, Sendable {
    public let summaryVi: String
    public let tables: [GrammarTable]
    public let rules: [GrammarRule]
}

public struct GrammarTable: Codable, Identifiable, Sendable {
    public let id: String
    public let titleFr: String
    public let titleVi: String
    public let headers: [String]
    public let rows: [[String]]
}

public struct GrammarRule: Codable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case rule
        case attention
        case tipVi = "tip_vi"
        case registerB2 = "register_b2"
    }

    public let id: String
    public let kind: Kind
    public let titleFr: String?
    public let titleVi: String?
    public let bodyFr: String
    public let bodyVi: String
    public let examples: [GrammarExample]?
}

public struct GrammarExample: Codable, Sendable, Hashable {
    public let fr: String
    public let vi: String
    public let highlight: String?
}

public enum ExerciseType: String, Codable, Sendable, CaseIterable {
    case matchingPairs = "matching_pairs"
    case inlineChoice = "inline_choice"
    case fillInBlank = "fill_in_blank"
    case dialogueFillBlank = "dialogue_fill_blank"
    case wordOrder = "word_order"
    case crosswordGrid = "crossword_grid"
    case imagePromptFill = "image_prompt_fill"
    case listeningFillBlank = "listening_fill_blank"
    case categorize = "categorize"
    case sentenceTransform = "sentence_transform"
    case listeningLiaison = "listening_liaison"
    case listeningClozePassage = "listening_cloze_passage"
    case errorCorrection = "error_correction"
    case connectorCloze = "connector_cloze"
    case freeWriting = "free_writing"

    public var badgeTitle: String {
        switch self {
        case .matchingPairs: return "Matching"
        case .inlineChoice: return "Choice"
        case .fillInBlank: return "Fill in Blank"
        case .dialogueFillBlank: return "Dialogue"
        case .wordOrder: return "Word Order"
        case .crosswordGrid: return "Crossword"
        case .imagePromptFill: return "Picture Fill"
        case .listeningFillBlank: return "Listen & Fill"
        case .categorize: return "Categorize"
        case .sentenceTransform: return "Rewrite"
        case .listeningLiaison: return "Liaison"
        case .listeningClozePassage: return "Listening Cloze"
        case .errorCorrection: return "Correction"
        case .connectorCloze: return "Connectors"
        case .freeWriting: return "Writing"
        }
    }

    public var badgeTitleVi: String { badgeTitle }
}

public struct ExerciseExample: Codable, Sendable {
    public let promptFr: String?
    public let answerFr: String?
    public let noteVi: String?
}

public struct Exercise: Codable, Identifiable, Sendable {
    public let id: String
    public let exerciseNumber: Int
    public let type: ExerciseType
    public let instructionFr: String
    public let instructionVi: String
    public let sourcePage: Int
    public let grammarTag: String
    public let difficulty: Int
    public let points: Int?
    public let hasAudio: Bool?
    public let cdTrackNumber: Int?
    public let audioFile: String?
    public let example: ExerciseExample?
    public let payload: ExercisePayload

    private enum CodingKeys: String, CodingKey {
        case id, exerciseNumber, type, instructionFr, instructionVi
        case sourcePage, grammarTag, difficulty, points, hasAudio
        case cdTrackNumber, audioFile, example, payload
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.exerciseNumber = try c.decode(Int.self, forKey: .exerciseNumber)
        self.type = try c.decode(ExerciseType.self, forKey: .type)
        self.instructionFr = try c.decode(String.self, forKey: .instructionFr)
        self.instructionVi = try c.decode(String.self, forKey: .instructionVi)
        self.sourcePage = try c.decode(Int.self, forKey: .sourcePage)
        self.grammarTag = try c.decode(String.self, forKey: .grammarTag)
        self.difficulty = try c.decode(Int.self, forKey: .difficulty)
        self.points = try c.decodeIfPresent(Int.self, forKey: .points)
        self.hasAudio = try c.decodeIfPresent(Bool.self, forKey: .hasAudio)
        self.cdTrackNumber = try c.decodeIfPresent(Int.self, forKey: .cdTrackNumber)
        self.audioFile = try c.decodeIfPresent(String.self, forKey: .audioFile)
        self.example = try c.decodeIfPresent(ExerciseExample.self, forKey: .example)

        switch self.type {
        case .matchingPairs:
            self.payload = .matchingPairs(try c.decode(MatchingPairsPayload.self, forKey: .payload))
        case .inlineChoice, .connectorCloze:
            self.payload = .inlineChoice(try c.decode(InlineChoicePayload.self, forKey: .payload))
        case .fillInBlank, .dialogueFillBlank, .imagePromptFill, .listeningFillBlank, .sentenceTransform, .errorCorrection:
            self.payload = .fillInBlank(try c.decode(FillInBlankPayload.self, forKey: .payload))
        case .wordOrder:
            self.payload = .wordOrder(try c.decode(WordOrderPayload.self, forKey: .payload))
        case .crosswordGrid:
            self.payload = .crosswordGrid(try c.decode(CrosswordGridPayload.self, forKey: .payload))
        case .categorize:
            self.payload = .categorize(try c.decode(CategorizePayload.self, forKey: .payload))
        case .listeningLiaison, .listeningClozePassage, .freeWriting:
            self.payload = .unsupportedPlaceholder
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(exerciseNumber, forKey: .exerciseNumber)
        try c.encode(type, forKey: .type)
        try c.encode(instructionFr, forKey: .instructionFr)
        try c.encode(instructionVi, forKey: .instructionVi)
        try c.encode(sourcePage, forKey: .sourcePage)
        try c.encode(grammarTag, forKey: .grammarTag)
        try c.encode(difficulty, forKey: .difficulty)
        try c.encodeIfPresent(points, forKey: .points)
        try c.encodeIfPresent(hasAudio, forKey: .hasAudio)
        try c.encodeIfPresent(cdTrackNumber, forKey: .cdTrackNumber)
        try c.encodeIfPresent(audioFile, forKey: .audioFile)
        try c.encodeIfPresent(example, forKey: .example)
        switch payload {
        case .matchingPairs(let p): try c.encode(p, forKey: .payload)
        case .inlineChoice(let p): try c.encode(p, forKey: .payload)
        case .fillInBlank(let p): try c.encode(p, forKey: .payload)
        case .wordOrder(let p): try c.encode(p, forKey: .payload)
        case .crosswordGrid(let p): try c.encode(p, forKey: .payload)
        case .categorize(let p): try c.encode(p, forKey: .payload)
        case .unsupportedPlaceholder: break
        }
    }
}

public enum ExercisePayload: Sendable {
    case matchingPairs(MatchingPairsPayload)
    case inlineChoice(InlineChoicePayload)
    case fillInBlank(FillInBlankPayload)
    case wordOrder(WordOrderPayload)
    case crosswordGrid(CrosswordGridPayload)
    case categorize(CategorizePayload)
    case unsupportedPlaceholder
}

// MARK: - Polymorphic Payloads

public struct MatchingPairsPayload: Codable, Sendable {
    public struct Pair: Codable, Identifiable, Sendable {
        public let id: String
        public let left: String
        public let right: String
        public let explanationVi: String
    }
    public let pairs: [Pair]
}

public struct InlineChoicePayload: Codable, Sendable {
    public struct Item: Codable, Identifiable, Sendable {
        public let id: String
        public let beforeBlank: String
        public let options: [String]
        public let correctOption: String
        public let afterBlank: String
        public let explanationVi: String
        public let audioTranscriptFr: String?
        public let audioStartSec: Double?
        public let audioEndSec: Double?
    }
    public let items: [Item]
}

public struct FillInBlankPayload: Codable, Sendable {
    public struct BlankSpec: Codable, Sendable {
        public let accepted: [String]
    }
    public struct Item: Codable, Identifiable, Sendable {
        public let id: String
        public let template: String
        public let blanks: [BlankSpec]
        public let explanationVi: String
        public let audioTranscriptFr: String?
        public let audioStartSec: Double?
        public let audioEndSec: Double?
        public let visualCue: String?
        public let visualCaptionVi: String?
    }
    public let items: [Item]
}

public struct WordOrderPayload: Codable, Sendable {
    public struct Item: Codable, Identifiable, Sendable {
        public let id: String
        public let tokens: [String]
        public let acceptedSentences: [String]
        public let audioTranscriptFr: String?
        public let audioStartSec: Double?
        public let audioEndSec: Double?
        public let explanationVi: String
    }
    public let items: [Item]
}

public struct CrosswordGridPayload: Codable, Sendable {
    public enum Direction: String, Codable, Sendable {
        case across
        case down
    }
    public struct WordEntry: Codable, Identifiable, Sendable {
        public let id: String
        public let direction: Direction
        public let row: Int
        public let col: Int
        public let answer: String
        public let clueVi: String
    }
    public struct PrefilledCell: Codable, Sendable, Hashable {
        public let row: Int
        public let col: Int
        public let letter: String
    }
    public let rows: Int
    public let cols: Int
    public let words: [WordEntry]
    public let prefilledCells: [PrefilledCell]
}

public struct CategorizePayload: Codable, Sendable {
    public struct Category: Codable, Identifiable, Sendable {
        public let id: String
        public let titleFr: String
        public let subtitleVi: String
    }
    public struct Item: Codable, Identifiable, Sendable {
        public let id: String
        public let text: String
        public let categoryId: String
        public let explanationVi: String
    }
    public let categories: [Category]
    public let items: [Item]
}
