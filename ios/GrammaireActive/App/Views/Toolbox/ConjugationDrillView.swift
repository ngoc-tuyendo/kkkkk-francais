import SwiftUI
import GrammaireCore

enum ConjugationDrillStorage {
    static let highScoreKey = "conj_drill_high_score"
    static let bestComboKey = "conj_drill_best_combo"
    static let sessionsCountKey = "conj_drill_sessions_count"

    static var highScore: Int { UserDefaults.standard.integer(forKey: highScoreKey) }
    static var bestCombo: Int { UserDefaults.standard.integer(forKey: bestComboKey) }
    static var sessionsCount: Int { UserDefaults.standard.integer(forKey: sessionsCountKey) }
}

struct ConjugationDrillView: View {
    let verbs: [VerbConjugation]

    private enum Phase {
        case setup
        case playing
        case finished
    }

    private struct MissedEntry: Identifiable {
        let id = UUID()
        let question: ConjugationDrillQuestion
        let userAnswer: String
    }

    private struct FlashFeedback {
        let status: GradeStatus
        let selectedText: String
        let pointsAwarded: Int
        let multiplierLabel: String?
        let expectedForm: String
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var phase: Phase = .setup
    @State private var selectedTense: DrillTense = .mixed
    @State private var inputMode: DrillInputMode = .multipleChoice
    @State private var verbScope: DrillVerbScope = .all

    // Active round state
    @State private var remainingSeconds: Double = 60.0
    @State private var questionPool: [ConjugationDrillQuestion] = []
    @State private var poolCursor: Int = 0
    @State private var currentQuestion: ConjugationDrillQuestion?
    @State private var typedAnswer: String = ""
    @State private var flashFeedback: FlashFeedback? = nil

    @State private var score: Int = 0
    @State private var combo: Int = 0
    @State private var bestRoundCombo: Int = 0
    @State private var answeredCount: Int = 0
    @State private var correctCount: Int = 0
    @State private var missedEntries: [MissedEntry] = []
    @State private var isNewHighScore: Bool = false

    @State private var timerTask: Task<Void, Never>?
    @State private var advanceTask: Task<Void, Never>?

    private let roundDuration: Double = 60.0

