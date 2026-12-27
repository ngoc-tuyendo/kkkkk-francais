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
    @State private var userInput: String = ""
    @State private var evaluation: SentenceTransformEvaluation?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    private var currentItem: FillInBlankPayload.Item {
        payload.items[index]
    }

    private var parsedPrompt: (sourcePrompt: String, prefix: String, suffix: String) {
        let raw = currentItem.template
        if let blankRange = raw.range(of: "___") {
            let before = String(raw[..<blankRange.lowerBound])
            let after = String(raw[blankRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)

            // Split lines if prompt is separated from blank by newline or arrow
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
        let s = parsedPrompt.sourcePrompt
            .replacingOccurrences(of: #"^\d+[\.\)]\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "«", with: "")
            .replacingOccurrences(of: "»", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return s
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, payload.items.count)),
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

                    // Rewrite Input Area
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("REWRITE")
                                .font(AppTheme.FontStyle.microHeader)
                                .foregroundStyle(AppTheme.textMuted)
                            Spacer()
                            if evaluation == nil {
                                if userInput.isEmpty && !copyableSourceText.isEmpty {
                                    Button {
                                        userInput = copyableSourceText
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
                                } else if !userInput.isEmpty {
                                    Button {
                                        userInput = ""
                                    } label: {
                                        Text("Clear")
                                            .font(AppTheme.FontStyle.micro)
                                            .foregroundStyle(AppTheme.danger)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if !parsedPrompt.prefix.isEmpty || !parsedPrompt.suffix.isEmpty {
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

                        TextField("Write the transformed French sentence...", text: $userInput, axis: .vertical)
                            .font(AppTheme.FontStyle.bodyMedium)
                            .foregroundStyle(AppTheme.textPrimary)
                            .lineLimit(2...5)
                            .disableAutocapitalization()
                            .autocorrectionDisabled()
                            .textFieldStyle(.plain)
                            .onSubmit {
                                if evaluation == nil && !userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    checkAnswer()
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
                                    .stroke(evaluation == nil ? AppTheme.selectedBorder : AppTheme.border, lineWidth: evaluation == nil ? 1.5 : 1)
                            )
                            .disabled(evaluation != nil)
                    }

                    if evaluation == nil {
                        FrenchAccentBar { char in
                            userInput += char
                        }

                        PrimaryCTAButton(
                            title: "Check",
                            isDisabled: userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) {
                            checkAnswer()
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

                // Word-Level Diff Highlight Card (shown whenever not exact match)
                if let evaluation, evaluation.result.status != .correct {
                    wordDiffCard(evaluation)
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                }

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation.result,
                        audioTranscript: currentItem.audioTranscriptFr ?? evaluation.bestCanonicalAnswer,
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
    }

    // MARK: - Word-Level Diff Highlight Card

    private func wordDiffCard(_ eval: SentenceTransformEvaluation) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(DomainPalette.indigo.solid)
                Text("WORD-LEVEL DIFF")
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

    private func resetForCurrentItem() {
        speech.stop()
        userInput = ""
        evaluation = nil
        hasAttemptedCurrentItem = false
    }

    private func checkAnswer() {
        let accepted = currentItem.blanks.first?.accepted ?? []
        let eval = SentenceDiffEngine.evaluate(
            userInput: userInput,
            acceptedAnswers: accepted,
            explanationVi: currentItem.explanationVi
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = eval
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if eval.result.status != .incorrect {
                correctCount += 1
            }
            onItemEvaluated(currentItem.id, currentItem.template, userInput, eval.result)
        }
    }

    private func retryCurrentItem() {
        speech.stop()
        withAnimation(AppTheme.Motion.quick) {
            evaluation = nil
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
