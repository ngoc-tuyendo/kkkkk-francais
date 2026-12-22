import SwiftUI
import GrammaireCore

struct FillInBlankView: View {
    let exercise: Exercise
    let payload: FillInBlankPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var blankInputs: [String] = [""]
    @State private var activeBlankIndex: Int = 0
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    private var currentItem: FillInBlankPayload.Item {
        payload.items[index]
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, payload.items.count)),
                    counterText: "\(index + 1)/\(payload.items.count)"
                )

                VStack(spacing: 14) {
                    if let cue = currentItem.visualCue {
                        VStack(spacing: 6) {
                            Text(cue)
                                .font(.system(size: 48))
                            if let caption = currentItem.visualCaptionVi {
                                Text(caption)
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.nestedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                    }

                    if (exercise.type == .listeningFillBlank || exercise.hasAudio == true),
                       (exercise.audioFile != nil || currentItem.audioTranscriptFr != nil) {
                        HStack(spacing: 8) {
                            PrimaryCTAButton(
                                title: exercise.audioFile != nil ? "Play CD" : "Listen",
                                icon: exercise.audioFile != nil ? "headphones" : "speaker.wave.2.fill",
                                compact: true
                            ) {
                                speech.playExerciseAudio(
                                    audioFile: exercise.audioFile,
                                    startSec: currentItem.audioStartSec,
                                    endSec: currentItem.audioEndSec,
                                    fallbackText: currentItem.audioTranscriptFr,
                                    slow: false
                                )
                            }

                            OutlineButton(title: "Slow", icon: "tortoise.fill", compact: true) {
                                speech.playExerciseAudio(
                                    audioFile: exercise.audioFile,
                                    startSec: currentItem.audioStartSec,
                                    endSec: currentItem.audioEndSec,
                                    fallbackText: currentItem.audioTranscriptFr,
                                    slow: true
                                )
                            }
                        }
                    }

                    SelectableFrenchText(
                        text: currentItem.template,
                        fontSize: 17,
                        weight: .bold,
                        color: AppTheme.textPrimary,
                        alignment: .center
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)

                    VStack(spacing: 10) {
                        ForEach(0..<currentItem.blanks.count, id: \.self) { bIdx in
                            let isActive = activeBlankIndex == bIdx && evaluation == nil
                            HStack(spacing: 8) {
                                if currentItem.blanks.count > 1 {
                                    Text("#\(bIdx + 1)")
                                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                                        .foregroundStyle(AppTheme.textMuted)
                                        .frame(width: 24)
                                }
                                TextField(
                                    "Type answer...",
                                    text: Binding(
                                        get: { bIdx < blankInputs.count ? blankInputs[bIdx] : "" },
                                        set: { newVal in
                                            ensureInputsSize()
                                            blankInputs[bIdx] = newVal
                                            activeBlankIndex = bIdx
                                        }
                                    )
                                )
                                .font(AppTheme.FontStyle.bodyMedium)
                                .foregroundStyle(AppTheme.textPrimary)
                                .disableAutocapitalization()
                                .autocorrectionDisabled()
                                .textFieldStyle(.plain)
                                .onSubmit {
                                    if evaluation == nil && !blankInputs.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                                        checkAnswers()
                                    }
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .fill(AppTheme.inputBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .stroke(isActive ? AppTheme.selectedBorder : AppTheme.inputBorder, lineWidth: isActive ? 1.5 : 1)
                                )
                                .disabled(evaluation != nil)
                            }
                        }
                    }

                    if evaluation == nil {
                        FrenchAccentBar { char in
                            ensureInputsSize()
                            let target = min(activeBlankIndex, blankInputs.count - 1)
                            blankInputs[target] += char
                        }

                        PrimaryCTAButton(
                            title: "Check",
                            isDisabled: blankInputs.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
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

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation,
                        audioTranscript: currentItem.audioTranscriptFr ?? filledSentenceForSpeech(),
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

    private func ensureInputsSize() {
        let needed = currentItem.blanks.count
        if blankInputs.count != needed {
            blankInputs = Array(repeating: "", count: needed)
        }
    }

    private func resetForCurrentItem() {
        speech.stop()
        blankInputs = Array(repeating: "", count: currentItem.blanks.count)
        activeBlankIndex = 0
        evaluation = nil
        hasAttemptedCurrentItem = false
        if exercise.type == .listeningFillBlank,
           (exercise.audioFile != nil || currentItem.audioTranscriptFr != nil) {
            speech.playExerciseAudio(
                audioFile: exercise.audioFile,
                startSec: currentItem.audioStartSec,
                endSec: currentItem.audioEndSec,
                fallbackText: currentItem.audioTranscriptFr,
                slow: settings.slowSpeechDefault
            )
        }
    }

    private func checkAnswers() {
        ensureInputsSize()
        var results: [EvaluationResult] = []
        for (i, spec) in currentItem.blanks.enumerated() {
            let r = AnswerEvaluator.evaluateBlank(
                userInput: blankInputs[i],
                acceptedAnswers: spec.accepted,
                explanationVi: currentItem.explanationVi
            )
            results.append(r)
        }

        let combinedStatus: GradeStatus
        if results.allSatisfy({ $0.status == .correct }) {
            combinedStatus = .correct
        } else if results.allSatisfy({ $0.status != .incorrect }) {
            combinedStatus = .accentWarning
        } else {
            combinedStatus = .incorrect
        }

        let canonicalCombined = results.map(\.canonicalAnswer).joined(separator: " / ")
        let userCombined = blankInputs.joined(separator: " / ")
        let feedback: String
        switch combinedStatus {
        case .correct:
            feedback = currentItem.explanationVi
        case .accentWarning:
            feedback = "Lưu ý dấu: « \(canonicalCombined) ». \(currentItem.explanationVi)"
        case .incorrect:
            feedback = "Đáp án: « \(canonicalCombined) ». \(currentItem.explanationVi)"
        }

        let finalResult = EvaluationResult(
            status: combinedStatus,
            canonicalAnswer: canonicalCombined,
            feedbackVi: feedback
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = finalResult
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if combinedStatus != .incorrect {
                correctCount += 1
            }
            onItemEvaluated(currentItem.id, currentItem.template, userCombined, finalResult)
        }
    }

    private func retryCurrentItem() {
        let wasAccentWarning = (evaluation?.status == .accentWarning)
        withAnimation(AppTheme.Motion.quick) {
            if !wasAccentWarning {
                blankInputs = Array(repeating: "", count: currentItem.blanks.count)
            }
            activeBlankIndex = 0
            evaluation = nil
        }
    }

    private func filledSentenceForSpeech() -> String {
        var text = currentItem.template
        for spec in currentItem.blanks {
            if let range = text.range(of: "___") {
                text.replaceSubrange(range, with: spec.accepted.first ?? "")
            }
        }
        return text.replacingOccurrences(of: "' ", with: "'")
    }

    private func advance() {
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