    var body: some View {
        VStack(spacing: 0) {
            FrostedHeaderBar {
                HStack(spacing: 10) {
                    IconActionButton(systemName: "xmark", label: "Close", size: 32) {
                        stopAllTasks()
                        speech.stop()
                        dismiss()
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("60s Conjugation Drill")
                            .font(AppTheme.FontStyle.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("Chia động từ nhanh · Combo & High Score")
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if phase == .playing {
                        Button {
                            finishRound()
                        } label: {
                            Text("End")
                                .font(AppTheme.FontStyle.control)
                                .foregroundStyle(DomainPalette.rose.text)
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                .background(Capsule().fill(DomainPalette.rose.softBg))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ResettableScrollView(trigger: "\(phase)") {
                VStack(spacing: 14) {
                    switch phase {
                    case .setup:
                        setupView
                    case .playing:
                        playingView
                    case .finished:
                        finishedView
                    }
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
        }
        .background(AppBackgroundView())
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            stopAllTasks()
            speech.stop()
            dismiss()
        }
        .onDisappear {
            stopAllTasks()
            speech.stop()
        }
    }

    // MARK: - 1. Setup Screen

    private var setupView: some View {
        let poolPreviewCount = ConjugationDrillEngine.buildQuestionPool(
            verbs: verbs,
            tense: selectedTense,
            scope: verbScope
        ).count

        return VStack(spacing: 14) {
            // Personal Best Banner
            HStack(spacing: 10) {
                recordPill(
                    icon: "trophy.fill",
                    label: "HIGH SCORE",
                    value: "\(ConjugationDrillStorage.highScore)",
                    palette: .amber
                )
                recordPill(
                    icon: "flame.fill",
                    label: "BEST COMBO",
                    value: "\(ConjugationDrillStorage.bestCombo)×",
                    palette: .orange
                )
                recordPill(
                    icon: "bolt.fill",
                    label: "ROUNDS",
                    value: "\(ConjugationDrillStorage.sessionsCount)",
                    palette: .blue
                )
            }

            // Configuration Card
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TENSE (THÌ)")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    FilterPillStrip(
                        selection: $selectedTense,
                        items: DrillTense.allCases.map {
                            FilterPillItem(value: $0, label: $0.labelFr)
                        }
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("MODE (CHẾ ĐỘ)")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    SegmentedPillControl(
                        selection: $inputMode,
                        options: DrillInputMode.allCases.map {
                            SegmentedPillOption(value: $0, title: $0.label)
                        }
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("VERB SCOPE (NHÓM ĐỘNG TỪ)")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    FilterPillStrip(
                        selection: $verbScope,
                        items: DrillVerbScope.allCases.map {
                            FilterPillItem(value: $0, label: $0.label)
                        }
                    )
                }

                HStack(spacing: 8) {
                    Image(systemName: "timer")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DomainPalette.indigo.solid)
                    Text("60 giây · \(poolPreviewCount) câu hỏi trong bộ đề · Combo 3×/5×/10× nhân điểm tới 3×!")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textBody)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(DomainPalette.indigo.softBg)
                )

                PrimaryCTAButton(
                    title: "Start 60-Second Sprint",
                    icon: "play.fill",
                    tint: DomainPalette.indigo.solid,
                    isDisabled: poolPreviewCount == 0
                ) {
                    startRound()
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
        }
    }

    private func recordPill(icon: String, label: String, value: String, palette: DomainPalette) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.solid)
                Text(value)
                    .font(.system(size: 17, weight: .heavy).monospacedDigit())
                    .foregroundStyle(palette.text)
            }
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(AppTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(palette.softBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    // MARK: - 2. Active 60s Playing View

    private var timerColor: Color {
        if remainingSeconds <= 8 { return DomainPalette.rose.solid }
        if remainingSeconds <= 15 { return DomainPalette.amber.solid }
        return DomainPalette.emerald.solid
    }

    private var playingView: some View {
        VStack(spacing: 14) {
            // Live Arcade HUD
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    // Countdown Timer
                    HStack(spacing: 5) {
                        Image(systemName: "timer")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(timerColor)
                        Text(String(format: "%.1fs", max(0, remainingSeconds)))
                            .font(.system(size: 16, weight: .heavy).monospacedDigit())
                            .foregroundStyle(remainingSeconds <= 10 ? DomainPalette.rose.text : AppTheme.textPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(AppTheme.nestedBg))
                    .overlay(Capsule().stroke(timerColor.opacity(0.6), lineWidth: 1.25))

                    Spacer()

                    // Combo Badge
                    if combo >= 2 {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text("\(combo) combo")
                                .font(.system(size: 12, weight: .heavy).monospacedDigit())
                        }
                        .foregroundStyle(combo >= 5 ? DomainPalette.rose.text : DomainPalette.orange.text)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(combo >= 5 ? DomainPalette.rose.softBg : DomainPalette.orange.softBg))
                        .transition(.scale.combined(with: .opacity))
                    }

                    // Live Score
                    HStack(spacing: 4) {
                        Text("\(score)")
                            .font(.system(size: 18, weight: .heavy).monospacedDigit())
                            .foregroundStyle(DomainPalette.indigo.text)
                        Text("pts")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(DomainPalette.indigo.softBg))
                }

                FlatProgressBar(
                    value: max(0, remainingSeconds / roundDuration),
                    color: timerColor,
                    height: 6
                )
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )

            // Question Card
            if let q = currentQuestion {
                VStack(spacing: 16) {
                    // Tense + Unit Pill
                    HStack {
                        let tensePalette: DomainPalette = {
                            switch q.tense {
                            case .present: return .blue
                            case .passeCompose: return .emerald
                            case .imparfait: return .amber
                            case .futur: return .indigo
                            case .imperatif: return .violet
                            case .mixed, .mixedA2: return .blue
                            }
                        }()
                        Text(q.tense.badgeLabel)
                            .font(.system(size: 10.5, weight: .heavy))
                            .foregroundStyle(tensePalette.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(tensePalette.softBg))

                        Text("U\(q.unitRef)")
                            .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)

                        Spacer()

                        if let fb = flashFeedback {
                            feedbackChip(fb)
                        } else {
                            Text("#\(answeredCount + 1)")
                                .font(.system(size: 11, weight: .bold).monospacedDigit())
                                .foregroundStyle(AppTheme.textSubtle)
                        }
                    }

                    // Infinitive + Pronoun Prompt
                    VStack(spacing: 6) {
                        Text(q.verbInfinitive.uppercased())
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(AppTheme.textPrimary)

                        Text(q.meaningVi)
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)

                        HStack(spacing: 8) {
                            Text(q.pronounLabel)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(DomainPalette.indigo.text)
                            Text("+")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(AppTheme.textSubtle)
                            Text(flashFeedback != nil ? q.expectedForm : "___")
                                .font(.system(size: 19, weight: .heavy))
                                .foregroundStyle(
                                    flashFeedback == nil
                                        ? AppTheme.textPrimary
                                        : (flashFeedback?.status == .incorrect ? DomainPalette.emerald.text : DomainPalette.emerald.solid)
                                )
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.nestedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                        .padding(.top, 4)
                    }

                    // Input Controls
                    if inputMode == .multipleChoice {
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                            spacing: 10
                        ) {
                            ForEach(q.choices, id: \.self) { choice in
                                drillChoiceButton(choice, for: q)
                            }
                        }
                    } else {
                        VStack(spacing: 10) {
                            TextField("Type conjugated form...", text: $typedAnswer)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(AppTheme.textPrimary)
                                .disableAutocapitalization()
                                .autocorrectionDisabled()
                                .textFieldStyle(.plain)
                                .onSubmit {
                                    if flashFeedback == nil && !typedAnswer.trimmingCharacters(in: .whitespaces).isEmpty {
                                        submitAnswer(typedAnswer, for: q)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .fill(AppTheme.inputBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .stroke(AppTheme.selectedBorder, lineWidth: 1.5)
                                )
                                .disabled(flashFeedback != nil)

                            FrenchAccentBar { char in
                                guard flashFeedback == nil else { return }
                                typedAnswer += char
                            }

                            PrimaryCTAButton(
                                title: "Submit",
                                icon: "bolt.fill",
                                tint: DomainPalette.indigo.solid,
                                isDisabled: flashFeedback != nil || typedAnswer.trimmingCharacters(in: .whitespaces).isEmpty
                            ) {
                                submitAnswer(typedAnswer, for: q)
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
                        .stroke(cardBorderColor, lineWidth: flashFeedback != nil ? 2 : 1)
                )
            }
        }
    }

    private var cardBorderColor: Color {
        guard let fb = flashFeedback else { return AppTheme.border }
        switch fb.status {
        case .correct: return DomainPalette.emerald.solid
        case .accentWarning: return DomainPalette.amber.solid
        case .incorrect: return DomainPalette.rose.solid
        }
    }

    private func feedbackChip(_ fb: FlashFeedback) -> some View {
        let palette: DomainPalette = {
            switch fb.status {
            case .correct: return .emerald
            case .accentWarning: return .amber
            case .incorrect: return .rose
            }
        }()

        let label: String = {
            switch fb.status {
            case .correct:
                if let m = fb.multiplierLabel {
                    return "+\(fb.pointsAwarded) (\(m))"
                }
                return "+\(fb.pointsAwarded)"
            case .accentWarning:
                return "+\(fb.pointsAwarded) · Accent"
            case .incorrect:
                return "→ \(fb.expectedForm)"
            }
        }()

        return Text(label)
            .font(.system(size: 11.5, weight: .heavy).monospacedDigit())
            .foregroundStyle(palette.text)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.softBg))
            .transition(.scale.combined(with: .opacity))
    }

    private func drillChoiceButton(_ choice: String, for q: ConjugationDrillQuestion) -> some View {
        let fb = flashFeedback
        let isCorrectChoice = AnswerEvaluator.normalize(choice) == AnswerEvaluator.normalize(q.expectedForm)
        let isChosen = fb != nil && AnswerEvaluator.normalize(choice) == AnswerEvaluator.normalize(fb!.selectedText)

        let bg: Color
        let border: Color
        let fg: Color

        if fb == nil {
            bg = AppTheme.nestedBg
            border = AppTheme.inputBorder
            fg = AppTheme.textPrimary
        } else if isCorrectChoice {
            bg = DomainPalette.emerald.softBg
            border = DomainPalette.emerald.solid
            fg = DomainPalette.emerald.text
        } else if isChosen {
            bg = DomainPalette.rose.softBg
            border = DomainPalette.rose.solid
            fg = DomainPalette.rose.text
        } else {
            bg = AppTheme.nestedBg
            border = AppTheme.border
            fg = AppTheme.textSubtle
        }

        return Button {
            guard flashFeedback == nil else { return }
            submitAnswer(choice, for: q)
        } label: {
            Text(choice)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(fg)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(bg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .stroke(border, lineWidth: (isCorrectChoice || isChosen) && fb != nil ? 2 : 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(fb != nil)
    }

    // MARK: - 3. End-of-Round Summary

    private var finishedView: some View {
        let accuracy = answeredCount > 0 ? (Double(correctCount) / Double(answeredCount) * 100.0) : 0.0
        let scorePalette = DomainPalette.forScore(accuracy)

        return VStack(spacing: 14) {
            VStack(spacing: 14) {
                if isNewHighScore {
                    HStack(spacing: 6) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("NEW HIGH SCORE!")
                            .font(.system(size: 11.5, weight: .heavy))
                    }
                    .foregroundStyle(DomainPalette.amber.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(DomainPalette.amber.softBg))
                    .overlay(Capsule().stroke(DomainPalette.amber.border, lineWidth: 1))
                }

                CircularScoreGauge(
                    percent: accuracy,
                    size: 92,
                    lineWidth: 8,
                    subtitle: "ACCURACY"
                )

                VStack(spacing: 4) {
                    Text("\(score) Points")
                        .font(AppTheme.FontStyle.hero)
                        .foregroundStyle(AppTheme.textPrimary)
                        .monospacedDigit()
                    Text("High Score: \(ConjugationDrillStorage.highScore) · Best Combo: \(ConjugationDrillStorage.bestCombo)×")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }

                HStack(spacing: 10) {
                    recordPill(icon: "checkmark.circle.fill", label: "CORRECT", value: "\(correctCount)/\(answeredCount)", palette: scorePalette)
                    recordPill(icon: "flame.fill", label: "MAX COMBO", value: "\(bestRoundCombo)×", palette: .orange)
                    recordPill(icon: "bolt.fill", label: "PACE", value: "\(answeredCount)/min", palette: .indigo)
                }

                HStack(spacing: 10) {
                    OutlineButton(title: "Settings", icon: "slider.horizontal.3", fullWidth: true) {
                        withAnimation(AppTheme.Motion.spring) {
                            phase = .setup
                        }
                    }
                    PrimaryCTAButton(title: "Play Again", icon: "arrow.counterclockwise", tint: DomainPalette.indigo.solid) {
                        startRound()
                    }
                }
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )

            // Missed Forms Micro-Review
            if !missedEntries.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("REVIEW MISSED FORMS (\(missedEntries.count))", systemImage: "exclamationmark.triangle.fill")
                            .font(AppTheme.FontStyle.microHeader)
                            .foregroundStyle(DomainPalette.rose.text)
                        Spacer()
                    }

                    ForEach(missedEntries) { entry in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(entry.question.verbInfinitive)
                                        .font(AppTheme.FontStyle.sectionTitle)
                                        .foregroundStyle(AppTheme.textPrimary)
                                    Text("· \(entry.question.tense.labelFr) · \(entry.question.pronounLabel)")
                                        .font(AppTheme.FontStyle.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                HStack(spacing: 6) {
                                    Text(entry.userAnswer)
                                        .font(.system(size: 13, weight: .semibold))
                                        .strikethrough(true, color: DomainPalette.rose.solid)
                                        .foregroundStyle(DomainPalette.rose.text)
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(AppTheme.textSubtle)
                                    Text(entry.question.spokenFrench)
                                        .font(.system(size: 13.5, weight: .bold))
                                        .foregroundStyle(DomainPalette.emerald.text)
                                }
                            }
                            Spacer()
                            IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 30) {
                                speech.speakFrench(entry.question.spokenFrench, slow: settings.slowSpeechDefault)
                            }
                        }
                        .padding(10)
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
                        .stroke(DomainPalette.rose.border, lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Game Loop & Scoring

    private func startRound() {
        stopAllTasks()
        speech.stop()

        let pool = ConjugationDrillEngine.buildQuestionPool(
            verbs: verbs,
            tense: selectedTense,
            scope: verbScope
        ).shuffled()
        guard !pool.isEmpty else { return }

        questionPool = pool
        poolCursor = 0
        currentQuestion = pool[0]
        typedAnswer = ""
        flashFeedback = nil

        remainingSeconds = roundDuration
        score = 0
        combo = 0
        bestRoundCombo = 0
        answeredCount = 0
        correctCount = 0
        missedEntries = []
        isNewHighScore = false

        withAnimation(AppTheme.Motion.spring) {
            phase = .playing
        }

        timerTask = Task { @MainActor in
            let start = Date()
            while !Task.isCancelled && phase == .playing {
                let elapsed = Date().timeIntervalSince(start)
                let left = max(0, roundDuration - elapsed)
                remainingSeconds = left
                if left <= 0 {
                    finishRound()
                    break
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func submitAnswer(_ rawAnswer: String, for question: ConjugationDrillQuestion) {
        let eval = ConjugationDrillEngine.evaluate(userAnswer: rawAnswer, question: question)
        let outcome = ConjugationDrillEngine.score(
            status: eval.status,
            currentCombo: combo,
            inputMode: inputMode
        )

        answeredCount += 1
        score += outcome.pointsAwarded
        combo = outcome.newCombo
        bestRoundCombo = max(bestRoundCombo, combo)

        if eval.status != .incorrect {
            correctCount += 1
        } else {
            missedEntries.append(MissedEntry(question: question, userAnswer: rawAnswer))
        }

        withAnimation(AppTheme.Motion.quick) {
            flashFeedback = FlashFeedback(
                status: eval.status,
                selectedText: rawAnswer,
                pointsAwarded: outcome.pointsAwarded,
                multiplierLabel: outcome.multiplierLabel,
                expectedForm: question.expectedForm
            )
        }

        let delayMs: Int = (eval.status == .correct) ? 380 : 900
        advanceTask?.cancel()
        advanceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, phase == .playing else { return }
            loadNextQuestion()
        }
    }

    private func loadNextQuestion() {
        poolCursor += 1
        if poolCursor >= questionPool.count {
            questionPool = ConjugationDrillEngine.buildQuestionPool(
                verbs: verbs,
                tense: selectedTense,
                scope: verbScope
            ).shuffled()
            poolCursor = 0
        }
        withAnimation(AppTheme.Motion.quick) {
            currentQuestion = questionPool.isEmpty ? nil : questionPool[poolCursor]
            typedAnswer = ""
            flashFeedback = nil
        }
    }

    private func finishRound() {
        stopAllTasks()
        let prevHigh = ConjugationDrillStorage.highScore
        if score > prevHigh {
            UserDefaults.standard.set(score, forKey: ConjugationDrillStorage.highScoreKey)
            isNewHighScore = score > 0
        }
        if bestRoundCombo > ConjugationDrillStorage.bestCombo {
            UserDefaults.standard.set(bestRoundCombo, forKey: ConjugationDrillStorage.bestComboKey)
        }
        UserDefaults.standard.set(ConjugationDrillStorage.sessionsCount + 1, forKey: ConjugationDrillStorage.sessionsCountKey)

        withAnimation(AppTheme.Motion.spring) {
            phase = .finished
        }
    }

    private func stopAllTasks() {
        timerTask?.cancel()
        timerTask = nil
        advanceTask?.cancel()
        advanceTask = nil
    }
}
