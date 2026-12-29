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
    public enum Tense: String, CaseIterable, Identifiable, Sendable {
        case present
        case passeCompose
        case imparfait
        case futur

        public var id: String { rawValue }

        public var shortLabelFr: String {
            switch self {
            case .present: return "Présent"
            case .passeCompose: return "Passé comp."
            case .imparfait: return "Imparfait"
            case .futur: return "Futur"
            }
        }

        public var fullLabelFr: String {
            switch self {
            case .present: return "Indicatif Présent"
            case .passeCompose: return "Indicatif Passé composé"
            case .imparfait: return "Indicatif Imparfait"
            case .futur: return "Indicatif Futur simple"
            }
        }
    }

    public var id: String { infinitive }
    public let infinitive: String
    public let group: Int
    public let minLevel: String?
    public let relatedVerbs: [String]?
    public let meaningVi: String
    public let unitRef: Int
    public let auxiliary: String?
    public let participePasse: String?
    public let present: PresentForms
    public let futur: PresentForms?
    public let imparfait: PresentForms?
    public let passeCompose: PresentForms?
    public let imperatif: [String]
    public let notesVi: String

    public var effectiveLevel: CEFRLevel {
        guard let raw = minLevel else { return .a1 }
        return CEFRLevel(rawValue: raw.uppercased()) ?? .a1
    }

    public var isPronominal: Bool {
        let lower = infinitive.lowercased()
        return lower.hasPrefix("se ") || lower.hasPrefix("s'") || lower.hasPrefix("s’")
    }

    public func forms(for tense: Tense) -> PresentForms? {
        switch tense {
        case .present: return present
        case .passeCompose: return passeCompose
        case .imparfait: return imparfait
        case .futur: return futur
        }
    }

    public var availableTenses: [Tense] {
        Tense.allCases.filter { forms(for: $0) != nil }
    }

    public struct PresentForms: Codable, Sendable {
        public let je: String
        public let tu: String
        public let il: String
        public let nous: String
        public let vous: String
        public let ils: String

        public struct DisplayRow: Identifiable, Sendable, Hashable {
            public let id: String
            public let pronounVi: String
            public let form: String
        }

        /// Expanded per-pronoun conjugation rows with no merged slashes (`il / elle / on`)
        /// or optional agreement parentheses (`(e)`, `(s)`), suitable for natural TTS playback
        /// and Vietnamese learner display. Preserves `orderedRows` untouched for drill engines.
        public var expandedDisplayRows: [DisplayRow] {
            let clean: (String) -> String = { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            let jeVal = clean(je)
            let tuVal = clean(tu)
            let ilVal = clean(il)
            let nousVal = clean(nous)
            let vousVal = clean(vous)
            let ilsVal = clean(ils)

            let isImpersonal = jeVal.isEmpty && tuVal.isEmpty && nousVal.isEmpty && vousVal.isEmpty && ilsVal.isEmpty
            if isImpersonal && !ilVal.isEmpty {
                return [DisplayRow(id: "il", pronounVi: "Vô nhân xưng", form: ilVal)]
            }

            func mascSg(_ s: String) -> String {
                s.replacingOccurrences(of: "(e)(s)", with: "")
                    .replacingOccurrences(of: "(e)s", with: "")
                    .replacingOccurrences(of: "(es)", with: "")
                    .replacingOccurrences(of: "(e)", with: "")
            }

            func femSg(_ s: String) -> String {
                s.replacingOccurrences(of: "(e)(s)", with: "e")
                    .replacingOccurrences(of: "(e)s", with: "es")
                    .replacingOccurrences(of: "(es)", with: "e")
                    .replacingOccurrences(of: "(e)", with: "e")
            }

            func mascPl(_ s: String) -> String {
                s.replacingOccurrences(of: "s(e)(s)", with: "s")
                    .replacingOccurrences(of: "(e)(s)", with: "s")
                    .replacingOccurrences(of: "(e)s", with: "s")
                    .replacingOccurrences(of: "(es)", with: "")
                    .replacingOccurrences(of: "(e)", with: "")
            }

            func femPl(_ s: String) -> String {
                s.replacingOccurrences(of: "(e)(s)", with: "es")
                    .replacingOccurrences(of: "(e)s", with: "es")
                    .replacingOccurrences(of: "(es)", with: "es")
                    .replacingOccurrences(of: "(e)", with: "es")
            }

            func stripPrefix(_ s: String, prefixes: [String]) -> String? {
                for p in prefixes {
                    if s.lowercased().hasPrefix(p) {
                        return String(s.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
                    }
                }
                return nil
            }

            var result: [DisplayRow] = []

            if !jeVal.isEmpty {
                if jeVal.contains("(") {
                    result.append(DisplayRow(id: "je_m", pronounVi: "Tôi (nam)", form: mascSg(jeVal)))
                    result.append(DisplayRow(id: "je_f", pronounVi: "Tôi (nữ)", form: femSg(jeVal)))
                } else {
                    result.append(DisplayRow(id: "je", pronounVi: "Tôi", form: jeVal))
                }
            }

            if !tuVal.isEmpty {
                if tuVal.contains("(") {
                    result.append(DisplayRow(id: "tu_m", pronounVi: "Bạn (nam)", form: mascSg(tuVal)))
                    result.append(DisplayRow(id: "tu_f", pronounVi: "Bạn (nữ)", form: femSg(tuVal)))
                } else {
                    result.append(DisplayRow(id: "tu", pronounVi: "Bạn", form: tuVal))
                }
            }

            if !ilVal.isEmpty {
                if let rest = stripPrefix(ilVal, prefixes: ["il / elle / on ", "il/elle/on "]) {
                    result.append(DisplayRow(id: "il", pronounVi: "Anh ấy", form: "il " + mascSg(rest)))
                    result.append(DisplayRow(id: "elle", pronounVi: "Cô ấy", form: "elle " + femSg(rest)))
                    result.append(DisplayRow(id: "on", pronounVi: "Chúng ta / Người ta", form: "on " + mascPl(rest)))
                } else {
                    result.append(DisplayRow(id: "il", pronounVi: "Anh ấy / Nó", form: mascSg(ilVal)))
                }
            }

            if !nousVal.isEmpty {
                if nousVal.contains("(") {
                    result.append(DisplayRow(id: "nous_m", pronounVi: "Chúng tôi (nam)", form: mascPl(nousVal)))
                    result.append(DisplayRow(id: "nous_f", pronounVi: "Chúng tôi (nữ)", form: femPl(nousVal)))
                } else {
                    result.append(DisplayRow(id: "nous", pronounVi: "Chúng tôi", form: nousVal))
                }
            }

            if !vousVal.isEmpty {
                if vousVal.contains("(") {
                    let sg = mascSg(vousVal)
                    let pl = mascPl(vousVal)
                    if sg != pl {
                        result.append(DisplayRow(id: "vous_sg", pronounVi: "Ngài (1 người)", form: sg))
                        result.append(DisplayRow(id: "vous_pl", pronounVi: "Các bạn (số nhiều)", form: pl))
                    } else {
                        result.append(DisplayRow(id: "vous_m", pronounVi: "Các bạn / Ngài (nam)", form: pl))
                        result.append(DisplayRow(id: "vous_f", pronounVi: "Các bạn (nữ)", form: femPl(vousVal)))
                    }
                } else {
                    result.append(DisplayRow(id: "vous", pronounVi: "Các bạn / Ngài", form: vousVal))
                }
            }

            if !ilsVal.isEmpty {
                if let rest = stripPrefix(ilsVal, prefixes: ["ils / elles ", "ils/elles "]) {
                    result.append(DisplayRow(id: "ils", pronounVi: "Họ (nam)", form: "ils " + mascPl(rest)))
                    result.append(DisplayRow(id: "elles", pronounVi: "Họ (nữ)", form: "elles " + femPl(rest)))
                } else {
                    result.append(DisplayRow(id: "ils", pronounVi: "Họ", form: mascPl(ilsVal)))
                }
            }

            return result
        }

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

// MARK: - Level Bilan Exam Models (data/levels/<lvl>/bilan.json)

public struct BilanExam: Codable, Identifiable, Sendable {
    public let schemaVersion: String
    public let id: String
    public let levelId: String
    public let cefrLevel: String
    public let titleFr: String
    public let titleVi: String
    public let sourcePages: [Int]
    public let totalPoints: Int
    public let sections: [BilanSection]

    public var cefr: CEFRLevel {
        CEFRLevel(rawValue: cefrLevel) ?? .a2
    }

    public var totalItemCount: Int {
        sections.reduce(0) { $0 + $1.itemCount }
    }
}

public struct BilanSection: Codable, Identifiable, Sendable {
    public let id: String
    public let exerciseNumber: Int
    public let sourcePage: Int
    public let maxPoints: Int
    public let titleFr: String
    public let titleVi: String
    public let instructionFr: String
    public let instructionVi: String
    public let linkedUnitIds: [String]
    public let type: ExerciseType
    public let payload: ExercisePayload

    private enum CodingKeys: String, CodingKey {
        case id, exerciseNumber, sourcePage, maxPoints
        case titleFr, titleVi, instructionFr, instructionVi
        case linkedUnitIds, type, payload
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.exerciseNumber = try c.decode(Int.self, forKey: .exerciseNumber)
        self.sourcePage = try c.decode(Int.self, forKey: .sourcePage)
        self.maxPoints = try c.decode(Int.self, forKey: .maxPoints)
        self.titleFr = try c.decode(String.self, forKey: .titleFr)
        self.titleVi = try c.decode(String.self, forKey: .titleVi)
        self.instructionFr = try c.decode(String.self, forKey: .instructionFr)
        self.instructionVi = try c.decode(String.self, forKey: .instructionVi)
        self.linkedUnitIds = try c.decode([String].self, forKey: .linkedUnitIds)
        self.type = try c.decode(ExerciseType.self, forKey: .type)

        switch type {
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
        try c.encode(sourcePage, forKey: .sourcePage)
        try c.encode(maxPoints, forKey: .maxPoints)
        try c.encode(titleFr, forKey: .titleFr)
        try c.encode(titleVi, forKey: .titleVi)
        try c.encode(instructionFr, forKey: .instructionFr)
        try c.encode(instructionVi, forKey: .instructionVi)
        try c.encode(linkedUnitIds, forKey: .linkedUnitIds)
        try c.encode(type, forKey: .type)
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

    public var itemCount: Int {
        switch payload {
        case .fillInBlank(let p): return p.items.count
        case .inlineChoice(let p): return p.items.count
        case .matchingPairs(let p): return p.pairs.count
        case .wordOrder(let p): return p.items.count
        case .crosswordGrid(let p): return p.words.count
        case .categorize(let p): return p.items.count
        case .listeningLiaison(let p): return p.promptsFr.count
        case .listeningClozePassage(let p): return p.promptsFr.count
        case .freeWriting(let p): return p.promptsFr.count
        case .labelDiagram(let p): return (p.clockItems?.count ?? 0) + (p.postcardSlots?.count ?? 0)
        }
    }

    /// Adapts this Bilan section into a standard `Exercise` so existing interactive views render it directly.
    public func asExercise() -> Exercise {
        Exercise(
            id: id,
            exerciseNumber: exerciseNumber,
            type: type,
            instructionFr: instructionFr,
            instructionVi: instructionVi,
            sourcePage: sourcePage,
            grammarTag: linkedUnitIds.first ?? id,
            difficulty: 2,
            points: maxPoints,
            hasAudio: false,
            cdTrackNumber: nil,
            audioFile: nil,
            example: nil,
            payload: payload
        )
    }
}
