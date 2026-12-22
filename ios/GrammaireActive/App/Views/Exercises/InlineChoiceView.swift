import SwiftUI
import GrammaireCore

struct InlineChoiceView: View {
    let exercise: Exercise
    let payload: InlineChoicePayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var selectedOption: String?
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    private var currentItem: InlineChoicePayload.Item {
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

                VStack(spacing: 18) {
                    if exercise.hasAudio == true,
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
                                    fallbackText: currentItem.audioTranscriptFr ?? currentItem.correctOption,
                                    slow: false
                                )
                            }

                            OutlineButton(title: "Slow", icon: "tortoise.fill", compact: true) {
                                speech.playExerciseAudio(
                                    audioFile: exercise.audioFile,
                                    startSec: currentItem.audioStartSec,
                                    endSec: currentItem.audioEndSec,
                                    fallbackText: currentItem.audioTranscriptFr ?? currentItem.correctOption,
                                    slow: true
                                )
                            }
                        }
                    }

                    SelectableFrenchText(
                        text: "\(currentItem.beforeBlank)  ___  \(currentItem.afterBlank)",
                        fontSize: 18,
                        weight: .bold,
                        color: AppTheme.textPrimary,
                        alignment: .center
                    )
                    .padding(.vertical, 10)

                    HStack(spacing: 10) {
                        ForEach(currentItem.options, id: \.self) { option in
                            Button {
                                guard evaluation == nil else { return }
                                submit(option: option)
                            } label: {
                                Text(option)
                                    .font(.system(size: 15, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                            .fill(optionBackground(option))
                                    )
                                    .foregroundStyle(optionForeground(option))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                            .stroke(optionBorder(option), lineWidth: 1.5)
                                    )
                            }
                            .buttonStyle(.plain)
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
                        audioTranscript: currentItem.audioTranscriptFr ?? "\(currentItem.beforeBlank) \(currentItem.correctOption) \(currentItem.afterBlank)",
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
            playCurrentAudioIfNeeded()
        }
    }

    private func playCurrentAudioIfNeeded() {
        guard exercise.hasAudio == true,
              (exercise.audioFile != nil || currentItem.audioTranscriptFr != nil) else { return }
        speech.playExerciseAudio(
            audioFile: exercise.audioFile,
            startSec: currentItem.audioStartSec,
            endSec: currentItem.audioEndSec,
            fallbackText: currentItem.audioTranscriptFr ?? currentItem.correctOption,
            slow: settings.slowSpeechDefault
        )
    }

    private func submit(option: String) {
        selectedOption = option
        let result = AnswerEvaluator.evaluateBlank(
            userInput: option,
            acceptedAnswers: [currentItem.correctOption],
            explanationVi: currentItem.explanationVi
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = result
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if result.status == .correct {
                correctCount += 1
            }
            onItemEvaluated(
                currentItem.id,
                "\(currentItem.beforeBlank) ___ \(currentItem.afterBlank)",
                option,
                result
            )
        }
    }

    private func retryCurrentItem() {
        withAnimation(AppTheme.Motion.quick) {
            selectedOption = nil
            evaluation = nil
        }
        playCurrentAudioIfNeeded()
    }

    private func advance() {
        speech.stop()
        if index + 1 < payload.items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                selectedOption = nil
                evaluation = nil
                hasAttemptedCurrentItem = false
            }
            playCurrentAudioIfNeeded()
        } else {
            onFinished(correctCount, payload.items.count)
        }
    }

    private func optionBackground(_ option: String) -> Color {
        guard let selectedOption else { return AppTheme.nestedBg }
        if option == currentItem.correctOption { return DomainPalette.emerald.softBg }
        if option == selectedOption { return DomainPalette.rose.softBg }
        return AppTheme.subtleBg
    }

    private func optionForeground(_ option: String) -> Color {
        guard let selectedOption else { return AppTheme.textPrimary }
        if option == currentItem.correctOption { return DomainPalette.emerald.text }
        if option == selectedOption { return DomainPalette.rose.text }
        return AppTheme.textSubtle
    }

    private func optionBorder(_ option: String) -> Color {
        guard let selectedOption else { return AppTheme.inputBorder }
        if option == currentItem.correctOption { return DomainPalette.emerald.solid }
        if option == selectedOption { return DomainPalette.rose.solid }
        return AppTheme.border
    }
}
