import SwiftUI
import GrammaireCore

struct ListeningLiaisonView: View {
    let unit: GrammarUnit
    let exercise: Exercise
    let payload: ListeningLiaisonPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(CurriculumStore.self) private var store
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var selectedGaps: Set<Int> = []
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    private var items: [ListeningLiaisonPayload.ParsedItem] {
        payload.parsedItems(exerciseId: exercise.id)
    }

    private var currentItem: ListeningLiaisonPayload.ParsedItem? {
        guard index < items.count else { return nil }
        return items[index]
    }

    private var currentAudioTiming: CDTrackItemTiming? {
        guard let cd = store.cdCatalog(for: unit.cefr) else { return nil }
        let track = cd.tracks.first(where: { t in
            if let num = exercise.cdTrackNumber, t.trackNumber == num { return true }
            if let file = exercise.audioFile, t.audioFile == file { return true }
            return false
        })
        guard let timings = track?.itemTimings, index < timings.count else { return nil }
        return timings[index]
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, items.count)),
                    counterText: "\(min(index + 1, max(1, items.count)))/\(max(1, items.count))"
                )

                if let item = currentItem {
                    VStack(spacing: 16) {
                        // Audio Playback Controls
                        HStack(spacing: 8) {
                            PrimaryCTAButton(
                                title: exercise.audioFile != nil ? "Play CD" : "Listen",
                                icon: exercise.audioFile != nil ? "headphones" : "speaker.wave.2.fill",
                                compact: true
                            ) {
                                playCurrentAudio(item: item, slow: false)
                            }

                            OutlineButton(title: "Slow 0.75×", icon: "tortoise.fill", compact: true) {
                                playCurrentAudio(item: item, slow: true)
                            }
                        }

                        // Helper instruction
                        VStack(spacing: 4) {
                            Text("TAP BETWEEN WORDS TO MARK LIAISON (‿)")
                                .font(AppTheme.FontStyle.microHeader)
                                .foregroundStyle(AppTheme.textMuted)
                            Text("Chạm vào khoảng trống giữa 2 từ nếu bạn nghe thấy nối âm [z]. Nếu không có nối âm, bấm « Pas de liaison ».")
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textSubtle)
                                .multilineTextAlignment(.center)
                        }

                        // Interactive Word + Liaison Gap Ribbon
                        FlowChipLayout(spacing: 6) {
                            ForEach(Array(item.words.enumerated()), id: \.offset) { wIdx, word in
                                Text(word)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 6)

                                if wIdx < item.words.count - 1 {
                                    liaisonGapButton(gapIndex: wIdx, item: item)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.nestedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )

                        // Preview of marked sentence
                        HStack(spacing: 6) {
                            Image(systemName: selectedGaps.isEmpty ? "circle.dashed" : "link")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(selectedGaps.isEmpty ? AppTheme.textSubtle : DomainPalette.blue.solid)
                            Text(selectedGaps.isEmpty
                                 ? "No liaison marked (Pas de liaison)"
                                 : ListeningLiaisonPayload.renderWithMarks(words: item.words, gaps: selectedGaps))
                                .font(AppTheme.FontStyle.bodyMedium)
                                .foregroundStyle(selectedGaps.isEmpty ? AppTheme.textMuted : DomainPalette.blue.text)
                            Spacer()
                            if !selectedGaps.isEmpty && evaluation == nil {
                                Button("Clear") {
                                    withAnimation(AppTheme.Motion.quick) {
                                        selectedGaps.removeAll()
                                    }
                                }
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.danger)
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(AppTheme.subtleBg)
                        )

                        if evaluation == nil {
                            PrimaryCTAButton(
                                title: selectedGaps.isEmpty ? "Check (Pas de liaison)" : "Check Liaison",
                                icon: "checkmark"
                            ) {
                                checkCurrentItem(item)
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
                            audioTranscript: item.displayPromptFr,
                            audioFile: exercise.audioFile,
                            audioStartSec: currentAudioTiming?.startSec,
                            audioEndSec: currentAudioTiming?.endSec,
                            onNext: advance,
                            nextLabel: index + 1 < items.count ? "Next" : "Results",
                            onRetry: retryCurrentItem
                        )

                        if !payload.rubricVi.isEmpty && index == items.count - 1 {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("TỔNG KẾT NỐI ÂM (LIAISON)", systemImage: "lightbulb.fill")
                                    .font(AppTheme.FontStyle.microHeader)
                                    .foregroundStyle(DomainPalette.amber.text)
                                Text(payload.rubricVi)
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(AppTheme.textBody)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(DomainPalette.amber.softBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .stroke(DomainPalette.amber.border, lineWidth: 1)
                            )
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            if let item = currentItem {
                playCurrentAudio(item: item, slow: settings.slowSpeechDefault)
            }
        }
    }

    private func liaisonGapButton(gapIndex: Int, item: ListeningLiaisonPayload.ParsedItem) -> some View {
        let isSelected = selectedGaps.contains(gapIndex)
        let isExpected = item.expectedLiaisonGaps.contains(gapIndex)
        let isChecked = evaluation != nil

        let symbol: String
        let fg: Color
        let bg: Color
        let border: Color

        if !isChecked {
            if isSelected {
                symbol = "‿"
                fg = DomainPalette.blue.text
                bg = DomainPalette.blue.softBg
                border = DomainPalette.blue.solid
            } else {
                symbol = "·"
                fg = AppTheme.textSubtle
                bg = AppTheme.cardBg
                border = AppTheme.inputBorder
            }
        } else {
            if isSelected && isExpected {
                symbol = "‿"
                fg = DomainPalette.emerald.text
                bg = DomainPalette.emerald.softBg
                border = DomainPalette.emerald.solid
            } else if !isSelected && isExpected {
                symbol = "‿"
                fg = DomainPalette.amber.text
                bg = DomainPalette.amber.softBg
                border = DomainPalette.amber.solid
            } else if isSelected && !isExpected {
                symbol = "✕"
                fg = DomainPalette.rose.text
                bg = DomainPalette.rose.softBg
                border = DomainPalette.rose.solid
            } else {
                symbol = "·"
                fg = AppTheme.textSubtle.opacity(0.4)
                bg = Color.clear
                border = Color.clear
            }
        }

        return Button {
            guard !isChecked else { return }
            withAnimation(AppTheme.Motion.quick) {
                if selectedGaps.contains(gapIndex) {
                    selectedGaps.remove(gapIndex)
                } else {
                    selectedGaps.insert(gapIndex)
                }
            }
        } label: {
            Text(symbol)
                .font(.system(size: symbol == "‿" ? 20 : 15, weight: .heavy))
                .foregroundStyle(fg)
                .frame(width: 34, height: 34)
                .background(
                    Circle().fill(bg)
                )
                .overlay(
                    Circle().stroke(border, lineWidth: isSelected || (isChecked && isExpected) ? 1.5 : 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(isChecked)
        .accessibilityLabel("Liaison gap \(gapIndex + 1)")
    }

    private func playCurrentAudio(item: ListeningLiaisonPayload.ParsedItem, slow: Bool) {
        speech.playExerciseAudio(
            audioFile: exercise.audioFile,
            startSec: currentAudioTiming?.startSec,
            endSec: currentAudioTiming?.endSec,
            fallbackText: item.displayPromptFr,
            slow: slow
        )
    }

    private func checkCurrentItem(_ item: ListeningLiaisonPayload.ParsedItem) {
        let result = AnswerEvaluator.evaluateLiaison(
            selectedGaps: selectedGaps,
            item: item,
            rubricVi: payload.rubricVi
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = result
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if result.status == .correct {
                correctCount += 1
            }
            let userAnswerText = selectedGaps.isEmpty
                ? "Pas de liaison"
                : ListeningLiaisonPayload.renderWithMarks(words: item.words, gaps: selectedGaps)
            onItemEvaluated(item.id, item.displayPromptFr, userAnswerText, result)
        }
    }

    private func retryCurrentItem() {
        withAnimation(AppTheme.Motion.quick) {
            selectedGaps.removeAll()
            evaluation = nil
        }
    }

    private func advance() {
        speech.stop()
        if index + 1 < items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                selectedGaps.removeAll()
                evaluation = nil
                hasAttemptedCurrentItem = false
            }
            if let nextItem = currentItem {
                playCurrentAudio(item: nextItem, slow: settings.slowSpeechDefault)
            }
        } else {
            onFinished(correctCount, items.count)
        }
    }
}
