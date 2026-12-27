import SwiftUI
import GrammaireCore

struct FreeWritingView: View {
    let unit: GrammarUnit
    let exercise: Exercise
    let payload: FreeWritingPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(DictionaryService.self) private var dictionary
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var tutor = WritingTutorService()
    @State private var promptDrafts: [String] = [""]
    @State private var activePromptIndex: Int = 0
    @State private var showGuide: Bool = true
    @State private var showModelAnswer: Bool = false
    @State private var aiFeedback: WritingTutorFeedback?
    @State private var hasRecordedAttempt: Bool = false

    private var prompts: [String] {
        payload.promptsFr.isEmpty ? [exercise.instructionFr] : payload.promptsFr
    }

    private var isMultiPrompt: Bool {
        prompts.count > 1
    }

    private var combinedSubmission: String {
        if isMultiPrompt {
            return prompts.enumerated().compactMap { idx, prompt in
                let draft = idx < promptDrafts.count ? promptDrafts[idx].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                guard !draft.isEmpty else { return nil }
                return "\(idx + 1). [\(prompt)] \(draft)"
            }.joined(separator: "\n")
        }
        return (promptDrafts.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var wordCount: Int {
        promptDrafts
            .joined(separator: " ")
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            .count
    }

    private var hasNonEmptyDraft: Bool {
        !combinedSubmission.isEmpty
    }

    private var hasModelAnswers: Bool {
        payload.referenceAnswersFr.contains {
            let t = $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !t.isEmpty && t != "production libre."
        }
    }

    private var resolvedAPIKey: String? {
        dictionary.resolvedAPIKey(userConfiguredKey: settings.geminiApiKey)
    }

    var body: some View {
        ResettableScrollView(trigger: exercise.id) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: aiFeedback != nil || showModelAnswer ? 1.0 : (hasNonEmptyDraft ? 0.5 : 0.1),
                    counterText: isMultiPrompt ? "\(prompts.count) prompts" : "\(wordCount) words"
                )

                // Collapsible Writing Guide & Checklist (Rubric)
                if !payload.rubricVi.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation(AppTheme.Motion.quick) {
                                showGuide.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "checklist")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(DomainPalette.amber.solid)
                                Text("WRITING GUIDE & CHECKLIST")
                                    .font(AppTheme.FontStyle.microHeader)
                                    .foregroundStyle(DomainPalette.amber.text)
                                Spacer()
                                Image(systemName: showGuide ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(DomainPalette.amber.text)
                            }
                        }
                        .buttonStyle(.plain)

                        if showGuide {
                            Text(payload.rubricVi)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textBody)
                        }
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

