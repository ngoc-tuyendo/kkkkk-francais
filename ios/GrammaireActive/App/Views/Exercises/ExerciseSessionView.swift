import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct ExerciseSessionView: View {
    let unit: GrammarUnit
    let exercise: Exercise

    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettingsStore.self) private var settings
    @Environment(SpeechService.self) private var speech
    @Environment(ToastCenter.self) private var toast

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var progressRecords: [UnitProgressRecord] { modelContext.progressRecords }
    private var srsCards: [SRSCardRecord] { modelContext.srsCards }
    #else
    @Environment(\.modelContext) private var modelContext
    @Query private var progressRecords: [UnitProgressRecord]
    @Query private var srsCards: [SRSCardRecord]
    #endif

    @State private var isFinished: Bool = false
    @State private var finalCorrect: Int = 0
    @State private var finalTotal: Int = 0
    @State private var earnedXP: Int = 0
    @State private var sessionRunId = UUID()

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Sticky Frosted Session Header
                FrostedHeaderBar {
                    HStack(spacing: 10) {
                        IconActionButton(systemName: "xmark", label: "Close", size: 32) {
                            dismiss()
                        }

                        Rectangle()
                            .fill(AppTheme.border)
                            .frame(width: 1, height: 18)

                        VStack(alignment: .leading, spacing: 1) {
                            Text("Exercise \(exercise.exerciseNumber) · Unité \(unit.unitNumber)")
                                .font(AppTheme.FontStyle.cardTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                                .monospacedDigit()
                                .lineLimit(1)
                            Text(sessionBadgeSubtitle)
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Group {
                    if isFinished {
                        completionSummary
                            .transition(.opacity.combined(with: .scale(scale: 0.985)))
                    } else {
                        exerciseBody
                            .id(sessionRunId)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.clear)
            }

            // Floating Quick Dictionary accessible directly inside active exercises
            FloatingDictionaryOverlay()
                .zIndex(45)
        }
        .background(AppBackgroundView())
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            speech.stop()
            dismiss()
        }
        .onAppear {
            settings.activeStudyUnitCode = "\(unit.cefrLevel) · U\(unit.unitNumber)"
        }
        .onDisappear {
            speech.stop()
        }
    }

    private var sessionBadgeSubtitle: String {
        if let diagram = exercise.resolvedLabelDiagramPayload {
            switch diagram.diagramKind {
            case .clock: return "Interactive Clock"
            case .postcard: return "Postcard Diagram"
            }
        }
        return exercise.type.badgeTitle
    }

    @ViewBuilder
    private var exerciseBody: some View {
        if let diagramPayload = exercise.resolvedLabelDiagramPayload {
            LabelDiagramView(
                exercise: exercise,
                payload: diagramPayload,
                onItemEvaluated: recordAttempt,
                onFinished: finishSession
            )
        } else {
            switch exercise.payload {
            case .matchingPairs(let payload):
                MatchingPairsView(
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .inlineChoice(let payload):
                InlineChoiceView(
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .fillInBlank(let payload):
                if exercise.type == .sentenceTransform {
                    SentenceTransformView(
                        exercise: exercise,
                        payload: payload,
                        onItemEvaluated: recordAttempt,
                        onFinished: finishSession
                    )
                } else {
                    FillInBlankView(
                        exercise: exercise,
                        payload: payload,
                        onItemEvaluated: recordAttempt,
                        onFinished: finishSession
                    )
                }
            case .wordOrder(let payload):
                WordOrderView(
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .crosswordGrid(let payload):
                CrosswordGridView(
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .categorize(let payload):
                CategorizeView(
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .listeningLiaison(let payload):
                ListeningLiaisonView(
                    unit: unit,
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .listeningClozePassage(let payload):
                ListeningClozePassageView(
                    unit: unit,
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .freeWriting(let payload):
                FreeWritingView(
                    unit: unit,
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            case .labelDiagram(let payload):
                LabelDiagramView(
                    exercise: exercise,
                    payload: payload,
                    onItemEvaluated: recordAttempt,
                    onFinished: finishSession
                )
            }
        }
    }

    private var completionSummary: some View {
        let accuracyPct = finalTotal > 0 ? (Double(finalCorrect) / Double(finalTotal)) * 100.0 : 100.0
        let scorePalette = DomainPalette.forScore(accuracyPct)

        return ResettableScrollView(trigger: isFinished) {
            VStack(spacing: 16) {
                VStack(spacing: 16) {
                    CircularScoreGauge(
                        percent: accuracyPct,
                        size: 92,
                        lineWidth: 8,
                        subtitle: "SCORE"
                    )

                    VStack(spacing: 4) {
                        Text("Exercise \(exercise.exerciseNumber) Complete")
                            .font(AppTheme.FontStyle.hero)
                            .foregroundStyle(AppTheme.textPrimary)
                            .monospacedDigit()
                        Text(exercise.instructionFr)
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .multilineTextAlignment(.center)
                    }

                    HStack(spacing: 10) {
                        statBox(label: "ACCURACY", value: "\(Int(accuracyPct.rounded()))%", palette: scorePalette)
                        statBox(label: "CORRECT", value: "\(finalCorrect)/\(finalTotal)", palette: .blue)
                        statBox(label: "REWARD", value: "+\(earnedXP) XP", palette: .amber)
                    }

                    if finalCorrect < finalTotal {
                        HStack(spacing: 8) {
                            Image(systemName: "rectangle.stack.badge.plus")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DomainPalette.blue.solid)
                            Text("Missed items added to Review.")
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(DomainPalette.blue.text)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(DomainPalette.blue.softBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(DomainPalette.blue.border, lineWidth: 1)
                        )
                    }
                }
                .padding(20)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .fill(AppTheme.cardBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                HStack(spacing: 10) {
                    OutlineButton(title: "Retry", icon: "arrow.counterclockwise", fullWidth: true) {
                        withAnimation(AppTheme.Motion.spring) {
                            sessionRunId = UUID()
                            isFinished = false
                        }
                    }

                    PrimaryCTAButton(title: "Done", icon: "checkmark") {
                        toast.show("Completed Exercise \(exercise.exerciseNumber) · +\(earnedXP) XP")
                        dismiss()
                    }
                }
            }
            .padding(16)
            .padding(.top, 20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    private func statBox(label: String, value: String, palette: DomainPalette) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 17, weight: .heavy).monospacedDigit())
                .foregroundStyle(palette.text)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(AppTheme.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(palette.softBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private func recordAttempt(
        itemId: String,
        promptFr: String,
        userAnswer: String,
        result: EvaluationResult
    ) {
        let attempt = ExerciseAttemptRecord(
            levelId: unit.levelId,
            unitId: unit.id,
            exerciseId: exercise.id,
            itemId: itemId,
            grammarTag: exercise.grammarTag,
            userAnswer: userAnswer,
            status: result.status
        )
        modelContext.insert(attempt)

        if result.status != .correct {
            if let existing = srsCards.first(where: { $0.itemId == itemId }) {
                existing.applyReview(quality: result.status == .accentWarning ? .hard : .again)
            } else {
                let card = SRSCardRecord(
                    itemId: itemId,
                    levelId: unit.levelId,
                    unitId: unit.id,
                    exerciseId: exercise.id,
                    grammarTag: exercise.grammarTag,
                    promptFr: promptFr,
                    expectedAnswer: result.canonicalAnswer,
                    explanationVi: result.feedbackVi,
                    nextReviewDate: Date()
                )
                modelContext.insert(card)
            }
        }
        try? modelContext.save()
    }

    private func finishSession(correctCount: Int, totalCount: Int) {
        finalCorrect = correctCount
        finalTotal = totalCount
        let accuracy = totalCount > 0 ? Double(correctCount) / Double(totalCount) : 1.0
        let xp = max(10, Int((Double(exercise.points ?? 10) * 2.0 * accuracy).rounded()))
        earnedXP = xp

        if let existing = progressRecords.first(where: { $0.unitId == unit.id }) {
            if !existing.completedExerciseIds.contains(exercise.id) {
                existing.completedExerciseIds.append(exercise.id)
            }
            existing.totalExercises = unit.exercises.count
            existing.bestAccuracy = max(existing.bestAccuracy, accuracy)
            existing.xpEarned += xp
            existing.lastStudiedAt = Date()
        } else {
            let record = UnitProgressRecord(
                unitId: unit.id,
                levelId: unit.levelId,
                theoryCompleted: false,
                completedExerciseIds: [exercise.id],
                totalExercises: unit.exercises.count,
                bestAccuracy: accuracy,
                xpEarned: xp
            )
            modelContext.insert(record)
        }
        try? modelContext.save()
        withAnimation(AppTheme.Motion.spring) {
            isFinished = true
        }
    }
}

// MARK: - Shared Exercise Header Banner & Feedback Card

struct ExerciseHeaderBanner: View {
    let exercise: Exercise
    let progress: Double
    let counterText: String

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                FlatProgressBar(value: progress, color: AppTheme.accent, height: 6)
                Text(counterText)
                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                if let audioFile = exercise.audioFile {
                    let isPlayingThisTrack = speech.isPlayingCD && speech.activeAudioFile == audioFile
                    Button {
                        speech.playFullTrack(audioFile: audioFile, slow: settings.slowSpeechDefault)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isPlayingThisTrack ? "stop.fill" : "headphones")
                                .font(.system(size: 10.5, weight: .bold))
                            Text(exercise.cdTrackNumber.map { "CD #\($0)" } ?? "CD")
                                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isPlayingThisTrack ? DomainPalette.rose.softBg : DomainPalette.blue.softBg)
                        )
                        .foregroundStyle(isPlayingThisTrack ? DomainPalette.rose.text : DomainPalette.blue.text)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                SelectableFrenchText(
                    text: exercise.instructionFr,
                    fontSize: 14,
                    weight: .bold,
                    color: AppTheme.textPrimary
                )
                Text(exercise.instructionVi)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            if let ex = exercise.example, let p = ex.promptFr, let a = ex.answerFr {
                HStack(alignment: .top, spacing: 6) {
                    Text("EXAMPLE")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DomainPalette.blue.text)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                .fill(DomainPalette.blue.softBg)
                        )
                    SelectableFrenchText(
                        text: "\(p) → \(a)",
                        fontSize: 12,
                        weight: .regular,
                        color: AppTheme.textBody
                    )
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
    }
}

struct FeedbackCardView: View {
    let result: EvaluationResult
    let audioTranscript: String?
    var audioFile: String? = nil
    var audioStartSec: Double? = nil
    var audioEndSec: Double? = nil
    let onNext: () -> Void
    let nextLabel: String
    var onRetry: (() -> Void)? = nil

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    private var palette: DomainPalette {
        switch result.status {
        case .correct: return .emerald
        case .accentWarning: return .amber
        case .incorrect: return .rose
        }
    }

    private var iconName: String {
        switch result.status {
        case .correct: return "checkmark.circle.fill"
        case .accentWarning: return "exclamationmark.circle.fill"
        case .incorrect: return "xmark.circle.fill"
        }
    }

    private var heading: String {
        switch result.status {
        case .correct: return "Correct"
        case .accentWarning: return "Check Accents"
        case .incorrect: return "Incorrect"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.solid)

                Text(heading)
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(palette.text)

                Spacer()

                if audioFile != nil || audioTranscript != nil {
                    IconActionButton(
                        systemName: audioFile != nil ? "headphones" : "speaker.wave.2",
                        label: audioFile != nil ? "Play CD audio" : "Listen",
                        size: 32
                    ) {
                        speech.playExerciseAudio(
                            audioFile: audioFile,
                            startSec: audioStartSec,
                            endSec: audioEndSec,
                            fallbackText: audioTranscript,
                            slow: settings.slowSpeechDefault
                        )
                    }
                }
            }

            SelectableFrenchText(
                text: result.feedbackVi,
                fontSize: 13.5,
                weight: .regular,
                color: AppTheme.textBody
            )

            if result.status != .correct, let onRetry {
                HStack(spacing: 10) {
                    OutlineButton(title: "Retry", icon: "arrow.counterclockwise", fullWidth: true, action: onRetry)
                    PrimaryCTAButton(title: nextLabel, icon: "arrow.right", tint: palette.solid, action: onNext)
                }
            } else {
                PrimaryCTAButton(title: nextLabel, icon: "arrow.right", tint: palette.solid, action: onNext)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(palette.softBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.985)))
    }
}
