import SwiftUI
import GrammaireCore

struct SentenceTransformView: View {
    let exercise: Exercise
    let payload: FillInBlankPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var userInputs: [String] = [""]
    @State private var activeBlankIndex: Int = 0
    @State private var blankEvaluations: [SentenceTransformEvaluation] = []
    @State private var combinedResult: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false
    @FocusState private var focusedBlank: Int?

    private var currentItem: FillInBlankPayload.Item {
        payload.items[index]
    }

    private var blankCount: Int {
        max(1, currentItem.blanks.count)
    }

    private var isMultiBlank: Bool {
        blankCount > 1
    }

    private var parsedPrompt: (sourcePrompt: String, prefix: String, suffix: String) {
        let raw = currentItem.template
        if let blankRange = raw.range(of: "___") {
            let before = String(raw[..<blankRange.lowerBound])
            let afterRaw = String(raw[blankRange.upperBound...])
            // Strip any additional blank lines from suffix when multi-blank
            let after = afterRaw
                .replacingOccurrences(of: "___", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let lines = before.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            if lines.count >= 2 {
                let source = lines.dropLast().filter { !$0.isEmpty }.joined(separator: "\n")
                let lastLine = lines.last ?? ""
                let cleanPrefix = lastLine == "→" || lastLine == "->" ? "" : lastLine
                return (source, cleanPrefix, after)
            } else {
                let single = before.trimmingCharacters(in: .whitespacesAndNewlines)
                if let arrowRange = single.range(of: "→") {
                    let src = String(single[..<arrowRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                    let pre = String(single[arrowRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                    return (src, pre, after)
                }
                return (single, "", after)
            }
        }
        return (raw, "", "")
    }

    private var copyableSourceText: String {
        parsedPrompt.sourcePrompt
            .replacingOccurrences(of: #"^\d+[\.\)]\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^\d+\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "«", with: "")
            .replacingOccurrences(of: "»", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool {
        !userInputs.prefix(blankCount).contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (combinedResult != nil ? 1 : 0)) / Double(max(1, payload.items.count)),
                    counterText: "\(index + 1)/\(payload.items.count)"
                )

                // Source Sentence + Rewrite Input Card
                VStack(alignment: .leading, spacing: 14) {
                    // Original Sentence Header
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("ORIGINAL SENTENCE")
                                .font(AppTheme.FontStyle.microHeader)
                                .foregroundStyle(AppTheme.textMuted)

                            SelectableFrenchText(
                                text: parsedPrompt.sourcePrompt.isEmpty ? currentItem.template : parsedPrompt.sourcePrompt,
                                fontSize: 16.5,
                                weight: .bold,
                                color: AppTheme.textPrimary
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        IconActionButton(
                            systemName: "speaker.wave.2",
                            label: "Listen to prompt",
                            size: 32
                        ) {
                            speech.speakFrench(copyableSourceText, slow: settings.slowSpeechDefault)
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(AppTheme.nestedBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )

                    if isMultiBlank {
                        HStack(spacing: 6) {
                            Image(systemName: "text.badge.plus")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(DomainPalette.blue.solid)
                            Text("Câu này yêu cầu viết lại theo \(blankCount) cách (có thể viết theo thứ tự nào trước cũng được).")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(DomainPalette.blue.text)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(DomainPalette.blue.softBg)
                        )
                    }

                    // Rewrite Input Boxes (supports both 1-blank and multi-blank sentence transforms!)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(0..<blankCount, id: \.self) { bIdx in
                            rewriteBox(for: bIdx)
                        }
                    }

                    if combinedResult == nil {
                        FrenchAccentBar { char in
                            ensureInputsSize()
                            let target = min(activeBlankIndex, userInputs.count - 1)
                            userInputs[target] += char
                            focusedBlank = target
                        }

                        PrimaryCTAButton(
                            title: "Check",
                            isDisabled: !canSubmit
                        ) {
                            checkAnswers()
                        }
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .fill(AppTheme.cardBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                // Word-Level Diff Highlight Cards (shown for every blank that isn't exact)
                ForEach(Array(blankEvaluations.enumerated()), id: \.offset) { bIdx, eval in
                    if eval.result.status != .correct {
                        wordDiffCard(eval, label: isMultiBlank ? "WORD-LEVEL DIFF · #\(bIdx + 1)" : "WORD-LEVEL DIFF")
                            .transition(.opacity.combined(with: .scale(scale: 0.985)))
                    }
                }

                if let combinedResult {
                    let speechText = currentItem.audioTranscriptFr
                        ?? blankEvaluations.map(\.bestCanonicalAnswer).joined(separator: " ")
                    FeedbackCardView(
                        result: combinedResult,
                        audioTranscript: speechText,
                        audioFile: exercise.audioFile,
                        audioStartSec: currentItem.audioStartSec,
                        audioEndSec: currentItem.audioEndSec,
                        onNext: advance,
                        nextLabel: index + 1 < payload.items.count ? "Next" : "Results",
                        onRetry: retryCurrentItem
                    )
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            resetForCurrentItem()
        }
        .onChange(of: focusedBlank) { _, newFocus in
            if let newFocus {
                activeBlankIndex = newFocus
            }
        }
    }

    private func rewriteBox(for bIdx: Int) -> some View {
        let currentText = bIdx < userInputs.count ? userInputs[bIdx] : ""
        let evalForBox = bIdx < blankEvaluations.count ? blankEvaluations[bIdx] : nil
        let isActive = combinedResult == nil && activeBlankIndex == bIdx

        let borderColor: Color = {
            if let eval = evalForBox {
                switch eval.result.status {
                case .correct: return DomainPalette.emerald.solid
                case .accentWarning: return DomainPalette.amber.solid
                case .incorrect: return DomainPalette.rose.solid
                }
            }
            return isActive ? AppTheme.selectedBorder : AppTheme.inputBorder
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(isMultiBlank ? "REWRITE #\(bIdx + 1)" : "REWRITE")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                if let eval = evalForBox {
                    Image(systemName: eval.result.status == .correct ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(
                            eval.result.status == .correct
                                ? DomainPalette.emerald.solid
                                : (eval.result.status == .accentWarning ? DomainPalette.amber.solid : DomainPalette.rose.solid)
                        )
                }

                Spacer()

                if combinedResult == nil {
                    Button {
                        applyStarterHint(for: bIdx)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "lightbulb.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("Hint")
                                .font(AppTheme.FontStyle.micro)
                        }
                        .foregroundStyle(DomainPalette.amber.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(DomainPalette.amber.softBg))
                    }
                    .buttonStyle(.plain)

                    if currentText.isEmpty && !copyableSourceText.isEmpty {
                        Button {
                            ensureInputsSize()
                            userInputs[bIdx] = copyableSourceText
                            activeBlankIndex = bIdx
                            focusedBlank = bIdx
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("Copy prompt")
                                    .font(AppTheme.FontStyle.micro)
                            }
                            .foregroundStyle(DomainPalette.blue.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(DomainPalette.blue.softBg))
                        }
                        .buttonStyle(.plain)
                    } else if !currentText.isEmpty {
                        Button {
                            ensureInputsSize()
                            userInputs[bIdx] = ""
                            activeBlankIndex = bIdx
                        } label: {
                            Text("Clear")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.danger)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !isMultiBlank && (!parsedPrompt.prefix.isEmpty || !parsedPrompt.suffix.isEmpty) {
                HStack(spacing: 6) {
                    if !parsedPrompt.prefix.isEmpty {
                        Text(parsedPrompt.prefix)
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    Text("___")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(DomainPalette.blue.text)
                    if !parsedPrompt.suffix.isEmpty {
                        Text(parsedPrompt.suffix)
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
            }

            TextField(
                isMultiBlank ? "Viết lại câu (cách \(bIdx + 1))..." : "Write the transformed French sentence...",
                text: Binding(
                    get: { bIdx < userInputs.count ? userInputs[bIdx] : "" },
                    set: { newVal in
                        ensureInputsSize()
                        userInputs[bIdx] = newVal
                        activeBlankIndex = bIdx
                    }
                ),
                axis: .vertical
            )
            .font(AppTheme.FontStyle.bodyMedium)
            .foregroundStyle(AppTheme.textPrimary)
            .lineLimit(2...5)
            .disableAutocapitalization()
            .autocorrectionDisabled()
            .textFieldStyle(.plain)
            .focused($focusedBlank, equals: bIdx)
            .onSubmit {
                if combinedResult == nil {
                    if bIdx + 1 < blankCount {
                        activeBlankIndex = bIdx + 1
                        focusedBlank = bIdx + 1
                    } else if canSubmit {
                        checkAnswers()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(AppTheme.inputBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(borderColor, lineWidth: (isActive || evalForBox != nil) ? 1.5 : 1)
            )
            .disabled(combinedResult != nil)
        }
    }

    // MARK: - Word-Level Diff Highlight Card

    private func wordDiffCard(_ eval: SentenceTransformEvaluation, label: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(DomainPalette.indigo.solid)
                Text(label)
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(DomainPalette.indigo.text)
                Spacer()
                diffLegend
            }

            if !eval.userTokens.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("YOUR ANSWER")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.textMuted)

                    FlowChipLayout(spacing: 6) {
                        ForEach(eval.userTokens) { token in
                            diffTokenChip(token, isExpectedSide: false)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("EXPECTED")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AppTheme.textMuted)

                FlowChipLayout(spacing: 6) {
                    ForEach(eval.expectedTokens) { token in
                        diffTokenChip(token, isExpectedSide: true)
                    }
                }
            }

            if !eval.diagnosticsVi.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(eval.diagnosticsVi.enumerated()), id: \.offset) { _, hint in
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "sparkle")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(DomainPalette.amber.solid)
                                .padding(.top, 3)
                            Text(hint)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textBody)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(AppTheme.nestedBg)
                )
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(DomainPalette.indigo.border, lineWidth: 1)
        )
    }

    private var diffLegend: some View {
        HStack(spacing: 8) {
            legendDot(color: DomainPalette.emerald.solid, label: "OK")
            legendDot(color: DomainPalette.amber.solid, label: "Accent/-")
            legendDot(color: DomainPalette.violet.solid, label: "Order")
            legendDot(color: DomainPalette.rose.solid, label: "Fix")
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    private func diffTokenChip(_ token: SentenceDiffToken, isExpectedSide: Bool) -> some View {
        let palette: DomainPalette = {
            switch token.kind {
            case .equal: return .emerald
            case .accentOnly, .hyphenMismatch: return .amber
            case .reordered: return .violet
            case .substituted: return isExpectedSide ? .blue : .rose
            case .extra: return .rose
            case .missing: return .blue
            }
        }()

        let showStrikethrough = !isExpectedSide && (token.kind == .extra || token.kind == .substituted)
        let prefixSymbol: String? = {
            switch token.kind {
            case .hyphenMismatch: return "-"
            case .reordered: return "⇄"
            case .missing: return "+"
            case .accentOnly: return "´"
            default: return nil
            }
        }()

        return HStack(spacing: 3) {
            if let sym = prefixSymbol {
                Text(sym)
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(palette.solid)
            }
            Text(token.text)
                .font(.system(size: 13.5, weight: token.kind == .equal ? .medium : .bold))
                .strikethrough(showStrikethrough, color: palette.solid)
                .foregroundStyle(token.kind == .equal ? AppTheme.textPrimary : palette.text)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                .fill(token.kind == .equal ? AppTheme.nestedBg : palette.softBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                .stroke(token.kind == .equal ? AppTheme.border : palette.border, lineWidth: 1)
        )
    }

    // MARK: - Actions

    private func ensureInputsSize() {
        if userInputs.count != blankCount {
            userInputs = Array(repeating: "", count: blankCount)
        }
    }

    /// Inserts the opening 2–3 words of the canonical rewrite as a gentle starter hint.
    private func applyStarterHint(for bIdx: Int) {
        ensureInputsSize()
        guard bIdx < currentItem.blanks.count,
              let canonical = currentItem.blanks[bIdx].accepted.first else { return }
        let words = canonical.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return }
        let revealCount = min(max(2, words.count / 3), 3)
        userInputs[bIdx] = words.prefix(revealCount).joined(separator: " ") + " "
        activeBlankIndex = bIdx
        focusedBlank = bIdx
    }

    private func resetForCurrentItem() {
        speech.stop()
        userInputs = Array(repeating: "", count: blankCount)
        activeBlankIndex = 0
        blankEvaluations = []
        combinedResult = nil
        hasAttemptedCurrentItem = false
    }

    private func checkAnswers() {
        ensureInputsSize()
        let evals = SentenceDiffEngine.evaluateMultiple(
            userInputs: userInputs,
            blanks: currentItem.blanks,
            explanationVi: currentItem.explanationVi
        )

        let combinedStatus: GradeStatus
        if evals.allSatisfy({ $0.result.status == .correct }) {
            combinedStatus = .correct
        } else if evals.allSatisfy({ $0.result.status != .incorrect }) {
            combinedStatus = .accentWarning
        } else {
            combinedStatus = .incorrect
        }

        let canonicalJoined = evals.map(\.bestCanonicalAnswer).joined(separator: "\n")
        let feedback: String
        if evals.count == 1, let single = evals.first {
            feedback = single.result.feedbackVi
        } else {
            switch combinedStatus {
            case .correct:
                feedback = "Tuyệt vời! Bạn đã viết đúng cả \(evals.count) cách. \(currentItem.explanationVi)"
            case .accentWarning:
                feedback = "Đúng cấu trúc cả \(evals.count) cách, kiểm tra lại dấu tiếng Pháp! \(currentItem.explanationVi)"
            case .incorrect:
                let okCount = evals.filter { $0.result.status != .incorrect }.count
                feedback = "Đúng \(okCount)/\(evals.count) câu viết lại. Đáp án chuẩn:\n\(canonicalJoined)\n\(currentItem.explanationVi)"
            }
        }

        let finalResult = EvaluationResult(
            status: combinedStatus,
            canonicalAnswer: canonicalJoined,
            feedbackVi: feedback
        )

        withAnimation(AppTheme.Motion.flip) {
            blankEvaluations = evals
            combinedResult = finalResult
        }

        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if combinedStatus != .incorrect {
                correctCount += 1
            }
            onItemEvaluated(
                currentItem.id,
                currentItem.template,
                userInputs.joined(separator: " / "),
                finalResult
            )
        }
    }

    private func retryCurrentItem() {
        speech.stop()
        withAnimation(AppTheme.Motion.quick) {
            // Keep already-correct boxes intact on multi-blank retries!
            for i in 0..<min(userInputs.count, blankEvaluations.count) {
                if blankEvaluations[i].result.status == .incorrect {
                    // Preserve user text so they can edit right from the diff instead of retyping all
                }
            }
            let firstWrong = blankEvaluations.firstIndex(where: { $0.result.status != .correct }) ?? 0
            activeBlankIndex = firstWrong
            focusedBlank = firstWrong
            blankEvaluations = []
            combinedResult = nil
        }
    }

    private func advance() {
        speech.stop()
        if index + 1 < payload.items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                resetForCurrentItem()
            }
        } else {
            onFinished(correctCount, payload.items.count)
        }
    }
}
