import Foundation

public struct SentenceDiffToken: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable {
        case equal
        case accentOnly
        case hyphenMismatch
        case reordered
        case substituted
        case extra
        case missing
    }

    public let id: Int
    public let text: String
    public let kind: Kind
    public let expectedAlternative: String?

    public init(id: Int, text: String, kind: Kind, expectedAlternative: String? = nil) {
        self.id = id
        self.text = text
        self.kind = kind
        self.expectedAlternative = expectedAlternative
    }
}

public struct SentenceTransformEvaluation: Sendable, Equatable {
    public let result: EvaluationResult
    public let bestCanonicalAnswer: String
    public let userTokens: [SentenceDiffToken]
    public let expectedTokens: [SentenceDiffToken]
    public let diagnosticsVi: [String]

    public init(
        result: EvaluationResult,
        bestCanonicalAnswer: String,
        userTokens: [SentenceDiffToken],
        expectedTokens: [SentenceDiffToken],
        diagnosticsVi: [String]
    ) {
        self.result = result
        self.bestCanonicalAnswer = bestCanonicalAnswer
        self.userTokens = userTokens
        self.expectedTokens = expectedTokens
        self.diagnosticsVi = diagnosticsVi
    }
}

public enum SentenceDiffEngine {
    /// Evaluates a sentence transformation answer with word-level diff tokens and
    /// Vietnamese diagnostics for hyphen omissions, word order errors, accents, and verb/word changes.
    public static func evaluate(
        userInput: String,
        acceptedAnswers: [String],
        explanationVi: String
    ) -> SentenceTransformEvaluation {
        let trimmedUser = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let canonicalFallback = acceptedAnswers.first ?? ""

        guard !trimmedUser.isEmpty else {
            let expectedWords = tokenize(canonicalFallback)
            let expTokens = expectedWords.enumerated().map {
                SentenceDiffToken(id: $0.offset, text: $0.element, kind: .missing)
            }
            let res = EvaluationResult(
                status: .incorrect,
                canonicalAnswer: canonicalFallback,
                feedbackVi: "Bạn chưa nhập câu trả lời. Đáp án đúng: « \(canonicalFallback) ». \(explanationVi)"
            )
            return SentenceTransformEvaluation(
                result: res,
                bestCanonicalAnswer: canonicalFallback,
                userTokens: [],
                expectedTokens: expTokens,
                diagnosticsVi: ["Chưa nhập câu trả lời."]
            )
        }

        // 1. Exact / accent-only check via AnswerEvaluator (stripping trailing punctuation differences)
        let baseResult = AnswerEvaluator.evaluateSentence(
            userSentence: trimmedUser,
            acceptedSentences: acceptedAnswers,
            explanationVi: explanationVi
        )

        // 2. Pick the closest accepted sentence for the clearest word-level diff
        let bestExpected = bestMatchingCandidate(for: trimmedUser, among: acceptedAnswers)

        if baseResult.status == .correct {
            let words = tokenize(trimmedUser)
            let tokens = words.enumerated().map {
                SentenceDiffToken(id: $0.offset, text: $0.element, kind: .equal)
            }
            return SentenceTransformEvaluation(
                result: baseResult,
                bestCanonicalAnswer: bestExpected,
                userTokens: tokens,
                expectedTokens: tokenize(bestExpected).enumerated().map {
                    SentenceDiffToken(id: $0.offset, text: $0.element, kind: .equal)
                },
                diagnosticsVi: []
            )
        }

        // 3. Compute word-level diff against bestExpected
        let (userDiff, expectedDiff, diagnostics) = computeWordDiff(
            userSentence: trimmedUser,
            expectedSentence: bestExpected
        )

        let feedback: String
        switch baseResult.status {
        case .correct:
            feedback = explanationVi
        case .accentWarning:
            feedback = "Đúng cấu trúc nhưng kiểm tra dấu tiếng Pháp: « \(bestExpected) ». \(explanationVi)"
        case .incorrect:
            if let primaryHint = diagnostics.first {
                feedback = "\(primaryHint) Câu chuẩn: « \(bestExpected) ». \(explanationVi)"
            } else {
                feedback = "Câu chuẩn: « \(bestExpected) ». \(explanationVi)"
            }
        }

        return SentenceTransformEvaluation(
            result: EvaluationResult(
                status: baseResult.status,
                canonicalAnswer: bestExpected,
                feedbackVi: feedback
            ),
            bestCanonicalAnswer: bestExpected,
            userTokens: userDiff,
            expectedTokens: expectedDiff,
            diagnosticsVi: diagnostics
        )
    }