                // Writing Prompt & Editor Card
                VStack(alignment: .leading, spacing: 12) {
                    if isMultiPrompt {
                        ForEach(Array(prompts.enumerated()), id: \.offset) { idx, prompt in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text("#\(idx + 1)")
                                        .font(.system(size: 10.5, weight: .heavy).monospacedDigit())
                                        .foregroundStyle(DomainPalette.blue.text)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(DomainPalette.blue.softBg))
                                    SelectableFrenchText(
                                        text: prompt,
                                        fontSize: 13.5,
                                        weight: .bold,
                                        color: AppTheme.textPrimary
                                    )
                                }

                                TextField(
                                    "Write your French sentence...",
                                    text: Binding(
                                        get: { idx < promptDrafts.count ? promptDrafts[idx] : "" },
                                        set: { newVal in
                                            ensureDraftsSize()
                                            promptDrafts[idx] = newVal
                                            activePromptIndex = idx
                                        }
                                    ),
                                    axis: .vertical
                                )
                                .font(AppTheme.FontStyle.bodyMedium)
                                .foregroundStyle(AppTheme.textPrimary)
                                .lineLimit(2...4)
                                .disableAutocapitalization()
                                .autocorrectionDisabled()
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .fill(AppTheme.inputBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .stroke(activePromptIndex == idx ? AppTheme.selectedBorder : AppTheme.inputBorder, lineWidth: activePromptIndex == idx ? 1.5 : 1)
                                )
                            }
                        }
                    } else {
                        // Single-prompt full writing box
                        if let prompt = prompts.first,
                           prompt.trimmingCharacters(in: .whitespacesAndNewlines) != exercise.instructionFr.trimmingCharacters(in: .whitespacesAndNewlines) {
                            SelectableFrenchText(
                                text: prompt,
                                fontSize: 14,
                                weight: .semibold,
                                color: AppTheme.textPrimary
                            )
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(AppTheme.nestedBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .stroke(AppTheme.border, lineWidth: 1)
                            )
                        }

                        HStack {
                            Text("YOUR FRENCH DRAFT")
                                .font(AppTheme.FontStyle.microHeader)
                                .foregroundStyle(AppTheme.textMuted)
                            Spacer()
                            Text("\(wordCount) \(wordCount == 1 ? "word" : "words")")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(AppTheme.textSubtle)
                        }

                        ZStack(alignment: .topLeading) {
                            TextEditor(
                                text: Binding(
                                    get: { promptDrafts.first ?? "" },
                                    set: { newVal in
                                        ensureDraftsSize()
                                        promptDrafts[0] = newVal
                                        activePromptIndex = 0
                                    }
                                )
                            )
                            .font(AppTheme.FontStyle.body)
                            .foregroundStyle(AppTheme.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 148)
                            .padding(8)

                            if (promptDrafts.first ?? "").isEmpty {
                                Text("Écris ta réponse en français ici...")
                                    .font(AppTheme.FontStyle.body)
                                    .foregroundStyle(AppTheme.textSubtle)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 16)
                                    .allowsHitTesting(false)
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.inputBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.selectedBorder, lineWidth: 1.25)
                        )
                    }

                    FrenchAccentBar { char in
                        ensureDraftsSize()
                        let target = min(activePromptIndex, promptDrafts.count - 1)
                        promptDrafts[target] += char
                    }

                    // Primary AI Tutor Grading + Offline Model Answer actions
                    VStack(spacing: 8) {
                        Button {
                            Task { await runAITutorGrading() }
                        } label: {
                            HStack(spacing: 7) {
                                if tutor.isGrading {
                                    ProgressView()
                                        .controlSize(.small)
                                        .tint(.white)
                                } else {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                Text(tutor.isGrading
                                     ? "AI Tutor is reviewing..."
                                     : (aiFeedback == nil ? "Grade with AI Tutor" : "Re-grade with AI Tutor"))
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(hasNonEmptyDraft && !tutor.isGrading ? Color.white : AppTheme.disabledText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(hasNonEmptyDraft && !tutor.isGrading ? DomainPalette.indigo.solid : AppTheme.disabledBg)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!hasNonEmptyDraft || tutor.isGrading)

                        OutlineButton(
                            title: showModelAnswer ? "Hide Model Answer" : "Compare Model Answer (Offline)",
                            icon: showModelAnswer ? "eye.slash" : "doc.text.magnifyingglass",
                            fullWidth: true
                        ) {
                            withAnimation(AppTheme.Motion.spring) {
                                showModelAnswer.toggle()
                            }
                        }
                    }

                    if let err = tutor.errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(DomainPalette.rose.solid)
                                .padding(.top, 2)
                            Text(err)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(DomainPalette.rose.text)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(DomainPalette.rose.softBg)
                        )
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

                // AI Tutor Result Card
                if let feedback = aiFeedback {
                    aiFeedbackCard(feedback)
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                }

                // Offline Model Answer & Self-Check Card
                if showModelAnswer {
                    modelAnswerSelfCheckCard
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            ensureDraftsSize()
        }
    }

    // MARK: - AI Tutor Feedback Card

    private func aiFeedbackCard(_ fb: WritingTutorFeedback) -> some View {
        let palette = DomainPalette.forScore(Double(fb.clampedScore))

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.solid)
                Text("AI TUTOR FEEDBACK")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(palette.text)
                Spacer()
                Text("\(fb.clampedScore)/100")
                    .font(.system(size: 13, weight: .heavy).monospacedDigit())
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.softBg))
                    .overlay(Capsule().stroke(palette.border, lineWidth: 1))
            }

            if !fb.praiseVi.isEmpty {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "hand.thumbsup.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(DomainPalette.emerald.solid)
                        .padding(.top, 2)
                    Text(fb.praiseVi)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textBody)
                }
            }

            Text(fb.summaryVi)
                .font(AppTheme.FontStyle.body)
                .foregroundStyle(AppTheme.textPrimary)

            // Corrected French Version with TTS Speak
            if !fb.correctedTextFr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("CORRECTED FRENCH")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(DomainPalette.emerald.text)
                        Spacer()
                        IconActionButton(systemName: "speaker.wave.2", label: "Listen to corrected French", size: 28) {
                            speech.speakFrench(fb.correctedTextFr, slow: settings.slowSpeechDefault)
                        }
                    }

                    SelectableFrenchText(
                        text: fb.correctedTextFr,
                        fontSize: 14,
                        weight: .medium,
                        color: AppTheme.textPrimary
                    )
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(DomainPalette.emerald.softBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .stroke(DomainPalette.emerald.border, lineWidth: 1)
                )
            }

            // Specific Corrections Breakdown
            if !fb.corrections.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CORRECTIONS (\(fb.corrections.count))")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppTheme.textMuted)

                    ForEach(fb.corrections) { corr in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(corr.original)
                                    .font(.system(size: 13, weight: .semibold))
                                    .strikethrough(true, color: DomainPalette.rose.solid)
                                    .foregroundStyle(DomainPalette.rose.text)
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AppTheme.textSubtle)
                                Text(corr.corrected)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(DomainPalette.emerald.text)
                            }
                            Text(corr.explanationVi)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textBody)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(AppTheme.nestedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                    }
                }
            }

            PrimaryCTAButton(
                title: "Complete Exercise",
                icon: "checkmark",
                tint: palette.solid
            ) {
                let total = 10
                let scoreOutOfTen = max(1, Int((Double(fb.clampedScore) / 10.0).rounded()))
                onFinished(scoreOutOfTen, total)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(palette.border, lineWidth: 1.5)
        )
    }

    // MARK: - Offline Model Answer & Self-Check Card

    private var modelAnswerSelfCheckCard: some View {
        let joinedRef = payload.referenceAnswersFr.joined(separator: "\n")

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(hasModelAnswers ? "MODEL ANSWER (CORRIGÉ)" : "SELF-CHECK RUBRIC", systemImage: "book.pages.fill")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(DomainPalette.blue.text)
                Spacer()
                if hasModelAnswers {
                    IconActionButton(systemName: "speaker.wave.2", label: "Listen to model answer", size: 28) {
                        speech.speakFrench(joinedRef, slow: settings.slowSpeechDefault)
                    }
                }
            }

            if hasModelAnswers {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(payload.referenceAnswersFr.enumerated()), id: \.offset) { _, ref in
                        SelectableFrenchText(
                            text: ref,
                            fontSize: 13.5,
                            weight: .medium,
                            color: AppTheme.textPrimary
                        )
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(AppTheme.nestedBg)
                )
            } else {
                Text("Đây là bài tự luận mở (Production libre). Đối chiếu bài viết của bạn theo tiêu chí ở khung Writing Guide phía trên.")
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            if aiFeedback == nil {
                HStack(spacing: 10) {
                    OutlineButton(title: "Needs Review", icon: "arrow.counterclockwise", fullWidth: true) {
                        completeSelfCheck(confident: false)
                    }
                    PrimaryCTAButton(title: "Done — Looks Good", icon: "checkmark", tint: DomainPalette.emerald.solid) {
                        completeSelfCheck(confident: true)
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(DomainPalette.blue.border, lineWidth: 1)
        )
    }

    // MARK: - Actions

    private func ensureDraftsSize() {
        let needed = max(1, prompts.count)
        if promptDrafts.count != needed {
            promptDrafts = Array(repeating: "", count: needed)
        }
    }

    private func runAITutorGrading() async {
        guard let apiKey = resolvedAPIKey else {
            tutor.errorMessage = "Chưa có Gemini API Key. Hãy thêm key trong Settings để chấm tự động, hoặc dùng nút « Compare Model Answer (Offline) » ngay bên dưới."
            withAnimation(AppTheme.Motion.spring) {
                showModelAnswer = true
            }
            return
        }

        if let feedback = await tutor.grade(
            unit: unit,
            exercise: exercise,
            payload: payload,
            learnerText: combinedSubmission,
            apiKey: apiKey
        ) {
            withAnimation(AppTheme.Motion.spring) {
                aiFeedback = feedback
            }
            if !hasRecordedAttempt {
                hasRecordedAttempt = true
                let evalResult = EvaluationResult(
                    status: feedback.gradeStatus,
                    canonicalAnswer: feedback.correctedTextFr,
                    feedbackVi: "\(feedback.summaryVi) (\(feedback.clampedScore)/100)"
                )
                onItemEvaluated(
                    "\(exercise.id)_writing",
                    prompts.first ?? exercise.instructionFr,
                    combinedSubmission,
                    evalResult
                )
            }
        }
    }

    private func completeSelfCheck(confident: Bool) {
        let modelText = payload.referenceAnswersFr.joined(separator: "\n")
        if !hasRecordedAttempt {
            hasRecordedAttempt = true
            let evalResult = EvaluationResult(
                status: confident ? .correct : .accentWarning,
                canonicalAnswer: modelText,
                feedbackVi: payload.rubricVi
            )
            onItemEvaluated(
                "\(exercise.id)_writing",
                prompts.first ?? exercise.instructionFr,
                combinedSubmission.isEmpty ? "(Self-checked)" : combinedSubmission,
                evalResult
            )
        }
        onFinished(confident ? 1 : 0, 1)
    }
}
