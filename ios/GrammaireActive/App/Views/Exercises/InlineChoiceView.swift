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

    /// Switches cleanly to vertical full-width option cards when there are 4+ choices
    /// or any choice text is long (e.g. A1 U7 Ex 5 descriptions, full-phrase options).
    private var useVerticalStackLayout: Bool {
        currentItem.options.count > 3 || currentItem.options.contains(where: { $0.count > 16 })
    }

    private var renderedPromptText: String {
        let mid: String
        if let selectedOption {
            mid = "« \(selectedOption) »"
        } else {
            mid = "___"
        }
        let parts = [
            currentItem.beforeBlank.trimmingCharacters(in: .whitespaces),
            mid,
            currentItem.afterBlank.trimmingCharacters(in: .whitespaces)
        ].filter { !$0.isEmpty }
        return parts.joined(separator: " ")
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, payload.items.count)),
                    counterText: "\(index + 1)/\(payload.items.count)"
                )

                VStack(spacing: 16) {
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
                        text: renderedPromptText,
                        fontSize: 18,
                        weight: .bold,
                        color: AppTheme.textPrimary,
                        alignment: .center
                    )
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(AppTheme.nestedBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )

                    if useVerticalStackLayout {
                        VStack(spacing: 8) {
                            ForEach(Array(currentItem.options.enumerated()), id: \.offset) { optIdx, option in
                                verticalOptionRow(option: option, index: optIdx)
                            }
                        }
                    } else {
                        HStack(spacing: 10) {
                            ForEach(currentItem.options, id: \.self) { option in
                                horizontalOptionButton(option: option)
                            }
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

    private func horizontalOptionButton(option: String) -> some View {
        Button {
            guard evaluation == nil else { return }
            submit(option: option)
        } label: {
            Text(option)
                .font(.system(size: 15, weight: .bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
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

    private func verticalOptionRow(option: String, index optIdx: Int) -> some View {
        let letter = String(UnicodeScalar(65 + (optIdx % 26))!)
        let isCorrectOpt = evaluation != nil && option == currentItem.correctOption
        let isWrongPick = evaluation != nil && option == selectedOption && option != currentItem.correctOption

        return Button {
            guard evaluation == nil else { return }
            submit(option: option)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                Text(letter)
                    .font(.system(size: 11.5, weight: .heavy).monospacedDigit())
                    .foregroundStyle(optionForeground(option))
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(evaluation == nil ? AppTheme.cardBg : Color.white.opacity(0.6))
                    )
                    .overlay(
                        Circle().stroke(optionBorder(option), lineWidth: 1)
                    )

                Text(option)
                    .font(.system(size: 14.5, weight: .semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if isCorrectOpt {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(DomainPalette.emerald.solid)
                } else if isWrongPick {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(DomainPalette.rose.solid)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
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