    /// Evaluates multi-blank sentence transformations (e.g. rewriting a sentence in two equivalent forms
    /// such as `Il y a ... que` and `Ça fait ... que`). For 2-blank prompts, automatically accepts either
    /// ordering of the two rewrites so learners are never penalized for writing the second form first.
    public static func evaluateMultiple(
        userInputs: [String],
        blanks: [FillInBlankPayload.BlankSpec],
        explanationVi: String
    ) -> [SentenceTransformEvaluation] {
        guard !blanks.isEmpty else { return [] }
        let padded = (0..<blanks.count).map { idx in
            idx < userInputs.count ? userInputs[idx] : ""
        }

        func scoreValue(_ status: GradeStatus) -> Int {
            switch status {
            case .correct: return 3
            case .accentWarning: return 2
            case .incorrect: return 0
            }
        }

        let direct = blanks.enumerated().map { idx, spec in
            evaluate(userInput: padded[idx], acceptedAnswers: spec.accepted, explanationVi: explanationVi)
        }

        if blanks.count == 2 {
            let swapped0 = evaluate(userInput: padded[0], acceptedAnswers: blanks[1].accepted, explanationVi: explanationVi)
            let swapped1 = evaluate(userInput: padded[1], acceptedAnswers: blanks[0].accepted, explanationVi: explanationVi)
            let directScore = scoreValue(direct[0].result.status) + scoreValue(direct[1].result.status)
            let swappedScore = scoreValue(swapped0.result.status) + scoreValue(swapped1.result.status)
            if swappedScore > directScore {
                return [swapped0, swapped1]
            }
        }

        return direct
    }

    // MARK: - Tokenization & Candidate Selection

    /// Splits a French sentence into display words while stripping standalone sentence-end punctuation.
    public static func tokenize(_ sentence: String) -> [String] {
        let cleaned = sentence
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .replacingOccurrences(of: "' ", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let raw = cleaned.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var tokens: [String] = []
        let punctSet = CharacterSet(charactersIn: ".,!?;:«»\"()")

        for word in raw {
            let stripped = word.trimmingCharacters(in: punctSet)
            if !stripped.isEmpty {
                tokens.append(stripped)
            }
        }
        return tokens
    }

    private static func normToken(_ token: String) -> String {
        AnswerEvaluator.normalize(token, stripTrailingPunctuation: true)
    }

    private static func foldedToken(_ token: String) -> String {
        AnswerEvaluator.foldDiacritics(normToken(token))
    }

    private static func stripHyphens(_ token: String) -> String {
        foldedToken(token).replacingOccurrences(of: "-", with: "")
    }

    private static func bestMatchingCandidate(for userInput: String, among candidates: [String]) -> String {
        guard candidates.count > 1 else { return candidates.first ?? "" }
        let userWords = tokenize(userInput).map(foldedToken)
        let normUser = AnswerEvaluator.normalize(userInput, stripTrailingPunctuation: true)
        let foldUser = AnswerEvaluator.foldDiacritics(normUser)

        // Prefer exact or accent-only match first
        if let exact = candidates.first(where: {
            AnswerEvaluator.normalize($0, stripTrailingPunctuation: true) == normUser
        }) {
            return exact
        }
        if let accentMatch = candidates.first(where: {
            AnswerEvaluator.foldDiacritics(AnswerEvaluator.normalize($0, stripTrailingPunctuation: true)) == foldUser
        }) {
            return accentMatch
        }

        // Otherwise pick candidate with highest LCS similarity (tie-break by smallest length delta)
        var best = candidates[0]
        var bestScore = Int.min
        for cand in candidates {
            let candWords = tokenize(cand).map(foldedToken)
            let lcsLen = lcsLength(userWords, candWords)
            let penalty = abs(userWords.count - candWords.count)
            let score = lcsLen * 10 - penalty
            if score > bestScore {
                bestScore = score
                best = cand
            }
        }
        return best
    }

    // MARK: - Word-Level LCS Alignment & Diagnostics

    private static func computeWordDiff(
        userSentence: String,
        expectedSentence: String
    ) -> ([SentenceDiffToken], [SentenceDiffToken], [String]) {
        let uWords = tokenize(userSentence)
        let eWords = tokenize(expectedSentence)

        let uFold = uWords.map(foldedToken)
        let eFold = eWords.map(foldedToken)

        // Build LCS DP table on folded tokens (so accent-only differences align directly!)
        let m = uWords.count
        let n = eWords.count
        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        if m > 0 && n > 0 {
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    if uFold[i] == eFold[j] {
                        dp[i][j] = dp[i + 1][j + 1] + 1
                    } else {
                        dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                    }
                }
            }
        }

