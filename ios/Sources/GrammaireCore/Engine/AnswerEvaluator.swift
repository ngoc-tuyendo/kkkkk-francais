import Foundation

public enum GradeStatus: String, Codable, Sendable, Equatable {
    case correct
    case accentWarning = "accent_warning"
    case incorrect
}

public struct EvaluationResult: Sendable, Equatable {
    public let status: GradeStatus
    public let canonicalAnswer: String
    public let feedbackVi: String

    public init(status: GradeStatus, canonicalAnswer: String, feedbackVi: String) {
        self.status = status
        self.canonicalAnswer = canonicalAnswer
        self.feedbackVi = feedbackVi
    }
}

public enum AnswerEvaluator {
    /// Normalizes French text for comparison: trims whitespace, collapses multiple spaces,
    /// unifies apostrophes (`’` -> `'`), lowercases, and optionally strips trailing punctuation.
    public static func normalize(_ text: String, stripTrailingPunctuation: Bool = false) -> String {
        var result = text
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        // Collapse repeated spaces
        while result.contains("  ") {
            result = result.replacingOccurrences(of: "  ", with: " ")
        }
        // Remove space immediately after elided l' (e.g., "l' homme" -> "l'homme")
        result = result.replacingOccurrences(of: "' ", with: "'")
        // Normalize French typographic spacing before high punctuation (?, !, :, ;)
        for mark in ["?", "!", ":", ";"] {
            result = result.replacingOccurrences(of: " \(mark)", with: mark)
        }

        if stripTrailingPunctuation {
            while let last = result.last, [".", "!", "?", ";", ","].contains(last) {
                result.removeLast()
            }
            result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }

    /// Removes French diacritics (`é -> e`, `ê -> e`, `ç -> c`, etc.) for accent-tolerance detection.
    public static func foldDiacritics(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
    }

    /// Evaluates a user's single blank or short answer against accepted answers.
    public static func evaluateBlank(
        userInput: String,
        acceptedAnswers: [String],
        explanationVi: String
    ) -> EvaluationResult {
        let canonical = acceptedAnswers.first ?? ""
        let normalizedInput = normalize(userInput)
        guard !normalizedInput.isEmpty else {
            return EvaluationResult(
                status: .incorrect,
                canonicalAnswer: canonical,
                feedbackVi: "Bạn chưa điền đáp án. Đáp án đúng: \(canonical). \(explanationVi)"
            )
        }

        let normalizedAccepted = acceptedAnswers.map { normalize($0) }
        if normalizedAccepted.contains(normalizedInput) {
            return EvaluationResult(
                status: .correct,
                canonicalAnswer: canonical,
                feedbackVi: "Chính xác! \(explanationVi)"
            )
        }

        let foldedInput = foldDiacritics(normalizedInput)
        if normalizedAccepted.contains(where: { foldDiacritics($0) == foldedInput }) {
            return EvaluationResult(
                status: .accentWarning,
                canonicalAnswer: canonical,
                feedbackVi: "Đúng từ nhưng thiếu/sai dấu tiếng Pháp! Viết đúng là « \(canonical) ». \(explanationVi)"
            )
        }

        return EvaluationResult(
            status: .incorrect,
            canonicalAnswer: canonical,
            feedbackVi: "Chưa đúng. Đáp án đúng là « \(canonical) ». \(explanationVi)"
        )
    }

    /// Evaluates an ordered sentence (word_order or sentence_transform).
    public static func evaluateSentence(
        userSentence: String,
        acceptedSentences: [String],
        explanationVi: String
    ) -> EvaluationResult {
        let canonical = acceptedSentences.first ?? ""
        let normalizedInput = normalize(userSentence, stripTrailingPunctuation: true)
        let normalizedAccepted = acceptedSentences.map { normalize($0, stripTrailingPunctuation: true) }

        if normalizedAccepted.contains(normalizedInput) {
            return EvaluationResult(
                status: .correct,
                canonicalAnswer: canonical,
                feedbackVi: "Tuyệt vời! \(explanationVi)"
            )
        }

        let foldedInput = foldDiacritics(normalizedInput)
        if normalizedAccepted.contains(where: { foldDiacritics($0) == foldedInput }) {
            return EvaluationResult(
                status: .accentWarning,
                canonicalAnswer: canonical,
                feedbackVi: "Đúng trật tự từ nhưng lưu ý dấu tiếng Pháp: « \(canonical) »."
            )
        }

        return EvaluationResult(
            status: .incorrect,
            canonicalAnswer: canonical,
            feedbackVi: "Trật tự chưa đúng. Câu chuẩn: « \(canonical) ». \(explanationVi)"
        )
    }

    /// Builds the exact coordinate -> expected uppercase letter map for a crossword grid
    /// and validates there are no conflicting intersections.
    public static func buildCrosswordSolution(payload: CrosswordGridPayload) throws -> [CrosswordCoord: String] {
        var grid: [CrosswordCoord: String] = [:]
        for word in payload.words {
            let chars = Array(word.answer.uppercased())
            for (offset, ch) in chars.enumerated() {
                let r = word.direction == .across ? word.row : word.row + offset
                let c = word.direction == .across ? word.col + offset : word.col
                let coord = CrosswordCoord(row: r, col: c)
                let letter = String(ch)
                if let existing = grid[coord], existing != letter {
                    throw CrosswordValidationError.conflictingIntersection(
                        row: r, col: c, existing: existing, incoming: letter
                    )
                }
                grid[coord] = letter
            }
        }

        for pre in payload.prefilledCells {
            let coord = CrosswordCoord(row: pre.row, col: pre.col)
            guard let expected = grid[coord], expected == pre.letter.uppercased() else {
                throw CrosswordValidationError.invalidPrefilledCell(
                    row: pre.row, col: pre.col, letter: pre.letter
                )
            }
        }
        return grid
    }

    /// Evaluates user letters entered in a crossword grid (accepts E for Ê with accent warning).
    public static func evaluateCrossword(
        userGrid: [CrosswordCoord: String],
        payload: CrosswordGridPayload
    ) -> EvaluationResult {
        guard let solution = try? buildCrosswordSolution(payload: payload) else {
            return EvaluationResult(status: .incorrect, canonicalAnswer: "", feedbackVi: "Lỗi dữ liệu ô chữ.")
        }

        var hasAccentOnlyDiff = false
        var wrongCount = 0

        for (coord, expected) in solution {
            let entered = (userGrid[coord] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if entered == expected {
                continue
            } else if !entered.isEmpty && foldDiacritics(entered) == foldDiacritics(expected) {
                hasAccentOnlyDiff = true
            } else {
                wrongCount += 1
            }
        }

        let canonicalWords = payload.words.map(\.answer).joined(separator: ", ")
        if wrongCount == 0 && !hasAccentOnlyDiff {
            return EvaluationResult(
                status: .correct,
                canonicalAnswer: canonicalWords,
                feedbackVi: "Xuất sắc! Bạn đã hoàn thành toàn bộ \(payload.words.count) từ trong ô chữ."
            )
        } else if wrongCount == 0 && hasAccentOnlyDiff {
            return EvaluationResult(
                status: .accentWarning,
                canonicalAnswer: canonicalWords,
                feedbackVi: "Đúng toàn bộ chữ cái! Lưu ý kiểm tra dấu tiếng Pháp (ví dụ: Ê, É, À...) trên các ô chữ."
            )
        } else {
            return EvaluationResult(
                status: .incorrect,
                canonicalAnswer: canonicalWords,
                feedbackVi: "Còn \(wrongCount) ô chưa chính xác hoặc bị bỏ trống. Hãy kiểm tra lại các hàng giao nhau!"
            )
        }
    }

    /// Evaluates a listening liaison item by comparing tapped gap indices against expected liaison positions.
    public static func evaluateLiaison(
        selectedGaps: Set<Int>,
        item: ListeningLiaisonPayload.ParsedItem,
        rubricVi: String
    ) -> EvaluationResult {
        let isCorrect = selectedGaps == item.expectedLiaisonGaps
        let noteSuffix = item.noteFr.map { " (\($0))" } ?? ""

        if isCorrect {
            let msg: String
            if item.expectedLiaisonGaps.isEmpty {
                msg = "Chính xác! Câu này KHÔNG có nối âm chủ ngữ–động từ\(noteSuffix)."
            } else {
                msg = "Chính xác! Có nối âm tại « \(item.referenceWithMarksFr) »\(noteSuffix)."
            }
            return EvaluationResult(
                status: .correct,
                canonicalAnswer: item.referenceWithMarksFr,
                feedbackVi: msg
            )
        } else {
            let msg: String
            if item.expectedLiaisonGaps.isEmpty {
                msg = "Câu này KHÔNG có nối âm (liaison)\(noteSuffix). Đáp án: « \(item.displayPromptFr) »."
            } else {
                msg = "Chưa chính xác. Nối âm đúng là « \(item.referenceWithMarksFr) »\(noteSuffix)."
            }
            return EvaluationResult(
                status: .incorrect,
                canonicalAnswer: item.referenceWithMarksFr,
                feedbackVi: msg
            )
        }
    }

    /// Evaluates an interactive analog clock setting against target hour/minute (12-hour analog dial).
    public static func evaluateAnalogClock(
        selectedHour12: Int,
        selectedMinute: Int,
        item: LabelDiagramPayload.ClockItem
    ) -> EvaluationResult {
        let normalizedUserH = ((selectedHour12 % 12) + 12) % 12
        let normalizedTargetH = item.targetHour24 % 12
        let normalizedUserM = ((selectedMinute % 60) + 60) % 60
        let isCorrect = (normalizedUserH == normalizedTargetH) && (normalizedUserM == item.targetMinute)

        let display12h = "\(normalizedTargetH == 0 ? 12 : normalizedTargetH):\(String(format: "%02d", item.targetMinute))"
        let canonical = "\(item.formatted24h) (\(display12h))"
        if isCorrect {
            return EvaluationResult(
                status: .correct,
                canonicalAnswer: canonical,
                feedbackVi: "Chính xác! \(item.formatted24h) — \(item.explanationVi)"
            )
        } else {
            let userHDisp = normalizedUserH == 0 ? 12 : normalizedUserH
            let userDisp = "\(userHDisp):\(String(format: "%02d", normalizedUserM))"
            return EvaluationResult(
                status: .incorrect,
                canonicalAnswer: canonical,
                feedbackVi: "Bạn đặt \(userDisp), đáp án đúng là \(item.formatted24h) (kim đồng hồ chỉ \(display12h)). \(item.explanationVi)"
            )
        }
    }
}

public struct CrosswordCoord: Hashable, Sendable {
    public let row: Int
    public let col: Int
    public init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }
}

public enum CrosswordValidationError: Error, Equatable {
    case conflictingIntersection(row: Int, col: Int, existing: String, incoming: String)
    case invalidPrefilledCell(row: Int, col: Int, letter: String)
}
