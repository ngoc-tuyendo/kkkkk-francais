import SwiftUI
import GrammaireCore

// MARK: - 1. Quick Quiz Mode (Meaning 4-Choice + Gender le/la/l' + Listen & Pick)

struct VocabQuickQuizView: View {
    let words: [SavedVocabWord]

    @Environment(\.dismiss) private var dismiss
    @Environment(VocabularyStore.self) private var vocab
    @Environment(DictionaryService.self) private var dictionary
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    private enum QuestionKind {
        case meaningChoice(options: [String], correct: String)
        case genderArticle(article: String)
        case listenAndPick(options: [SavedVocabWord])
    }

    private struct QuizQuestion: Identifiable {
        let id: String
        let word: SavedVocabWord
        let kind: QuestionKind
    }

    @State private var questions: [QuizQuestion] = []
    @State private var index: Int = 0
    @State private var selectedOption: String?
    @State private var isCorrectChoice: Bool?
    @State private var firstTryCount: Int = 0
    @State private var hasAttemptedCurrent: Bool = false
    @State private var isFinished: Bool = false

    private var currentQuestion: QuizQuestion? {
        guard index >= 0 && index < questions.count else { return nil }
        return questions[index]
    }

    var body: some View {
        VStack(spacing: 0) {
            SubPageHeaderBar(
                title: "Quick Quiz",
                subtitle: isFinished ? "Summary" : "\(min(index + 1, max(1, questions.count))) / \(questions.count)",
                onBack: {
                    speech.stop()
                    dismiss()
                }
            ) {
                EmptyView()
            }

            if isFinished {
                quizSummaryView
            } else if let q = currentQuestion {
                ResettableScrollView(trigger: index) {
                    VStack(spacing: 14) {
                        FlatProgressBar(
                            value: Double(index + (selectedOption != nil ? 1 : 0)) / Double(max(1, questions.count)),
                            color: AppTheme.accent,
                            height: 6
                        )

                        questionCard(q)

                        if let isCorrectChoice {
                            quizFeedbackCard(question: q, isCorrect: isCorrectChoice)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
                .background(Color.clear)
            } else {
                EmptyDashedState(icon: "bolt.fill", title: "No words to quiz", ctaTitle: "Close", onCTA: { dismiss() })
                    .padding(20)
            }
        }
        .background(AppBackgroundView())
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            speech.stop()
            dismiss()
        }
        .onAppear {
            if questions.isEmpty {
                buildQuestions()
                autoPlayAudioIfListeningQuestion()
            }
        }
        .onDisappear {
            speech.stop()
        }
    }

    private func buildQuestions() {
        let pool = Array(words.shuffled().prefix(10))
        var built: [QuizQuestion] = []

        for (idx, word) in pool.enumerated() {
            // Rotate cleanly between Meaning Choice, Gender Sniper (for nouns with article), and Listen & Pick
            let wantsGender = (idx % 3 == 1) && word.isNounWithArticle
            let wantsListen = (idx % 3 == 2) && pool.count >= 2

            if wantsGender, let art = word.normalizedArticle {
                built.append(QuizQuestion(id: "\(word.id)_g_\(idx)", word: word, kind: .genderArticle(article: art)))
            } else if wantsListen {
                var opts: [SavedVocabWord] = [word]
                for other in vocab.words.shuffled() where other.id != word.id && opts.count < 4 {
                    opts.append(other)
                }
                if opts.count < 4 {
                    let extras = dictionary.fallbackQuizDistractors(excludingHeadword: word.headword, limit: 6)
                    for e in extras where opts.count < 4 {
                        if !opts.contains(where: { DictionaryMatcher.normalize($0.headword) == DictionaryMatcher.normalize(e.headword) }) {
                            opts.append(
                                SavedVocabWord(
                                    id: SavedVocabWord.canonicalId(for: e),
                                    headword: e.headword,
                                    article: e.article,
                                    gender: e.gender,
                                    partOfSpeech: e.partOfSpeech,
                                    ipa: e.ipa,
                                    meaningVi: e.meaningVi,
                                    formsNote: e.formsNote,
                                    exampleFr: e.exampleFr,
                                    exampleVi: e.exampleVi,
                                    source: "offline",
                                    contextUnitCode: nil,
                                    lookupCount: 0,
                                    firstLookedUpAt: Date(),
                                    lastLookedUpAt: Date(),
                                    isPinned: false,
                                    isManuallyMastered: false,
                                    easeFactor: 2.5,
                                    intervalDays: 0,
                                    repetitions: 0,
                                    lapses: 0,
                                    nextReviewDate: Date(),
                                    lastReviewedAt: nil
                                )
                            )
                        }
                    }
                }
                built.append(QuizQuestion(id: "\(word.id)_l_\(idx)", word: word, kind: .listenAndPick(options: opts.shuffled())))
            } else {
                var meanings: [String] = [word.meaningVi]
                for other in vocab.words.shuffled() where other.id != word.id && meanings.count < 4 {
                    if !meanings.contains(other.meaningVi) {
                        meanings.append(other.meaningVi)
                    }
                }
                if meanings.count < 4 {
                    let extras = dictionary.fallbackQuizDistractors(excludingHeadword: word.headword, limit: 6)
                    for e in extras where meanings.count < 4 {
                        if !meanings.contains(e.meaningVi) {
                            meanings.append(e.meaningVi)
                        }
                    }
                }
                built.append(
                    QuizQuestion(
                        id: "\(word.id)_m_\(idx)",
                        word: word,
                        kind: .meaningChoice(options: meanings.shuffled(), correct: word.meaningVi)
                    )
                )
            }
        }
        questions = built
    }

    @ViewBuilder
    private func questionCard(_ q: QuizQuestion) -> some View {
        let palette = q.word.genderPalette

        VStack(spacing: 14) {
            switch q.kind {
            case .meaningChoice(let options, let correct):
                HStack {
                    Text("MEANING")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(palette.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.softBg))
                    Spacer()
                    IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 32) {
                        speech.speakFrench(q.word.displayFrench, slow: settings.slowSpeechDefault)
                    }
                }

                VStack(spacing: 4) {
                    Text(q.word.displayFrench)
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(AppTheme.textPrimary)
                        .multilineTextAlignment(.center)
                    if let ipa = q.word.ipa, !ipa.isEmpty {
                        Text(ipa)
                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }
                .padding(.vertical, 8)

                VStack(spacing: 8) {
                    ForEach(options, id: \.self) { opt in
                        quizOptionButton(label: opt, value: opt, correctValue: correct)
                    }
                }

            case .genderArticle(let correctArt):
                HStack {
                    Text("GENDER · LE / LA / L'")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(DomainPalette.violet.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(DomainPalette.violet.softBg))
                    Spacer()
                    IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 32) {
                        speech.speakFrench(q.word.headword, slow: settings.slowSpeechDefault)
                    }
                }

                VStack(spacing: 6) {
                    Text("___  \(q.word.headword)")
                        .font(.system(size: 23, weight: .heavy))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text(q.word.meaningVi)
                        .font(AppTheme.FontStyle.body)
                        .foregroundStyle(AppTheme.textMuted)
                }
                .padding(.vertical, 8)

                HStack(spacing: 8) {
                    ForEach(["le", "la", "l'", "les"], id: \.self) { art in
                        quizOptionButton(label: art, value: art, correctValue: correctArt, centered: true)
                    }
                }

            case .listenAndPick(let options):
                HStack {
                    Text("LISTEN & PICK")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(DomainPalette.teal.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(DomainPalette.teal.softBg))
                    Spacer()
                }

                HStack(spacing: 10) {
                    PrimaryCTAButton(title: "Listen", icon: "speaker.wave.2.fill", compact: true) {
                        speech.speakFrench(q.word.displayFrench, slow: false)
                    }
                    OutlineButton(title: "0.75×", icon: "tortoise.fill", compact: true) {
                        speech.speakFrench(q.word.displayFrench, slow: true)
                    }
                }
                .padding(.vertical, 4)

                VStack(spacing: 8) {
                    ForEach(options) { opt in
                        quizOptionButton(
                            label: "\(opt.displayFrench) — \(opt.meaningVi)",
                            value: opt.id,
                            correctValue: q.word.id
                        )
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
    }

    private func quizOptionButton(
        label: String,
        value: String,
        correctValue: String,
        centered: Bool = false
    ) -> some View {
        let revealed = (selectedOption != nil)
        let isCorrectOpt = (value == correctValue)
        let isPicked = (value == selectedOption)

        let bg: Color = {
            guard revealed else { return AppTheme.nestedBg }
            if isCorrectOpt { return DomainPalette.emerald.softBg }
            if isPicked { return DomainPalette.rose.softBg }
            return AppTheme.subtleBg
        }()
        let fg: Color = {
            guard revealed else { return AppTheme.textPrimary }
            if isCorrectOpt { return DomainPalette.emerald.text }
            if isPicked { return DomainPalette.rose.text }
            return AppTheme.textSubtle
        }()
        let border: Color = {
            guard revealed else { return AppTheme.inputBorder }
            if isCorrectOpt { return DomainPalette.emerald.solid }
            if isPicked { return DomainPalette.rose.solid }
            return AppTheme.border
        }()

        return Button {
            guard selectedOption == nil, let q = currentQuestion else { return }
            let ok = (value == correctValue)
            selectedOption = value
            withAnimation(AppTheme.Motion.spring) {
                isCorrectChoice = ok
            }
            if !hasAttemptedCurrent {
                hasAttemptedCurrent = true
                if ok {
                    firstTryCount += 1
                    vocab.applyReview(wordId: q.word.id, quality: .good)
                } else {
                    vocab.applyReview(wordId: q.word.id, quality: .again)
                }
            }
            speech.speakFrench(q.word.displayFrench, slow: settings.slowSpeechDefault)
        } label: {
            Text(label)
                .font(.system(size: centered ? 16 : 14, weight: .bold))
                .foregroundStyle(fg)
                .multilineTextAlignment(centered ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(bg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .stroke(border, lineWidth: revealed && (isCorrectOpt || isPicked) ? 1.5 : 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func quizFeedbackCard(question: QuizQuestion, isCorrect: Bool) -> some View {
        let palette: DomainPalette = isCorrect ? .emerald : .rose

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.solid)
                Text(isCorrect ? "Correct" : "Incorrect")
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(palette.text)
                Spacer()
                IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 30) {
                    speech.speakFrench(question.word.displayFrench, slow: settings.slowSpeechDefault)
                }
            }

            Text("\(question.word.displayFrench) — \(question.word.meaningVi)")
                .font(AppTheme.FontStyle.bodyMedium)
                .foregroundStyle(AppTheme.textPrimary)

            if let exFr = question.word.exampleFr, !exFr.isEmpty {
                Text(exFr)
                    .font(AppTheme.FontStyle.caption.italic())
                    .foregroundStyle(AppTheme.textMuted)
            }

            if !isCorrect {
                HStack(spacing: 10) {
                    OutlineButton(title: "Retry", icon: "arrow.counterclockwise", fullWidth: true) {
                        withAnimation(AppTheme.Motion.quick) {
                            selectedOption = nil
                            isCorrectChoice = nil
                        }
                    }
                    PrimaryCTAButton(
                        title: index + 1 < questions.count ? "Next" : "Results",
                        icon: "arrow.right",
                        tint: palette.solid,
                        action: advanceQuiz
                    )
                }
            } else {
                PrimaryCTAButton(
                    title: index + 1 < questions.count ? "Next" : "Results",
                    icon: "arrow.right",
                    tint: palette.solid,
                    action: advanceQuiz
                )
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
    }

    private func advanceQuiz() {
        speech.stop()
        if index + 1 < questions.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                selectedOption = nil
                isCorrectChoice = nil
                hasAttemptedCurrent = false
            }
            autoPlayAudioIfListeningQuestion()
        } else {
            withAnimation(AppTheme.Motion.spring) {
                isFinished = true
            }
        }
    }

    private func autoPlayAudioIfListeningQuestion() {
        guard let q = currentQuestion, case .listenAndPick = q.kind else { return }
        speech.speakFrench(q.word.displayFrench, slow: settings.slowSpeechDefault)
    }

    private var quizSummaryView: some View {
        let total = max(1, questions.count)
        let pct = (Double(firstTryCount) / Double(total)) * 100.0

        return ResettableScrollView(trigger: isFinished) {
            VStack(spacing: 16) {
                VStack(spacing: 14) {
                    CircularScoreGauge(percent: pct, size: 92, lineWidth: 8, subtitle: "VOCAB")
                    Text("Quiz Complete")
                        .font(AppTheme.FontStyle.hero)
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("\(firstTryCount) / \(questions.count) correct on first try · SM-2 updated")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .fill(AppTheme.cardBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                HStack(spacing: 10) {
                    OutlineButton(title: "Play Again", icon: "arrow.counterclockwise", fullWidth: true) {
                        index = 0
                        selectedOption = nil
                        isCorrectChoice = nil
                        firstTryCount = 0
                        hasAttemptedCurrent = false
                        isFinished = false
                        buildQuestions()
                        autoPlayAudioIfListeningQuestion()
                    }
                    PrimaryCTAButton(title: "Done", icon: "checkmark") {
                        dismiss()
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.clear)
    }
}

// MARK: - 2. Active Recall & Typing Mode (3 Directions + Accent Grading + SM-2)

struct VocabActiveRecallView: View {
    let words: [SavedVocabWord]

    @Environment(\.dismiss) private var dismiss
    @Environment(VocabularyStore.self) private var vocab
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings
    @Environment(ToastCenter.self) private var toast

    private enum RecallDirection: String, CaseIterable, Identifiable, Hashable {
        case frToVi
        case viToFr
        case listenType

        var id: String { rawValue }

        var label: String {
            switch self {
            case .frToVi: return "Fr → Vi"
            case .viToFr: return "Vi → Fr"
            case .listenType: return "Listen → Type"
            }
        }
    }

    @State private var direction: RecallDirection = .viToFr
    @State private var queue: [SavedVocabWord] = []
    @State private var index: Int = 0
    @State private var typedAnswer: String = ""
    @State private var showAnswer: Bool = false
    @State private var typingResult: EvaluationResult?
    @State private var reviewedCount: Int = 0

    private var currentWord: SavedVocabWord? {
        guard index >= 0 && index < queue.count else { return nil }
        let id = queue[index].id
        return vocab.words.first(where: { $0.id == id }) ?? queue[index]
    }

    var body: some View {
        VStack(spacing: 0) {
            SubPageHeaderBar(
                title: "Recall & Type",
                subtitle: queue.isEmpty ? "Done" : "\(min(index + 1, queue.count)) / \(queue.count)",
                onBack: {
                    speech.stop()
                    dismiss()
                }
            ) {
                EmptyView()
            }

            if let word = currentWord {
                ResettableScrollView(trigger: "\(index)|\(direction.rawValue)") {
                    VStack(spacing: 12) {
                        SegmentedPillControl(
                            selection: $direction,
                            options: RecallDirection.allCases.map {
                                SegmentedPillOption(value: $0, title: $0.label)
                            }
                        )

                        recallCard(word)

                        if showAnswer {
                            vocabRatingBar(word)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
                .background(Color.clear)
            } else {
                ResettableScrollView(trigger: reviewedCount) {
                    VStack(spacing: 16) {
                        EmptyDashedState(
                            icon: "sparkles",
                            title: "Session Complete!",
                            subtitle: "Reviewed \(reviewedCount) vocabulary words.",
                            ctaTitle: "Done",
                            onCTA: { dismiss() }
                        )
                    }
                    .padding(20)
                }
                .background(Color.clear)
            }
        }
        .background(AppBackgroundView())
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            speech.stop()
            dismiss()
        }
        .onAppear {
            if queue.isEmpty {
                queue = words
                autoPlayIfListenMode()
            }
        }
        .onChange(of: direction) { _, _ in
            typedAnswer = ""
            showAnswer = false
            typingResult = nil
            autoPlayIfListenMode()
        }
        .onDisappear {
            speech.stop()
        }
    }

    private func recallCard(_ word: SavedVocabWord) -> some View {
        let palette = word.genderPalette

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text(word.partOfSpeech.uppercased())
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.softBg))

                if let code = word.contextUnitCode {
                    Text(code)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DomainPalette.blue.text)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(DomainPalette.blue.softBg))
                }

                Spacer()

                IconActionButton(
                    systemName: "checkmark.circle",
                    label: "Mark Mastered",
                    isActive: word.masteryStage == .mastered,
                    size: 28
                ) {
                    vocab.toggleMastered(wordId: word.id)
                    toast.show("Marked « \(word.displayFrench) » mastered")
                    advanceRecall()
                }

                IconActionButton(
                    systemName: "trash",
                    label: "Delete word",
                    isDestructive: true,
                    size: 28
                ) {
                    if let removed = vocab.removeWord(wordId: word.id) {
                        toast.show("Removed « \(removed.displayFrench) »", undoLabel: "Undo") {
                            vocab.restoreWord(removed)
                        }
                    }
                    advanceRecall()
                }
            }

            // Prompt Area by Direction
            switch direction {
            case .frToVi:
                VStack(spacing: 8) {
                    Text(word.displayFrench)
                        .font(.system(size: 24, weight: .heavy))
                        .foregroundStyle(AppTheme.textPrimary)
                        .multilineTextAlignment(.center)
                    if let ipa = word.ipa, !ipa.isEmpty {
                        Text(ipa)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    OutlineButton(title: "Listen", icon: "speaker.wave.2", compact: true) {
                        speech.speakFrench(word.displayFrench, slow: settings.slowSpeechDefault)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)

                if !showAnswer {
                    PrimaryCTAButton(title: "Show Meaning", icon: "eye") {
                        withAnimation(AppTheme.Motion.spring) {
                            showAnswer = true
                        }
                    }
                }

            case .viToFr, .listenType:
                VStack(spacing: 10) {
                    if direction == .viToFr {
                        Text(word.meaningVi)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(AppTheme.textPrimary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    } else {
                        HStack(spacing: 8) {
                            PrimaryCTAButton(title: "Listen", icon: "speaker.wave.2.fill", compact: true) {
                                speech.speakFrench(word.displayFrench, slow: false)
                            }
                            OutlineButton(title: "0.75×", icon: "tortoise.fill", compact: true) {
                                speech.speakFrench(word.displayFrench, slow: true)
                            }
                        }
                    }

                    TextField(
                        word.isNounWithArticle ? "Gõ kèm mạo từ (VD: le / la ...)" : "Gõ tiếng Pháp...",
                        text: $typedAnswer
                    )
                    .font(AppTheme.FontStyle.bodyMedium)
                    .foregroundStyle(AppTheme.textPrimary)
                    .disableAutocapitalization()
                    .autocorrectionDisabled()
                    .textFieldStyle(.plain)
                    .onSubmit {
                        if !showAnswer && !typedAnswer.trimmingCharacters(in: .whitespaces).isEmpty {
                            checkTypedAnswer(word)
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
                            .stroke(!showAnswer ? AppTheme.selectedBorder : AppTheme.inputBorder, lineWidth: 1.2)
                    )
                    .disabled(showAnswer)

                    if !showAnswer {
                        FrenchAccentBar { ch in
                            typedAnswer += ch
                        }

                        HStack(spacing: 8) {
                            OutlineButton(title: "Show Answer", icon: "eye", compact: true, fullWidth: true) {
                                withAnimation(AppTheme.Motion.spring) {
                                    showAnswer = true
                                }
                                speech.speakFrench(word.displayFrench, slow: settings.slowSpeechDefault)
                            }
                            PrimaryCTAButton(
                                title: "Check",
                                icon: "checkmark",
                                isDisabled: typedAnswer.trimmingCharacters(in: .whitespaces).isEmpty,
                                compact: true
                            ) {
                                checkTypedAnswer(word)
                            }
                        }
                    }
                }
            }

            // Revealed Answer Details
            if showAnswer {
                Rectangle().fill(AppTheme.divider).frame(height: 1)

                VStack(alignment: .leading, spacing: 8) {
                    if let res = typingResult {
                        let p: DomainPalette = res.status == .correct ? .emerald : (res.status == .accentWarning ? .amber : .rose)
                        let lbl = res.status == .correct ? "Correct" : (res.status == .accentWarning ? "Check Accents" : "Incorrect")
                        HStack(spacing: 8) {
                            Text(lbl)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(p.text)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(p.softBg))
                            if res.status != .correct {
                                Button("Retry") {
                                    withAnimation(AppTheme.Motion.quick) {
                                        if res.status == .incorrect { typedAnswer = "" }
                                        typingResult = nil
                                        showAnswer = false
                                    }
                                }
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(AppTheme.accent)
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(word.displayFrench)
                            .font(.system(size: 19, weight: .heavy))
                            .foregroundStyle(AppTheme.success)
                        if let ipa = word.ipa, !ipa.isEmpty {
                            Text(ipa)
                                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Spacer()
                        IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 30) {
                            speech.speakFrench(word.displayFrench, slow: settings.slowSpeechDefault)
                        }
                    }

                    Text(word.meaningVi)
                        .font(AppTheme.FontStyle.bodyMedium)
                        .foregroundStyle(AppTheme.textPrimary)

                    if let forms = word.formsNote, !forms.isEmpty {
                        Text(forms)
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(DomainPalette.amber.text)
                    }

                    if let exFr = word.exampleFr, !exFr.isEmpty {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                SelectableFrenchText(text: exFr, fontSize: 12.5, weight: .semibold, color: AppTheme.textPrimary)
                                if let exVi = word.exampleVi, !exVi.isEmpty {
                                    Text(exVi)
                                        .font(AppTheme.FontStyle.micro)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                            Spacer()
                            IconActionButton(systemName: "play.fill", label: "Listen example", size: 28) {
                                speech.speakFrench(exFr, slow: settings.slowSpeechDefault)
                            }
                        }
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
    }

    private func checkTypedAnswer(_ word: SavedVocabWord) {
        var accepted = [word.displayFrench]
        if word.headword.lowercased() != word.displayFrench.lowercased() {
            accepted.append(word.headword)
        }
        let res = AnswerEvaluator.evaluateBlank(
            userInput: typedAnswer,
            acceptedAnswers: accepted,
            explanationVi: word.meaningVi
        )
        withAnimation(AppTheme.Motion.spring) {
            typingResult = res
            showAnswer = true
        }
        speech.speakFrench(word.displayFrench, slow: settings.slowSpeechDefault)
    }

    private func vocabRatingBar(_ word: SavedVocabWord) -> some View {
        let state = word.srsState
        let againD = SRSEngine.nextState(from: state, quality: .again).intervalDays
        let hardD = SRSEngine.nextState(from: state, quality: .hard).intervalDays
        let goodD = SRSEngine.nextState(from: state, quality: .good).intervalDays

        let suggested: SRSReviewQuality? = {
            guard let status = typingResult?.status else { return nil }
            switch status {
            case .correct: return .good
            case .accentWarning: return .hard
            case .incorrect: return .again
            }
        }()

        return VStack(spacing: 8) {
            Text("HOW WELL DID YOU RECALL?")
                .font(AppTheme.FontStyle.microHeader)
                .foregroundStyle(AppTheme.textMuted)

            HStack(spacing: 8) {
                ratingBtn(title: "Again", days: againD, palette: .rose, suggested: suggested == .again) {
                    vocab.applyReview(wordId: word.id, quality: .again)
                    advanceRecall()
                }
                ratingBtn(title: "Hard", days: hardD, palette: .amber, suggested: suggested == .hard) {
                    vocab.applyReview(wordId: word.id, quality: .hard)
                    advanceRecall()
                }
                ratingBtn(title: "Good", days: goodD, palette: .emerald, suggested: suggested == .good) {
                    vocab.applyReview(wordId: word.id, quality: .good)
                    advanceRecall()
                }
            }
        }
    }

    private func ratingBtn(
        title: String,
        days: Int,
        palette: DomainPalette,
        suggested: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(AppTheme.FontStyle.control)
                Text(days == 1 ? "1 day" : "\(days) days")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .opacity(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(suggested ? palette.solid : palette.softBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(suggested ? palette.solid : palette.border, lineWidth: suggested ? 1.5 : 1)
            )
            .foregroundStyle(suggested ? Color.white : palette.text)
        }
        .buttonStyle(.plain)
    }

    private func advanceRecall() {
        speech.stop()
        reviewedCount += 1
        withAnimation(AppTheme.Motion.quick) {
            index += 1
            typedAnswer = ""
            showAnswer = false
            typingResult = nil
        }
        autoPlayIfListenMode()
    }

    private func autoPlayIfListenMode() {
        guard direction == .listenType, let word = currentWord else { return }
        speech.speakFrench(word.displayFrench, slow: settings.slowSpeechDefault)
    }
}

// MARK: - 3. Hands-Free Vocab Audio Loop (Commute Mode using Gemini TTS Cache / Apple)

struct VocabAudioLoopView: View {
    let words: [SavedVocabWord]

    @Environment(\.dismiss) private var dismiss
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var currentIndex: Int = 0
    @State private var isPlaying: Bool = false
    @State private var loopMode: DeckLoopMode = .loopDeck
    @State private var repeatCount: CardRepeatCount = .x2
    @State private var pauseGap: AudioPauseGap = .medium
    @State private var includeExample: Bool = true
    @State private var slowMode: Bool = false
    @State private var hideMeaning: Bool = false
    @State private var currentRep: Int = 1
    @State private var phaseLabel: String = ""
    @State private var loopTask: Task<Void, Never>?

    private var currentWord: SavedVocabWord? {
        guard currentIndex >= 0 && currentIndex < words.count else { return nil }
        return words[currentIndex]
    }

    var body: some View {
        VStack(spacing: 0) {
            SubPageHeaderBar(
                title: "Vocab Audio Loop",
                subtitle: words.isEmpty ? "0 words" : "\(currentIndex + 1) / \(words.count)",
                onBack: {
                    stopLoop()
                    dismiss()
                }
            ) {
                EmptyView()
            }

            if let word = currentWord {
                // Pinned Focus Card
                VStack(spacing: 10) {
                    focusVocabCard(word)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(AppTheme.barBg.opacity(0.65))

                Rectangle().fill(AppTheme.border).frame(height: 1)

                // Scrollable Word Queue Below
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(Array(words.enumerated()), id: \.element.id) { idx, item in
                            let isCurrent = idx == currentIndex
                            let pal = item.genderPalette
                            Button {
                                jumpTo(index: idx, startPlaying: true)
                            } label: {
                                HStack(spacing: 10) {
                                    Text(String(format: "%02d", idx + 1))
                                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                                        .foregroundStyle(isCurrent ? .white : pal.text)
                                        .frame(width: 26, height: 26)
                                        .background(
                                            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                                .fill(isCurrent ? pal.solid : pal.softBg)
                                        )

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.displayFrench)
                                            .font(isCurrent ? AppTheme.FontStyle.sectionTitle : AppTheme.FontStyle.bodyMedium)
                                            .foregroundStyle(AppTheme.textPrimary)
                                            .lineLimit(1)
                                        Text(item.meaningVi)
                                            .font(AppTheme.FontStyle.micro)
                                            .foregroundStyle(AppTheme.textMuted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if isCurrent && isPlaying {
                                        Image(systemName: "waveform")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(pal.solid)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .fill(isCurrent ? pal.softBg.opacity(0.7) : AppTheme.cardBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .stroke(isCurrent ? pal.border : AppTheme.border, lineWidth: isCurrent ? 1.4 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
                .background(Color.clear)
            } else {
                EmptyDashedState(icon: "headphones", title: "No saved words", ctaTitle: "Close", onCTA: { dismiss() })
                    .padding(20)
            }
        }
        .background(AppBackgroundView())
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            stopLoop()
            dismiss()
        }
        .onDisappear {
            stopLoop()
        }
    }

    private func focusVocabCard(_ word: SavedVocabWord) -> some View {
        let palette = word.genderPalette

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(word.partOfSpeech.uppercased())
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.softBg))

                if let ipa = word.ipa, !ipa.isEmpty {
                    Text(ipa)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(AppTheme.textMuted)
                }

                Spacer()

                if !phaseLabel.isEmpty && isPlaying {
                    Text(phaseLabel)
                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(palette.text)
                }
            }

            // Main Word Surface (tap to hide/reveal meaning)
            VStack(alignment: .leading, spacing: 6) {
                Text(word.displayFrench)
                    .font(.system(size: 21, weight: .heavy))
                    .foregroundStyle(AppTheme.textPrimary)

                if hideMeaning {
                    Text("Tap to reveal meaning")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textSubtle)
                } else {
                    Text(word.meaningVi)
                        .font(AppTheme.FontStyle.bodyMedium)
                        .foregroundStyle(AppTheme.textBody)
                    if includeExample, let ex = word.exampleFr, !ex.isEmpty {
                        Text(ex)
                            .font(AppTheme.FontStyle.caption.italic())
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(2)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(isPlaying ? palette.softBg.opacity(0.6) : AppTheme.nestedBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(isPlaying ? palette.border : AppTheme.border, lineWidth: isPlaying ? 1.5 : 1)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(AppTheme.Motion.quick) {
                    hideMeaning.toggle()
                }
            }

            // Transport Controls
            HStack(spacing: 12) {
                IconActionButton(
                    systemName: loopMode.icon,
                    label: loopMode.shortLabel,
                    isActive: loopMode != .playOnce,
                    size: 34
                ) {
                    loopMode = loopMode.next
                }

                Spacer()

                IconActionButton(systemName: "backward.end.fill", label: "Previous", size: 34) {
                    let prev = currentIndex > 0 ? currentIndex - 1 : max(0, words.count - 1)
                    jumpTo(index: prev, startPlaying: isPlaying)
                }

                Button {
                    if isPlaying {
                        stopLoop()
                    } else {
                        startLoop()
                    }
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: isPlaying ? 0 : 1.5)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(isPlaying ? palette.solid : AppTheme.primaryCtaBg))
                }
                .buttonStyle(.plain)

                IconActionButton(systemName: "forward.end.fill", label: "Next", size: 34) {
                    let next = (currentIndex + 1) % max(1, words.count)
                    jumpTo(index: next, startPlaying: isPlaying)
                }

                Spacer()

                IconActionButton(systemName: "gobackward", label: "Replay", size: 34) {
                    jumpTo(index: currentIndex, startPlaying: true)
                }
            }

            // Commute Pills
            HStack(spacing: 6) {
                loopPill(icon: "arrow.clockwise", label: repeatCount.label, active: repeatCount != .x1) {
                    repeatCount = repeatCount.next
                }
                loopPill(icon: "timer", label: pauseGap.label, active: pauseGap != .none) {
                    pauseGap = pauseGap.next
                }
                loopPill(icon: "tortoise", label: slowMode ? "0.75×" : "1.0×", active: slowMode) {
                    slowMode.toggle()
                }
                loopPill(icon: "text.quote", label: "Ex", active: includeExample) {
                    includeExample.toggle()
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(isPlaying ? palette.border : AppTheme.border, lineWidth: isPlaying ? 1.5 : 1)
        )
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
    }

    private func loopPill(icon: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(label)
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
            }
            .foregroundStyle(active ? AppTheme.accent : AppTheme.textMuted)
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                    .fill(active ? AppTheme.selectedBg : AppTheme.subtleBg)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sequential Auto-Play Loop

    private func startLoop() {
        guard !words.isEmpty else { return }
        loopTask?.cancel()
        isPlaying = true
        loopTask = Task { @MainActor in
            while !Task.isCancelled && isPlaying {
                guard let word = currentWord else { break }

                for rep in 1...repeatCount.rawValue {
                    guard !Task.isCancelled && isPlaying else { return }
                    currentRep = rep
                    phaseLabel = repeatCount.rawValue > 1 ? "\(rep)/\(repeatCount.rawValue)×" : "Playing"
                    await speakAndWait(word.displayFrench, slow: slowMode)
                    guard !Task.isCancelled && isPlaying else { return }

                    if pauseGap.rawValue > 0 {
                        phaseLabel = "Pause \(pauseGap.label)"
                        try? await Task.sleep(for: .milliseconds(Int(pauseGap.rawValue * 1000)))
                    }
                }

                if includeExample, let ex = word.exampleFr, !ex.isEmpty {
                    guard !Task.isCancelled && isPlaying else { return }
                    phaseLabel = "Example"
                    await speakAndWait(ex, slow: slowMode)
                    guard !Task.isCancelled && isPlaying else { return }
                    if pauseGap.rawValue > 0 {
                        phaseLabel = "Pause \(pauseGap.label)"
                        try? await Task.sleep(for: .milliseconds(Int(pauseGap.rawValue * 1000)))
                    }
                }

                guard !Task.isCancelled && isPlaying else { return }
                switch loopMode {
                case .loopCard:
                    continue
                case .loopDeck:
                    currentIndex = (currentIndex + 1) % words.count
                case .playOnce:
                    if currentIndex + 1 < words.count {
                        currentIndex += 1
                    } else {
                        isPlaying = false
                        phaseLabel = ""
                        return
                    }
                }
            }
        }
    }

    private func speakAndWait(_ text: String, slow: Bool) async {
        speech.speakFrench(text, slow: slow)
        // Wait briefly for playback/fetch to begin, then wait until finished
        try? await Task.sleep(for: .milliseconds(120))
        while !Task.isCancelled && isPlaying && (speech.isSpeaking || speech.isFetchingGeminiTTS) {
            try? await Task.sleep(for: .milliseconds(90))
        }
    }

    private func jumpTo(index target: Int, startPlaying: Bool) {
        stopLoop()
        currentIndex = max(0, min(target, max(0, words.count - 1)))
        if startPlaying {
            startLoop()
        }
    }

    private func stopLoop() {
        loopTask?.cancel()
        loopTask = nil
        speech.stop()
        isPlaying = false
        phaseLabel = ""
    }
}
