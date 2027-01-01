import SwiftUI
import GrammaireCore

struct WordOrderView: View {
    let exercise: Exercise
    let payload: WordOrderPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var selectedIndices: [Int] = []
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    private var currentItem: WordOrderPayload.Item {
        payload.items[index]
    }

    private var builtSentence: String {
        selectedIndices.map { currentItem.tokens[$0] }.joined(separator: " ")
    }

    private var formattedLivePreview: String {
        var s = builtSentence.replacingOccurrences(of: "' ", with: "'")
        if let first = s.first {
            s = first.uppercased() + s.dropFirst()
        }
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

                // Live Output Builder Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text("YOUR SENTENCE")
                            .font(AppTheme.FontStyle.microHeader)
                            .foregroundStyle(AppTheme.textMuted)
                        Spacer()
                        if evaluation == nil {
                            if selectedIndices.count < currentItem.tokens.count {
                                Button {
                                    applyNextWordHint()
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
                            }
                            if !selectedIndices.isEmpty {
                                Button {
                                    withAnimation(AppTheme.Motion.quick) {
                                        _ = selectedIndices.popLast()
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "delete.left")
                                            .font(.system(size: 10, weight: .semibold))
                                        Text("Undo")
                                            .font(AppTheme.FontStyle.micro)
                                    }
                                    .foregroundStyle(AppTheme.textMuted)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(AppTheme.subtleBg))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    withAnimation(AppTheme.Motion.quick) {
                                        selectedIndices.removeAll()
                                    }
                                } label: {
                                    Text("Clear")
                                        .font(AppTheme.FontStyle.micro)
                                        .foregroundStyle(AppTheme.danger)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if selectedIndices.isEmpty {
                        Text("Chạm các từ bên dưới theo đúng thứ tự câu")
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textSubtle)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(AppTheme.nestedBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    .foregroundStyle(AppTheme.inputBorder)
                            )
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            FlowChipLayout(spacing: 8) {
                                ForEach(Array(selectedIndices.enumerated()), id: \.offset) { pos, tokenIndex in
                                    Button {
                                        guard evaluation == nil else { return }
                                        withAnimation(AppTheme.Motion.quick) {
                                            _ = selectedIndices.remove(at: pos)
                                        }
                                    } label: {
                                        Text(currentItem.tokens[tokenIndex])
                                            .font(AppTheme.FontStyle.bodyMedium)
                                            .padding(.horizontal, 12)
                                            .frame(minHeight: 36)
                                            .background(
                                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                                    .fill(AppTheme.activePillBg)
                                            )
                                            .foregroundStyle(AppTheme.activePillText)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            Text(formattedLivePreview)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textMuted)
                                .padding(.top, 2)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.nestedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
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
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                // Word Bank
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("WORD BANK")
                            .font(AppTheme.FontStyle.microHeader)
                            .foregroundStyle(AppTheme.textMuted)
                        Spacer()
                        Text("\(selectedIndices.count)/\(currentItem.tokens.count)")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(AppTheme.textSubtle)
                    }

                    FlowChipLayout(spacing: 8) {
                        ForEach(Array(currentItem.tokens.enumerated()), id: \.offset) { idx, token in
                            let isUsed = selectedIndices.contains(idx)
                            Button {
                                guard evaluation == nil, !isUsed else { return }
                                withAnimation(AppTheme.Motion.quick) {
                                    selectedIndices.append(idx)
                                }
                            } label: {
                                Text(token)
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 36)
                                    .background(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                            .fill(isUsed ? AppTheme.subtleBg : AppTheme.cardBg)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                            .stroke(isUsed ? AppTheme.border : AppTheme.inputBorder, lineWidth: 1)
                                    )
                                    .foregroundStyle(isUsed ? Color.clear : AppTheme.textPrimary)
                            }
                            .buttonStyle(.plain)
                            .disabled(isUsed)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .fill(AppTheme.cardBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                if evaluation == nil {
                    PrimaryCTAButton(
                        title: "Check",
                        isDisabled: selectedIndices.count != currentItem.tokens.count
                    ) {
                        checkOrder()
                    }
                }

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation,
                        audioTranscript: currentItem.audioTranscriptFr ?? currentItem.acceptedSentences.first,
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
    }

    /// Places the next expected unused token from the canonical sentence to help stuck learners.
    private func applyNextWordHint() {
        guard let canonical = currentItem.acceptedSentences.first else { return }
        let targetNorm = AnswerEvaluator.normalizeForWordOrder(canonical)

        // Find the longest valid prefix of already-selected tokens that matches targetNorm,
        // otherwise keep valid prefix and drop misplaced tail before inserting the next right chip.
        var validPrefix: [Int] = []
        for idx in selectedIndices {
            let candidate = (validPrefix + [idx])
                .map { currentItem.tokens[$0] }
                .joined(separator: " ")
            let candNorm = AnswerEvaluator.normalizeForWordOrder(candidate)
            if targetNorm == candNorm || targetNorm.hasPrefix(candNorm + " ") || targetNorm.hasPrefix(candNorm) {
                validPrefix.append(idx)
            } else {
                break
            }
        }

        let usedSet = Set(validPrefix)
        let unusedIndices = currentItem.tokens.indices.filter { !usedSet.contains($0) }
        let nextMatch = unusedIndices.first { candIdx in
            let candidate = (validPrefix + [candIdx])
                .map { currentItem.tokens[$0] }
                .joined(separator: " ")
            let candNorm = AnswerEvaluator.normalizeForWordOrder(candidate)
            return targetNorm == candNorm || targetNorm.hasPrefix(candNorm + " ") || targetNorm.hasPrefix(candNorm)
        }

        if let nextMatch {
            withAnimation(AppTheme.Motion.quick) {
                selectedIndices = validPrefix + [nextMatch]
            }
        }
    }

    private func checkOrder() {
        let result = AnswerEvaluator.evaluateWordOrder(
            userSentence: builtSentence,
            acceptedSentences: currentItem.acceptedSentences,
            explanationVi: currentItem.explanationVi
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = result
        }
        if exercise.audioFile != nil || currentItem.audioTranscriptFr != nil {
            speech.playExerciseAudio(
                audioFile: exercise.audioFile,
                startSec: currentItem.audioStartSec,
                endSec: currentItem.audioEndSec,
                fallbackText: currentItem.audioTranscriptFr ?? currentItem.acceptedSentences.first,
                slow: settings.slowSpeechDefault
            )
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if result.status != .incorrect {
                correctCount += 1
            }
            onItemEvaluated(currentItem.id, currentItem.tokens.joined(separator: " – "), builtSentence, result)
        }
    }

    private func retryCurrentItem() {
        speech.stop()
        withAnimation(AppTheme.Motion.quick) {
            selectedIndices.removeAll()
            evaluation = nil
        }
    }

    private func advance() {
        speech.stop()
        if index + 1 < payload.items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                selectedIndices.removeAll()
                evaluation = nil
                hasAttemptedCurrentItem = false
            }
        } else {
            onFinished(correctCount, payload.items.count)
        }
    }
}

/// Simple wrapping Layout for chips on iOS 17+ / macOS 14+.
struct FlowChipLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 320
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
