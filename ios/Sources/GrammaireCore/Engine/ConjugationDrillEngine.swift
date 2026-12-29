import Foundation

public enum DrillTense: String, Codable, CaseIterable, Identifiable, Sendable {
    case present
    case passeCompose
    case imparfait
    case futur
    case imperatif
    case mixed
    case mixedA2

    public var id: String { rawValue }

    public var labelFr: String {
        switch self {
        case .present: return "Présent"
        case .passeCompose: return "Passé comp."
        case .imparfait: return "Imparfait"
        case .futur: return "Futur"
        case .imperatif: return "Impératif"
        case .mixed: return "Mix A1"
        case .mixedA2: return "All 5"
        }
    }

    public var badgeLabel: String {
        switch self {
        case .present: return "PRÉSENT"
        case .passeCompose: return "PASSÉ COMPOSÉ"
        case .imparfait: return "IMPARFAIT"
        case .futur: return "FUTUR SIMPLE"
        case .imperatif: return "IMPÉRATIF"
        case .mixed: return "MIX A1"
        case .mixedA2: return "ALL 5"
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
    case a1
    case a2New
    case core
    case group1
    case group3
    case pronominal

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .all: return "All 41"
        case .a1: return "A1 · 21"
        case .a2New: return "A2 · +20"
        case .core: return "Core 8"
        case .group1: return "Group 1"
        case .group3: return "Group 3"
        case .pronominal: return "Pronominal"
        }
    }
}

public struct ConjugationDrillQuestion: Identifiable, Sendable, Equatable {
    public let id: String
    public let verbInfinitive: String
    public let meaningVi: String
    public let unitRef: Int
    public let tense: DrillTense          // Concrete tense (.present, .passeCompose, .imparfait, .futur, .imperatif)
    public let pronounLabel: String       // e.g. "je / j'", "vous", "(tu)"
    public let expectedForm: String       // e.g. "vais", "ai parlé", "suis allé", "Sache"
    public let acceptedAnswers: [String]  // bare form + gender variants + full pronoun form
    public let spokenFrench: String       // e.g. "je vais", "j'ai parlé", "Sache !"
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
        case .a1:
            filtered = verbs.filter { $0.effectiveLevel == .a1 }
        case .a2New:
            filtered = verbs.filter { $0.effectiveLevel == .a2 }
        case .core:
            filtered = verbs.filter { coreVerbInfinitives.contains($0.infinitive.lowercased()) }
        case .group1:
            filtered = verbs.filter { $0.group == 1 }
        case .group3:
            filtered = verbs.filter { $0.group == 3 || $0.group == 0 }
        case .pronominal:
            filtered = verbs.filter { $0.isPronominal }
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
        let concreteTenses = resolveConcreteTenses(for: tense)
        var questions: [ConjugationDrillQuestion] = []

        // Build per-tense distractor pools so Passé composé distractors look like Passé composé, etc.
        var globalPoolByTense: [DrillTense: [String]] = [:]
        for ct in concreteTenses {
            globalPoolByTense[ct] = verbs.flatMap { collectVerbForms(from: $0, tense: ct) }
        }
        let allGlobalForms = verbs.flatMap { collectAllForms(from: $0) }