        // Backtrack matched pairs (i, j)
        var matchedUser = Set<Int>()
        var matchedExp = Set<Int>()
        var matchMapUserToExp: [Int: Int] = [:]
        var matchMapExpToUser: [Int: Int] = [:]

        var i = 0, j = 0
        while i < m && j < n {
            if uFold[i] == eFold[j] {
                matchedUser.insert(i)
                matchedExp.insert(j)
                matchMapUserToExp[i] = j
                matchMapExpToUser[j] = i
                i += 1
                j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }

        var userKinds = Array(repeating: SentenceDiffToken.Kind.extra, count: m)
        var userAlt = Array<String?>(repeating: nil, count: m)
        var expKinds = Array(repeating: SentenceDiffToken.Kind.missing, count: n)

        var accentIssues: [String] = []
        var hyphenIssues: [String] = []
        var reorderIssues: [String] = []
        var substitutionIssues: [(String, String)] = []

        // 1. Mark exact & accent-only matches from LCS
        for (uIdx, eIdx) in matchMapUserToExp {
            if normToken(uWords[uIdx]) == normToken(eWords[eIdx]) {
                userKinds[uIdx] = .equal
                expKinds[eIdx] = .equal
            } else {
                userKinds[uIdx] = .accentOnly
                userAlt[uIdx] = eWords[eIdx]
                expKinds[eIdx] = .accentOnly
                accentIssues.append("« \(uWords[uIdx]) » → « \(eWords[eIdx]) »")
            }
        }

        // 2. Detect hyphen split/merge mismatches!
        //    Case A: Expected has hyphenated word (e.g. "Voyagez-vous" or "rentre-t-il"),
        //            User wrote separated words ("Voyagez", "vous") or without hyphen ("Voyagezvous").
        var resolvedUser = matchedUser
        var resolvedExp = matchedExp

        for eIdx in 0..<n where !resolvedExp.contains(eIdx) {
            let eWord = eWords[eIdx]
            let eParts = eWord.split(separator: "-").map { foldedToken(String($0)) }

            if eParts.count >= 2 {
                // Look for consecutive unmatched user tokens matching eParts
                if m >= eParts.count {
                    for start in 0...(m - eParts.count) {
                        let range = start..<(start + eParts.count)
                        if range.allSatisfy({ !resolvedUser.contains($0) }) {
                            let uSlice = range.map { uFold[$0] }
                            if uSlice == eParts {
                                for k in range {
                                    userKinds[k] = .hyphenMismatch
                                    userAlt[k] = eWord
                                    resolvedUser.insert(k)
                                }
                                expKinds[eIdx] = .hyphenMismatch
                                resolvedExp.insert(eIdx)
                                hyphenIssues.append(eWord)
                                break
                            }
                        }
                    }
                }
            }
            // Case B: Single token differs only by hyphens (e.g. "Voyagezvous" vs "Voyagez-vous", "estce" vs "est-ce")
            if !resolvedExp.contains(eIdx) {
                let eStripped = stripHyphens(eWord)
                if let uIdx = (0..<m).first(where: { !resolvedUser.contains($0) && stripHyphens(uWords[$0]) == eStripped && uFold[$0] != eFold[eIdx] }) {
                    userKinds[uIdx] = .hyphenMismatch
                    userAlt[uIdx] = eWord
                    expKinds[eIdx] = .hyphenMismatch
                    resolvedUser.insert(uIdx)
                    resolvedExp.insert(eIdx)
                    hyphenIssues.append(eWord)
                }
            }
        }

        //    Case C: User wrote hyphenated word ("Est-ce-que") where expected has separate words ("Est-ce", "que")
        for uIdx in 0..<m where !resolvedUser.contains(uIdx) {
            let uWord = uWords[uIdx]
            let uParts = uWord.split(separator: "-").map { foldedToken(String($0)) }
            if uParts.count >= 2 && n >= uParts.count {
                for start in 0...(n - uParts.count) {
                    let range = start..<(start + uParts.count)
                    if range.allSatisfy({ !resolvedExp.contains($0) }) {
                        let eSlice = range.map { eFold[$0] }
                        if eSlice == uParts {
                            let expectedJoined = range.map { eWords[$0] }.joined(separator: " ")
                            userKinds[uIdx] = .hyphenMismatch
                            userAlt[uIdx] = expectedJoined
                            resolvedUser.insert(uIdx)
                            for k in range {
                                expKinds[k] = .hyphenMismatch
                                resolvedExp.insert(k)
                            }
                            hyphenIssues.append(expectedJoined)
                            break
                        }
                    }
                }
            }
        }

        // 3. Detect reordered words (unmatched user word exists in unmatched expected words at a different spot)
        for uIdx in 0..<m where !resolvedUser.contains(uIdx) {
            if let eIdx = (0..<n).first(where: { !resolvedExp.contains($0) && uFold[uIdx] == eFold[$0] }) {
                userKinds[uIdx] = .reordered
                userAlt[uIdx] = eWords[eIdx]
                expKinds[eIdx] = .reordered
                resolvedUser.insert(uIdx)
                resolvedExp.insert(eIdx)
                reorderIssues.append(eWords[eIdx])
            }
        }

        // 4. Pair remaining unmatched tokens between consecutive anchors as substitutions (e.g. wrong verb conjugation)
        let remainingU = (0..<m).filter { !resolvedUser.contains($0) }
        let remainingE = (0..<n).filter { !resolvedExp.contains($0) }
        let pairCount = min(remainingU.count, remainingE.count)
        for p in 0..<pairCount {
            let uIdx = remainingU[p]
            let eIdx = remainingE[p]
            userKinds[uIdx] = .substituted
            userAlt[uIdx] = eWords[eIdx]
            expKinds[eIdx] = .substituted
            resolvedUser.insert(uIdx)
            resolvedExp.insert(eIdx)
            substitutionIssues.append((uWords[uIdx], eWords[eIdx]))
        }

        // 5. Assemble clear Vietnamese diagnostics
        var diagnostics: [String] = []
        if !hyphenIssues.isEmpty {
            let sample = hyphenIssues.prefix(2).map { "« \($0) »" }.joined(separator: ", ")
            diagnostics.append("Thiếu/sai dấu gạch nối (-): viết đúng là \(sample).")
        }
        if !reorderIssues.isEmpty {
            let sample = reorderIssues.prefix(3).map { "« \($0) »" }.joined(separator: ", ")
            diagnostics.append("Sai trật tự từ (\(sample)) — kiểm tra lại đảo ngữ hoặc vị trí phủ định.")
        }
        if !substitutionIssues.isEmpty {
            let sample = substitutionIssues.prefix(2).map { "« \($0.0) » → « \($0.1) »" }.joined(separator: ", ")
            diagnostics.append("Sai chia động từ / chọn từ: \(sample).")
        }
        if !accentIssues.isEmpty {
            let sample = accentIssues.prefix(2).joined(separator: ", ")
            diagnostics.append("Kiểm tra dấu tiếng Pháp: \(sample).")
        }

        let missingWords = (0..<n).filter { expKinds[$0] == .missing }.map { eWords[$0] }
        if !missingWords.isEmpty {
            let sample = missingWords.prefix(3).map { "« \($0) »" }.joined(separator: ", ")
            diagnostics.append("Còn thiếu từ: \(sample).")
        }
        let extraWords = (0..<m).filter { userKinds[$0] == .extra }.map { uWords[$0] }
        if !extraWords.isEmpty {
            let sample = extraWords.prefix(3).map { "« \($0) »" }.joined(separator: ", ")
            diagnostics.append("Thừa từ: \(sample).")
        }

        let userTokens = uWords.enumerated().map { idx, text in
            SentenceDiffToken(id: idx, text: text, kind: userKinds[idx], expectedAlternative: userAlt[idx])
        }
        let expectedTokens = eWords.enumerated().map { idx, text in
            SentenceDiffToken(id: idx, text: text, kind: expKinds[idx])
        }

        return (userTokens, expectedTokens, diagnostics)
    }

    private static func lcsLength(_ a: [String], _ b: [String]) -> Int {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var dp = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                if a[i] == b[j] {
                    dp[i][j] = dp[i + 1][j + 1] + 1
                } else {
                    dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }
        return dp[0][0]
    }
}
