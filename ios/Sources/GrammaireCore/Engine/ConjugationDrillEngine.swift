import Foundation

public enum DrillTense: String, Codable, CaseIterable, Identifiable, Sendable {
    case present
    case imperatif
    case mixed

    public var id: String { rawValue }

    public var labelFr: String {
        switch self {
        case .present: return "Présent"
        case .imperatif: return "Impératif"
        case .mixed: return "Mix"
        }
    }
}

public enum DrillInputMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case multipleChoice
    case typing

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .multipleChoice: return "Fast Choice"
        case .typing: return "Type Form"
        }
    }
}

public enum DrillVerbScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case all
    case core
    case group1
    case group3

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .all: return "All 21"
        case .core: return "Core 8"
        case .group1: return "Group 1"
        case .group3: return "Group 3"
        }
    }
}

public struct ConjugationDrillQuestion: Identifiable, Sendable, Equatable {
    public let id: String
    public let verbInfinitive: String
    public let meaningVi: String
    public let unitRef: Int
    public let tense: DrillTense          // Always .present or .imperatif
    public let pronounLabel: String       // e.g. "je / j'", "vous", "(tu)"
    public let expectedForm: String       // e.g. "vais", "faites", "Sache"
    public let acceptedAnswers: [String]  // bare form + full pronoun form
    public let spokenFrench: String       // e.g. "je vais", "vous faites", "Sache !"
    public let choices: [String]          // 4 unique options including expectedForm
    public let notesVi: String

    public init(
        id: String,
        verbInfinitive: String,
        meaningVi: String,
        unitRef: Int,
        tense: DrillTense,
        pronounLabel: String,
        expectedForm: String,
        acceptedAnswers: [String],
        spokenFrench: String,
        choices: [String],
        notesVi: String
    ) {
        self.id = id
        self.verbInfinitive = verbInfinitive
        self.meaningVi = meaningVi
        self.unitRef = unitRef
        self.tense = tense
        self.pronounLabel = pronounLabel
        self.expectedForm = expectedForm
        self.acceptedAnswers = acceptedAnswers
        self.spokenFrench = spokenFrench
        self.choices = choices
        self.notesVi = notesVi
    }
}

public struct ConjugationDrillScoreOutcome: Sendable, Equatable {
    public let pointsAwarded: Int
    public let multiplierLabel: String?
    public let newCombo: Int
    public let isAccentWarning: Bool

    public init(pointsAwarded: Int, multiplierLabel: String?, newCombo: Int, isAccentWarning: Bool) {
        self.pointsAwarded = pointsAwarded
        self.multiplierLabel = multiplierLabel
        self.newCombo = newCombo
        self.isAccentWarning = isAccentWarning
    }
}

public enum ConjugationDrillEngine {
    private static let coreVerbInfinitives: Set<String> = [
        "être", "avoir", "aller", "faire", "venir", "pouvoir", "vouloir", "devoir"
    ]

    /// Filters verbs according to the selected scope.
    public static func filterVerbs(_ verbs: [VerbConjugation], scope: DrillVerbScope) -> [VerbConjugation] {
        let filtered: [VerbConjugation]
        switch scope {
        case .all:
            filtered = verbs
        case .core:
            filtered = verbs.filter { coreVerbInfinitives.contains($0.infinitive.lowercased()) }
        case .group1:
            filtered = verbs.filter { $0.group == 1 }
        case .group3:
            filtered = verbs.filter { $0.group == 3 || $0.group == 0 }
        }
        return filtered.isEmpty ? verbs : filtered
    }