        for verb in scoped {
            for ct in concreteTenses {
                let sameVerbSameTense = collectVerbForms(from: verb, tense: ct)
                let sameVerbAll = collectAllForms(from: verb)
                let fallbackPool = (globalPoolByTense[ct] ?? []) + allGlobalForms

                if ct == .imperatif {
                    guard !verb.imperatif.isEmpty else { continue }
                    let impPersons = ["(tu)", "(nous)", "(vous)"]
                    for (idx, rawForm) in verb.imperatif.enumerated() {
                        let cleanForm = rawForm
                            .replacingOccurrences(of: "!", with: "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanForm.isEmpty else { continue }
                        let person = idx < impPersons.count ? impPersons[idx] : "(imp.)"
                        let choices = makeChoices(
                            correct: cleanForm,
                            sameVerbPool: sameVerbSameTense + sameVerbAll,
                            fallbackPool: fallbackPool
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
                    continue
                }

                guard let formsTable = formsTable(for: verb, tense: ct) else { continue }
                for row in formsTable.orderedRows {
                    let parsed = extractVerbForm(fromCell: row.form)
                    guard !parsed.bareForm.isEmpty else { continue }

                    var accepted = parsed.bareVariants
                    for variant in parsed.fullVariants where !accepted.contains(variant) {
                        accepted.append(variant)
                    }

                    let choices = makeChoices(
                        correct: parsed.bareForm,
                        sameVerbPool: sameVerbSameTense + sameVerbAll,
                        fallbackPool: fallbackPool
                    )

                    questions.append(
                        ConjugationDrillQuestion(
                            id: "\(verb.infinitive)_\(ct.rawValue)_\(row.pronoun)",
                            verbInfinitive: verb.infinitive,
                            meaningVi: verb.meaningVi,
                            unitRef: verb.unitRef,
                            tense: ct,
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

    private static func resolveConcreteTenses(for tense: DrillTense) -> [DrillTense] {
        switch tense {
        case .present: return [.present]
        case .passeCompose: return [.passeCompose]
        case .imparfait: return [.imparfait]
        case .futur: return [.futur]
        case .imperatif: return [.imperatif]
        case .mixed: return [.present, .imperatif]
        case .mixedA2: return [.present, .passeCompose, .imparfait, .futur, .imperatif]
        }
    }

    private static func formsTable(for verb: VerbConjugation, tense: DrillTense) -> VerbConjugation.PresentForms? {
        switch tense {
        case .present: return verb.present
        case .passeCompose: return verb.passeCompose
        case .imparfait: return verb.imparfait
        case .futur: return verb.futur
        case .imperatif, .mixed, .mixedA2: return nil
        }
    }

    private struct ParsedCell {
        let displayPronoun: String
        let bareForm: String
        let bareVariants: [String]
        let spokenPhrase: String
        let fullVariants: [String]
    }

    /// Expands optional gender/plural markers like "allé(e)", "allé(e)s", "allé(e)(s)", "assis(es)"
    /// into canonical display form + all valid written variants.
    private static func expandAgreementVariants(_ raw: String) -> (canonical: String, variants: [String]) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("(") else {
            return (trimmed, [trimmed])
        }
        var results: [String] = []
        func appendUnique(_ s: String) {
            let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty && !results.contains(clean) {
                results.append(clean)
            }
        }

        if trimmed.contains("(e)(s)") {
            let base = trimmed.replacingOccurrences(of: "(e)(s)", with: "")
            let mascPl = base + "s"
            let femSg = base + "e"
            let femPl = base + "es"
            appendUnique(base)
            appendUnique(femSg)
            appendUnique(mascPl)
            appendUnique(femPl)
            appendUnique(trimmed)
            return (base, results)
        }
        if trimmed.contains("(e)s") {
            let mascPl = trimmed.replacingOccurrences(of: "(e)s", with: "s")
            let femPl = trimmed.replacingOccurrences(of: "(e)s", with: "es")
            appendUnique(mascPl)
            appendUnique(femPl)
            appendUnique(trimmed)
            return (mascPl, results)
        }
        if trimmed.contains("(es)") {
            let masc = trimmed.replacingOccurrences(of: "(es)", with: "")
            let fem = trimmed.replacingOccurrences(of: "(es)", with: "es")
            appendUnique(masc)
            appendUnique(fem)
            appendUnique(trimmed)
            return (masc, results)
        }
        if trimmed.contains("(e)") {
            let masc = trimmed.replacingOccurrences(of: "(e)", with: "")
            let fem = trimmed.replacingOccurrences(of: "(e)", with: "e")
            appendUnique(masc)
            appendUnique(fem)
            appendUnique(trimmed)
            return (masc, results)
        }

        let stripped = trimmed
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        appendUnique(stripped)
        appendUnique(trimmed)
        return (stripped, results)
    }

    private static func extractVerbForm(fromCell raw: String) -> ParsedCell {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // Elided j' (e.g. "j'appelle", "j'ai parlé", "j'irai")
        if lower.hasPrefix("j'") || lower.hasPrefix("j’") {
            let idx = trimmed.index(trimmed.startIndex, offsetBy: 2)
            let rest = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
            let expanded = expandAgreementVariants(rest)
            let fulls = expanded.variants.map { "j'\($0)" }
            return ParsedCell(
                displayPronoun: "j'",
                bareForm: expanded.canonical,
                bareVariants: expanded.variants,
                spokenPhrase: "j'\(expanded.canonical)",
                fullVariants: fulls
            )
        }

        // Known subject pronoun prefixes (longest first so "il / elle / on " matches before "il ")
        let prefixRules: [(prefix: String, display: String, spokenSubjects: [String])] = [
            ("il / elle / on ", "il / elle / on", ["il", "elle", "on"]),
            ("ils / elles ", "ils / elles", ["ils", "elles"]),
            ("nous ", "nous", ["nous"]),
            ("vous ", "vous", ["vous"]),
            ("je ", "je", ["je"]),
            ("tu ", "tu", ["tu"]),
            ("il ", "il", ["il"])
        ]

        for rule in prefixRules {
            if lower.hasPrefix(rule.prefix) {
                let idx = trimmed.index(trimmed.startIndex, offsetBy: rule.prefix.count)
                let rest = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
                let expanded = expandAgreementVariants(rest)
                var fulls: [String] = []
                for subj in rule.spokenSubjects {
                    for v in expanded.variants {
                        let candidate = "\(subj) \(v)"
                        if !fulls.contains(candidate) { fulls.append(candidate) }
                    }
                }
                let primarySubj = rule.spokenSubjects.first ?? rule.display
                return ParsedCell(
                    displayPronoun: rule.display,
                    bareForm: expanded.canonical,
                    bareVariants: expanded.variants,
                    spokenPhrase: "\(primarySubj) \(expanded.canonical)",
                    fullVariants: fulls
                )
            }
        }

        let expanded = expandAgreementVariants(trimmed)
        return ParsedCell(
            displayPronoun: "",
            bareForm: expanded.canonical,
            bareVariants: expanded.variants,
            spokenPhrase: expanded.canonical,
            fullVariants: expanded.variants
        )
    }

    private static func collectVerbForms(from verb: VerbConjugation, tense: DrillTense) -> [String] {
        if tense == .imperatif {
            return verb.imperatif.compactMap { imp in
                let clean = imp.replacingOccurrences(of: "!", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                return clean.isEmpty ? nil : clean
            }
        }
        guard let table = formsTable(for: verb, tense: tense) else { return [] }
        return table.orderedRows.compactMap { row in
            let bare = extractVerbForm(fromCell: row.form).bareForm
            return bare.isEmpty ? nil : bare
        }
    }

    private static func collectAllForms(from verb: VerbConjugation) -> [String] {
        var forms: [String] = []
        for t in [DrillTense.present, .passeCompose, .imparfait, .futur, .imperatif] {
            forms.append(contentsOf: collectVerbForms(from: verb, tense: t))
        }
        return forms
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
