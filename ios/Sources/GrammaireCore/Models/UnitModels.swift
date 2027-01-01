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

    public init(
        schemaVersion: String,
        id: String,
        unitNumber: Int,
        moduleId: String,
        titleFr: String,
        titleVi: String,
        subtitleVi: String? = nil,
        cefrLevel: String,
        sourcePages: [Int],
        estimatedMinutes: Int,
        conceptIds: [String]? = nil,
        prerequisiteUnitIds: [String]? = nil,
        nextInSpiralUnitIds: [String]? = nil,
        autoEvaluationIds: [String]? = nil,
        grammarLesson: GrammarLesson,
        exercises: [Exercise]
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.unitNumber = unitNumber
        self.moduleId = moduleId
        self.titleFr = titleFr
        self.titleVi = titleVi
        self.subtitleVi = subtitleVi
        self.cefrLevel = cefrLevel
        self.sourcePages = sourcePages
        self.estimatedMinutes = estimatedMinutes
        self.conceptIds = conceptIds
        self.prerequisiteUnitIds = prerequisiteUnitIds
        self.nextInSpiralUnitIds = nextInSpiralUnitIds
        self.autoEvaluationIds = autoEvaluationIds
        self.grammarLesson = grammarLesson
        self.exercises = exercises
    }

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

    public init(summaryVi: String, tables: [GrammarTable], rules: [GrammarRule]) {
        self.summaryVi = summaryVi
        self.tables = tables
        self.rules = rules
    }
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
    case labelDiagram = "label_diagram"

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
        case .labelDiagram: return "Diagram"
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

    public init(
        id: String,
        exerciseNumber: Int,
        type: ExerciseType,
        instructionFr: String,
        instructionVi: String,
        sourcePage: Int,
        grammarTag: String,
        difficulty: Int,
        points: Int? = nil,
        hasAudio: Bool? = nil,
        cdTrackNumber: Int? = nil,
        audioFile: String? = nil,
        example: ExerciseExample? = nil,
        payload: ExercisePayload
    ) {
        self.id = id
        self.exerciseNumber = exerciseNumber
        self.type = type
        self.instructionFr = instructionFr
        self.instructionVi = instructionVi
        self.sourcePage = sourcePage
        self.grammarTag = grammarTag
        self.difficulty = difficulty
        self.points = points
        self.hasAudio = hasAudio
        self.cdTrackNumber = cdTrackNumber
        self.audioFile = audioFile
        self.example = example
        self.payload = payload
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
        case .listeningLiaison:
            self.payload = .listeningLiaison(try c.decode(ListeningLiaisonPayload.self, forKey: .payload))
        case .listeningClozePassage:
            self.payload = .listeningClozePassage(try c.decode(ListeningClozePassagePayload.self, forKey: .payload))
        case .freeWriting:
            self.payload = .freeWriting(try c.decode(FreeWritingPayload.self, forKey: .payload))
        case .labelDiagram:
            self.payload = .labelDiagram(try c.decode(LabelDiagramPayload.self, forKey: .payload))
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
        case .listeningLiaison(let p): try c.encode(p, forKey: .payload)
        case .listeningClozePassage(let p): try c.encode(p, forKey: .payload)
        case .freeWriting(let p): try c.encode(p, forKey: .payload)
        case .labelDiagram(let p): try c.encode(p, forKey: .payload)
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
    case listeningLiaison(ListeningLiaisonPayload)
    case listeningClozePassage(ListeningClozePassagePayload)
    case freeWriting(FreeWritingPayload)
    case labelDiagram(LabelDiagramPayload)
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
    public let leftColumnTitle: String?
    public let rightColumnTitle: String?

    public init(
        pairs: [Pair],
        leftColumnTitle: String? = nil,
        rightColumnTitle: String? = nil
    ) {
        self.pairs = pairs
        self.leftColumnTitle = leftColumnTitle
        self.rightColumnTitle = rightColumnTitle
    }

    /// Returns explicit column labels if present, otherwise infers accurate contextual headers
    /// from `grammarTag` and `instructionFr` instead of hardcoding PRONOUN / VERB.
    public func resolvedColumnTitles(for exercise: Exercise) -> (left: String, right: String) {
        if let left = leftColumnTitle, !left.isEmpty,
           let right = rightColumnTitle, !right.isEmpty {
            return (left, right)
        }
        let tag = exercise.grammarTag.lowercased()
        let inst = exercise.instructionFr.lowercased()

        if tag.contains("participe_passe") || inst.contains("infinitifs") {
            return ("INFINITIF", "PARTICIPE PASSÉ")
        }
        if tag.contains("demostratif") || tag.contains("demonstratif") || inst.contains("pronoms démonstratifs") {
            return ("NOM", "PRONOM")
        }
        if tag.contains("possessif") || tag.contains("possessive") {
            return ("POSSESSIF", "NOM")
        }
        if tag.contains("cod") || inst.contains("cod") {
            return ("NOM", "PHRASE (COD)")
        }
        if tag.contains("collocation") || inst.contains("expression qui fait sens") {
            return ("VERBE", "EXPRESSION")
        }
        if tag.contains("character") || inst.contains("personnages") {
            return ("DESCRIPTION", "PERSONNAGE")
        }
        if tag.contains("time") || inst.contains("heure") {
            return ("EXPRESSION", "CORRESPONDANCE")
        }
        if tag.contains("conjugation") || tag.contains("sujet") || tag.contains("subject")
            || tag.contains("pronouns_future") || inst.contains("forme verbale") || inst.contains("pronom") {
            return ("SUJET", "VERBE")
        }
        return ("COLONNE A", "COLONNE B")
    }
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

// MARK: - Phase 2 Payloads (Liaison, Cloze Passage, Free Writing, Label Diagram)

public struct ListeningLiaisonPayload: Codable, Sendable {
    public struct ParsedItem: Identifiable, Sendable, Equatable {
        public let id: String
        public let index: Int
        public let displayPromptFr: String
        public let words: [String]
        public let expectedLiaisonGaps: Set<Int>
        public let referenceWithMarksFr: String
        public let noteFr: String?
    }

    public let promptsFr: [String]
    public let referenceAnswersFr: [String]
    public let rubricVi: String

    public init(promptsFr: [String], referenceAnswersFr: [String], rubricVi: String) {
        self.promptsFr = promptsFr
        self.referenceAnswersFr = referenceAnswersFr
        self.rubricVi = rubricVi
    }

    /// Parses promptsFr and referenceAnswersFr (containing `‿` liaison markers and optional `(note)`)
    /// into interactive word sequences and exact expected gap indices.
    public func parsedItems(exerciseId: String) -> [ParsedItem] {
        let count = promptsFr.count
        var result: [ParsedItem] = []
        result.reserveCapacity(count)

        for idx in 0..<count {
            let rawPrompt = Self.stripLeadingNumber(promptsFr[idx])
            let rawRef = idx < referenceAnswersFr.count
                ? Self.stripLeadingNumber(referenceAnswersFr[idx])
                : rawPrompt

            let (refSentence, noteFr) = Self.splitTrailingParenthetical(rawRef)
            let (words, gaps) = Self.extractWordsAndLiaisonGaps(fromReference: refSentence, fallbackPrompt: rawPrompt)

            let displayWithMarks = Self.renderWithMarks(words: words, gaps: gaps)
            result.append(
                ParsedItem(
                    id: "\(exerciseId)_i\(String(format: "%02d", idx + 1))",
                    index: idx,
                    displayPromptFr: rawPrompt,
                    words: words,
                    expectedLiaisonGaps: gaps,
                    referenceWithMarksFr: displayWithMarks,
                    noteFr: noteFr
                )
            )
        }
        return result
    }

    public static func renderWithMarks(words: [String], gaps: Set<Int>) -> String {
        guard !words.isEmpty else { return "" }
        var out = words[0]
        for i in 1..<words.count {
            if gaps.contains(i - 1) {
                out += "‿" + words[i]
            } else {
                out += " " + words[i]
            }
        }
        return out
    }

    static func stripLeadingNumber(_ s: String) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: #"^\d+[\.\)\-]\s*"#, options: .regularExpression) {
            return String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        }
        return trimmed
    }

    static func splitTrailingParenthetical(_ s: String) -> (sentence: String, note: String?) {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix(")"), let openIdx = trimmed.lastIndex(of: "(") else {
            return (trimmed, nil)
        }
        let sentence = String(trimmed[..<openIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
        let innerStart = trimmed.index(after: openIdx)
        let innerEnd = trimmed.index(before: trimmed.endIndex)
        let note = String(trimmed[innerStart..<innerEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (sentence.isEmpty ? trimmed : sentence, note.isEmpty ? nil : note)
    }

    static func extractWordsAndLiaisonGaps(fromReference ref: String, fallbackPrompt: String) -> ([String], Set<Int>) {
        let source = ref.isEmpty ? fallbackPrompt : ref
        let rawChunks = source.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var words: [String] = []
        var gaps: Set<Int> = []
        let standalonePunct: Set<String> = ["?", "!", ":", ";", ".", ",", "»", "«"]

        for chunk in rawChunks {
            if standalonePunct.contains(chunk), !words.isEmpty {
                // Attach French spaced punctuation (?, !, :, ;) to the preceding word
                // so learners are never shown a bogus liaison gap before punctuation.
                words[words.count - 1] += " " + chunk
                continue
            }
            if chunk.contains("‿") {
                let parts = chunk.split(separator: "‿", omittingEmptySubsequences: true).map(String.init)
                for (pIdx, part) in parts.enumerated() {
                    words.append(part)
                    if pIdx < parts.count - 1 {
                        gaps.insert(words.count - 1)
                    }
                }
            } else {
                words.append(chunk)
            }
        }
        return (words, gaps)
    }
}

public struct ListeningClozePassagePayload: Codable, Sendable {
    public struct ParsedPassage: Identifiable, Sendable, Equatable {
        public let id: String
        public let index: Int
        public let segments: [String]
        public let expectedBlanks: [String]
        public let cleanReferenceFr: String
    }

    public let promptsFr: [String]
    public let referenceAnswersFr: [String]
    public let rubricVi: String

    public init(promptsFr: [String], referenceAnswersFr: [String], rubricVi: String) {
        self.promptsFr = promptsFr
        self.referenceAnswersFr = referenceAnswersFr
        self.rubricVi = rubricVi
    }

    /// Parses each cloze paragraph into text segments around `___` and the exact expected blank answers.
    public func parsedPassages(exerciseId: String) -> [ParsedPassage] {
        var passages: [ParsedPassage] = []
        passages.reserveCapacity(promptsFr.count)

        for idx in 0..<promptsFr.count {
            let prompt = ListeningLiaisonPayload.stripLeadingNumber(promptsFr[idx])
            let rawRef = idx < referenceAnswersFr.count
                ? ListeningLiaisonPayload.stripLeadingNumber(referenceAnswersFr[idx])
                : ""
            let (cleanRef, noteList) = ListeningLiaisonPayload.splitTrailingParenthetical(rawRef)
            let segments = prompt.components(separatedBy: "___")
            let blankCount = max(0, segments.count - 1)

            var answers: [String] = []
            if let noteList {
                let candidates = noteList
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if candidates.count == blankCount {
                    answers = candidates
                }
            }

            if answers.count != blankCount {
                answers = Self.extractBlanksBySegmentMatching(segments: segments, reference: cleanRef)
            }

            passages.append(
                ParsedPassage(
                    id: "\(exerciseId)_p\(String(format: "%02d", idx + 1))",
                    index: idx,
                    segments: segments,
                    expectedBlanks: answers,
                    cleanReferenceFr: cleanRef.isEmpty ? prompt : cleanRef
                )
            )
        }
        return passages
    }

    private static func extractBlanksBySegmentMatching(segments: [String], reference: String) -> [String] {
        guard segments.count > 1 else { return [] }
        var answers: [String] = []
        var cursor = reference.startIndex

        for i in 0..<(segments.count - 1) {
            let left = segments[i].trimmingCharacters(in: .whitespacesAndNewlines)
            if !left.isEmpty,
               let range = reference.range(of: left, options: [.caseInsensitive, .diacriticInsensitive], range: cursor..<reference.endIndex) {
                cursor = range.upperBound
            }
            let right = segments[i + 1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !right.isEmpty,
               let nextRange = reference.range(of: right, options: [.caseInsensitive, .diacriticInsensitive], range: cursor..<reference.endIndex) {
                let captured = String(reference[cursor..<nextRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                answers.append(captured)
                cursor = nextRange.lowerBound
            } else {
                let captured = String(reference[cursor..<reference.endIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
                answers.append(captured)
                cursor = reference.endIndex
            }
        }
        return answers
    }
}

public struct FreeWritingPayload: Codable, Sendable {
    public let promptsFr: [String]
    public let referenceAnswersFr: [String]
    public let rubricVi: String

    public init(promptsFr: [String], referenceAnswersFr: [String], rubricVi: String) {
        self.promptsFr = promptsFr
        self.referenceAnswersFr = referenceAnswersFr
        self.rubricVi = rubricVi
    }
}

public struct LabelDiagramPayload: Codable, Sendable {
    public enum DiagramKind: String, Codable, Sendable {
        case clock
        case postcard
    }

    public enum PostcardZone: String, Codable, Sendable, CaseIterable {
        case placeDate = "place_date"
        case stamp
        case messageBody = "message_body"
        case signature
        case addressBlock = "address_block"

        public var titleFr: String {
            switch self {
            case .placeDate: return "Lieu & Date"
            case .stamp: return "Timbre"
            case .messageBody: return "Message"
            case .signature: return "Signature"
            case .addressBlock: return "Destinataire & Adresse"
            }
        }
    }

    public struct ClockItem: Codable, Identifiable, Sendable, Equatable {
        public let id: String
        public let promptFr: String
        public let targetHour24: Int
        public let targetMinute: Int
        public let explanationVi: String
        public let audioTranscriptFr: String?
        public let audioStartSec: Double?
        public let audioEndSec: Double?

        public init(
            id: String,
            promptFr: String,
            targetHour24: Int,
            targetMinute: Int,
            explanationVi: String,
            audioTranscriptFr: String? = nil,
            audioStartSec: Double? = nil,
            audioEndSec: Double? = nil
        ) {
            self.id = id
            self.promptFr = promptFr
            self.targetHour24 = targetHour24
            self.targetMinute = targetMinute
            self.explanationVi = explanationVi
            self.audioTranscriptFr = audioTranscriptFr
            self.audioStartSec = audioStartSec
            self.audioEndSec = audioEndSec
        }

        public var formatted24h: String {
            String(format: "%02d:%02d", targetHour24, targetMinute)
        }
    }

    public struct PostcardSlot: Codable, Identifiable, Sendable, Equatable {
        public let id: String
        public let zone: PostcardZone
        public let slotLabelVi: String
        public let expectedChipText: String
        public let explanationVi: String

        public init(
            id: String,
            zone: PostcardZone,
            slotLabelVi: String,
            expectedChipText: String,
            explanationVi: String
        ) {
            self.id = id
            self.zone = zone
            self.slotLabelVi = slotLabelVi
            self.expectedChipText = expectedChipText
            self.explanationVi = explanationVi
        }
    }

    public let diagramKind: DiagramKind
    public let clockItems: [ClockItem]?
    public let postcardSlots: [PostcardSlot]?

    public init(
        diagramKind: DiagramKind,
        clockItems: [ClockItem]? = nil,
        postcardSlots: [PostcardSlot]? = nil
    ) {
        self.diagramKind = diagramKind
        self.clockItems = clockItems
        self.postcardSlots = postcardSlots
    }
}

public extension Exercise {
    /// Returns either an explicit `.labelDiagram` payload or derives a rich interactive
    /// clock / postcard `LabelDiagramPayload` for known A1 diagram exercises
    /// (U16 Ex 2/3 *Dire l'heure*, U21 Ex 1/2 *Carte postale*).
    var resolvedLabelDiagramPayload: LabelDiagramPayload? {
        if case .labelDiagram(let explicit) = payload {
            return explicit
        }

        // U16 Ex 2 — clock_drawing (matching_pairs -> Interactive Analog Clock)
        if grammarTag == "clock_drawing", case .matchingPairs(let mp) = payload {
            let items: [LabelDiagramPayload.ClockItem] = mp.pairs.compactMap { pair in
                guard let (h, m) = Self.parseClockTime(pair.right) else { return nil }
                let cleanPrompt = pair.left.replacingOccurrences(of: #"^\d+[\.\s]+"#, with: "", options: .regularExpression)
                return LabelDiagramPayload.ClockItem(
                    id: pair.id,
                    promptFr: cleanPrompt,
                    targetHour24: h,
                    targetMinute: m,
                    explanationVi: pair.explanationVi,
                    audioTranscriptFr: cleanPrompt
                )
            }
            if !items.isEmpty {
                return LabelDiagramPayload(diagramKind: .clock, clockItems: items)
            }
        }

        // U16 Ex 3 — listening_time (fill_in_blank with CD audio -> Interactive Analog Clock)
        if grammarTag == "listening_time", case .fillInBlank(let fib) = payload {
            let items: [LabelDiagramPayload.ClockItem] = fib.items.compactMap { item in
                guard let firstAccepted = item.blanks.first?.accepted.first,
                      let (h, m) = Self.parseClockTime(firstAccepted) else { return nil }
                let prompt = item.template.replacingOccurrences(of: "___", with: "…")
                return LabelDiagramPayload.ClockItem(
                    id: item.id,
                    promptFr: prompt,
                    targetHour24: h,
                    targetMinute: m,
                    explanationVi: item.explanationVi,
                    audioTranscriptFr: item.audioTranscriptFr,
                    audioStartSec: item.audioStartSec,
                    audioEndSec: item.audioEndSec
                )
            }
            if !items.isEmpty {
                return LabelDiagramPayload(diagramKind: .clock, clockItems: items)
            }
        }

        // U21 Ex 1 — postcard_structure (matching_pairs -> Drag-and-drop Postcard Diagram)
        if grammarTag == "postcard_structure", case .matchingPairs(let mp) = payload {
            let slots: [LabelDiagramPayload.PostcardSlot] = mp.pairs.map { pair in
                let lower = pair.left.lowercased()
                let zone: LabelDiagramPayload.PostcardZone
                let labelVi: String
                if lower.contains("timbre") {
                    zone = .stamp
                    labelVi = "Góc trên bên phải (Tem thư)"
                } else if lower.contains("signature") {
                    zone = .signature
                    labelVi = "Cuối phần lời nhắn (Chữ ký)"
                } else if lower.contains("adresse") || lower.contains("nom") {
                    zone = .addressBlock
                    labelVi = "Bên phải (Họ tên & Địa chỉ)"
                } else {
                    zone = .messageBody
                    labelVi = "Bên trái (Nội dung lời nhắn)"
                }
                return LabelDiagramPayload.PostcardSlot(
                    id: pair.id,
                    zone: zone,
                    slotLabelVi: labelVi,
                    expectedChipText: pair.left,
                    explanationVi: pair.explanationVi
                )
            }
            if !slots.isEmpty {
                return LabelDiagramPayload(diagramKind: .postcard, postcardSlots: slots)
            }
        }

        // U21 Ex 2 — postcard_completion (fill_in_blank -> Interactive Postcard Builder)
        if grammarTag == "postcard_completion", case .fillInBlank(let fib) = payload,
           let item = fib.items.first, item.blanks.count == 9 {
            let b = item.blanks
            let closingText = b[8].accepted.count >= 2
                ? "\(b[8].accepted[0]) \(b[8].accepted[1])"
                : (b[8].accepted.first ?? "Bisous à tous, Simon")

            let slots: [LabelDiagramPayload.PostcardSlot] = [
                .init(id: "\(item.id)_s1", zone: .placeDate, slotLabelVi: "Địa điểm (Lieu)", expectedChipText: b[0].accepted.first ?? "Marseille", explanationVi: "Ghi tên thành phố nơi bạn đang ở đầu bưu thiếp."),
                .init(id: "\(item.id)_s2", zone: .placeDate, slotLabelVi: "Ngày tháng (Date)", expectedChipText: b[1].accepted.first ?? "15 juillet", explanationVi: "Ghi ngày tháng ngay sau địa điểm."),
                .init(id: "\(item.id)_s3", zone: .messageBody, slotLabelVi: "Lời nhắn — dòng 1", expectedChipText: b[5].accepted.first ?? "Venez me chercher", explanationVi: "Mở đầu nội dung lời nhắn ở nửa trái bưu thiếp."),
                .init(id: "\(item.id)_s4", zone: .messageBody, slotLabelVi: "Lời nhắn — dòng 2", expectedChipText: b[6].accepted.first ?? "à la gare lundi", explanationVi: "Tiếp nối thông tin địa điểm & thời gian đón."),
                .init(id: "\(item.id)_s5", zone: .messageBody, slotLabelVi: "Lời nhắn — dòng 3", expectedChipText: b[7].accepted.first ?? "prochain à 18h15.", explanationVi: "Kết thúc câu lời nhắn với giờ hẹn."),
                .init(id: "\(item.id)_s6", zone: .signature, slotLabelVi: "Lời chào & Chữ ký", expectedChipText: closingText, explanationVi: "Lời chào thân mật và ký tên ở cuối bưu thiếp."),
                .init(id: "\(item.id)_s7", zone: .addressBlock, slotLabelVi: "Tên người nhận", expectedChipText: b[2].accepted.first ?? "Famille Lucas", explanationVi: "Dòng 1 khung địa chỉ bên phải: tên người nhận."),
                .init(id: "\(item.id)_s8", zone: .addressBlock, slotLabelVi: "Số nhà & Tên đường", expectedChipText: b[3].accepted.first ?? "9, Rue Flaubert", explanationVi: "Dòng 2 khung địa chỉ bên phải: số nhà và đường."),
                .init(id: "\(item.id)_s9", zone: .addressBlock, slotLabelVi: "Mã bưu chính & Thành phố", expectedChipText: b[4].accepted.first ?? "91 000 Evry", explanationVi: "Dòng 3 khung địa chỉ bên phải: mã bưu chính và thành phố.")
            ]
            return LabelDiagramPayload(diagramKind: .postcard, postcardSlots: slots)
        }

        return nil
    }

    private static func parseClockTime(_ raw: String) -> (Int, Int)? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalized = cleaned
            .replacingOccurrences(of: "h", with: ":")
            .replacingOccurrences(of: ".", with: ":")
            .replacingOccurrences(of: " ", with: "")
        let parts = normalized.split(separator: ":")
        guard let h = parts.first.flatMap({ Int($0) }), (0...24).contains(h) else { return nil }
        let m = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
        guard (0...59).contains(m) else { return nil }
        return (h % 24, m)
    }
}