    /// Generates the full pool of unique conjugation prompts for a verb list and tense selection.
    public static func buildQuestionPool(
        verbs: [VerbConjugation],
        tense: DrillTense,
        scope: DrillVerbScope = .all
    ) -> [ConjugationDrillQuestion] {
        let scoped = filterVerbs(verbs, scope: scope)
        let globalFormPool = collectAllForms(from: verbs)
        var questions: [ConjugationDrillQuestion] = []

        for verb in scoped {
            if tense == .present || tense == .mixed {
                for row in verb.present.orderedRows {
                    let parsed = extractVerbForm(fromPresentCell: row.form)
                    guard !parsed.bareForm.isEmpty else { continue }

                    var accepted = [parsed.bareForm]
                    for variant in parsed.fullVariants where !accepted.contains(variant) {
                        accepted.append(variant)
                    }

                    let choices = makeChoices(
                        correct: parsed.bareForm,
                        sameVerbPool: collectVerbForms(from: verb),
                        fallbackPool: globalFormPool
                    )

                    questions.append(
                        ConjugationDrillQuestion(
                            id: "\(verb.infinitive)_pres_\(row.pronoun)",
                            verbInfinitive: verb.infinitive,
                            meaningVi: verb.meaningVi,
                            unitRef: verb.unitRef,
                            tense: .present,
                            pronounLabel: parsed.displayPronoun,
                            expectedForm: parsed.bareForm,
                            acceptedAnswers: accepted,
                            spokenFrench: parsed.spokenPhrase,
                            choices: choices,
                            notesVi: verb.notesVi
                        )
                    )
                }
            }

            if (tense == .imperatif || tense == .mixed) && !verb.imperatif.isEmpty {
                let impPersons = ["(tu)", "(nous)", "(vous)"]
                for (idx, rawForm) in verb.imperatif.enumerated() {
                    let cleanForm = rawForm
                        .replacingOccurrences(of: "!", with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanForm.isEmpty else { continue }
                    let person = idx < impPersons.count ? impPersons[idx] : "(imp.)"
                    let choices = makeChoices(
                        correct: cleanForm,
                        sameVerbPool: collectVerbForms(from: verb),
                        fallbackPool: globalFormPool
                    )

                    questions.append(
                        ConjugationDrillQuestion(
                            id: "\(verb.infinitive)_imp_\(idx)",
                            verbInfinitive: verb.infinitive,
                            meaningVi: verb.meaningVi,
                            unitRef: verb.unitRef,
                            tense: .imperatif,
                            pronounLabel: person,
                            expectedForm: cleanForm,
                            acceptedAnswers: [cleanForm, "\(cleanForm) !", "\(cleanForm)!"],
                            spokenFrench: rawForm,
                            choices: choices,
                            notesVi: verb.notesVi
                        )
                    )
                }
            }
        }
        return questions
    }

    /// Evaluates a user's answer (either tapped choice or typed string) for a drill question.
    public static func evaluate(
        userAnswer: String,
        question: ConjugationDrillQuestion
    ) -> EvaluationResult {
        AnswerEvaluator.evaluateBlank(
            userInput: userAnswer,
            acceptedAnswers: question.acceptedAnswers,
            explanationVi: question.notesVi
        )
    }

    /// Calculates arcade score & combo streak update for a graded response.
    public static func score(
        status: GradeStatus,
        currentCombo: Int,
        inputMode: DrillInputMode
    ) -> ConjugationDrillScoreOutcome {
        let base = (inputMode == .typing) ? 15 : 10
        switch status {
        case .correct:
            let nextCombo = currentCombo + 1
            let (mult, label): (Double, String?) = {
                if nextCombo >= 10 { return (3.0, "3×") }
                if nextCombo >= 5 { return (2.0, "2×") }
                if nextCombo >= 3 { return (1.5, "1.5×") }
                return (1.0, nil)
            }()
            let pts = Int((Double(base) * mult).rounded())
            return ConjugationDrillScoreOutcome(
                pointsAwarded: pts,
                multiplierLabel: label,
                newCombo: nextCombo,
                isAccentWarning: false
            )

        case .accentWarning:
            // Preserve streak on accent-only slip and award partial credit
            return ConjugationDrillScoreOutcome(
                pointsAwarded: max(5, base / 2),
                multiplierLabel: "Accent",
                newCombo: max(1, currentCombo),
                isAccentWarning: true
            )

        case .incorrect:
            return ConjugationDrillScoreOutcome(
                pointsAwarded: 0,
                multiplierLabel: nil,
                newCombo: 0,
                isAccentWarning: false
            )
        }
    }

    // MARK: - Helpers

    private struct ParsedPresentCell {
        let displayPronoun: String
        let bareForm: String
        let spokenPhrase: String
        let fullVariants: [String]
    }

    private static func extractVerbForm(fromPresentCell raw: String) -> ParsedPresentCell {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // Elided j' (e.g. "j'appelle", "j'ai", "j'écris")
        if lower.hasPrefix("j'") || lower.hasPrefix("j’") {
            let idx = trimmed.index(trimmed.startIndex, offsetBy: 2)
            let bare = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
            return ParsedPresentCell(
                displayPronoun: "j'",
                bareForm: bare,
                spokenPhrase: trimmed,
                fullVariants: [trimmed, "j'\(bare)"]
            )
        }

        // Composite subject "il / elle / on va" or "ils / elles vont"
        if let slashSplit = trimmed.components(separatedBy: " ").last, !slashSplit.isEmpty {
            let prefixWords = trimmed.dropLast(slashSplit.count).trimmingCharacters(in: .whitespaces)
            let lowerPrefix = prefixWords.lowercased()
            if lowerPrefix.contains("elle") && lowerPrefix.contains("on") {
                return ParsedPresentCell(
                    displayPronoun: "il / elle / on",
                    bareForm: slashSplit,
                    spokenPhrase: "il \(slashSplit)",
                    fullVariants: ["il \(slashSplit)", "elle \(slashSplit)", "on \(slashSplit)"]
                )
            }
            if lowerPrefix.contains("ils") && lowerPrefix.contains("elles") {
                return ParsedPresentCell(
                    displayPronoun: "ils / elles",
                    bareForm: slashSplit,
                    spokenPhrase: "ils \(slashSplit)",
                    fullVariants: ["ils \(slashSplit)", "elles \(slashSplit)"]
                )
            }
            return ParsedPresentCell(
                displayPronoun: prefixWords.isEmpty ? "il" : prefixWords,
                bareForm: slashSplit,
                spokenPhrase: trimmed,
                fullVariants: [trimmed]
            )
        }

        return ParsedPresentCell(displayPronoun: "", bareForm: trimmed, spokenPhrase: trimmed, fullVariants: [trimmed])
    }

    private static func collectVerbForms(from verb: VerbConjugation) -> [String] {
        var forms: [String] = []
        for row in verb.present.orderedRows {
            let bare = extractVerbForm(fromPresentCell: row.form).bareForm
            if !bare.isEmpty { forms.append(bare) }
        }
        for imp in verb.imperatif {
            let clean = imp.replacingOccurrences(of: "!", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { forms.append(clean) }
        }
        return forms
    }

    private static func collectAllForms(from verbs: [VerbConjugation]) -> [String] {
        verbs.flatMap { collectVerbForms(from: $0) }
    }

    private static func makeChoices(
        correct: String,
        sameVerbPool: [String],
        fallbackPool: [String]
    ) -> [String] {
        let correctLower = correct.lowercased()
        let isCapitalized = correct.first?.isUppercase == true

        func formatOption(_ s: String) -> String {
            guard isCapitalized, let first = s.first else { return s.lowercased() }
            return String(first).uppercased() + s.dropFirst().lowercased()
        }

        var selected: [String] = [correct]
        var seenLower: Set<String> = [correctLower]

        for candidate in sameVerbPool.shuffled() {
            let formatted = formatOption(candidate)
            let low = formatted.lowercased()
            if seenLower.insert(low).inserted {
                selected.append(formatted)
                if selected.count == 4 { break }
            }
        }

        if selected.count < 4 {
            for candidate in fallbackPool.shuffled() {
                let formatted = formatOption(candidate)
                let low = formatted.lowercased()
                if seenLower.insert(low).inserted {
                    selected.append(formatted)
                    if selected.count == 4 { break }
                }
            }
        }

        return selected.shuffled()
    }
}
