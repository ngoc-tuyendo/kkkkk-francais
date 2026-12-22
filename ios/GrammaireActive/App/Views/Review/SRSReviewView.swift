import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct SRSReviewView: View {
    @Environment(CurriculumStore.self) private var store
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings
    @Environment(ToastCenter.self) private var toast

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var allCards: [SRSCardRecord] {
        modelContext.srsCards.sorted { $0.nextReviewDate < $1.nextReviewDate }
    }
    #else
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SRSCardRecord.nextReviewDate) private var allCards: [SRSCardRecord]
    #endif

    private struct ExercisePracticeTarget: Identifiable {
        let unit: GrammarUnit
        let exercise: Exercise
        var id: String { "\(unit.id)_\(exercise.id)" }
    }

    private enum ReviewItemKind {
        case inlineChoice(InlineChoicePayload.Item)
        case fillInBlank(FillInBlankPayload.Item)
        case wordOrder(WordOrderPayload.Item)
        case categorize(CategorizePayload.Item, [CategorizePayload.Category])
        case matchingPair(MatchingPairsPayload.Pair, [String])
        case crossword(CrosswordGridPayload)
        case dictionary
        case generic
    }

    private struct ResolvedReviewContext {
        let unit: GrammarUnit?
        let exercise: Exercise?
        let kind: ReviewItemKind
        let audioFile: String?
        let audioStartSec: Double?
        let audioEndSec: Double?
        let fullCorrectSentenceFr: String
    }

    @State private var selectedLevelFilter: String = "all"
    @State private var showAnswer: Bool = false
    @State private var inspectTheoryUnit: GrammarUnit?
    @State private var practiceTarget: ExercisePracticeTarget?

    // Interactive attempt state per card
    @State private var activeCardId: String?
    @State private var selectedChoice: String?
    @State private var blankInputs: [String] = []
    @State private var activeBlankIndex: Int = 0
    @State private var wordOrderIndices: [Int] = []
    @State private var attemptResult: EvaluationResult?

    private var dueCards: [SRSCardRecord] {
        let now = Date()
        return allCards.filter { card in
            guard card.nextReviewDate <= now else { return false }
            if selectedLevelFilter == "all" { return true }
            return card.levelId.lowercased() == selectedLevelFilter
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Review (SRS)")
                                .font(AppTheme.FontStyle.pageTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text("SM-2 spaced repetition")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Spacer()
                        Text("\(dueCards.count) due")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(dueCards.isEmpty ? DomainPalette.emerald.text : DomainPalette.rose.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(dueCards.isEmpty ? DomainPalette.emerald.softBg : DomainPalette.rose.softBg))
                    }

                    FilterPillStrip(
                        selection: $selectedLevelFilter,
                        items: [
                            FilterPillItem(value: "all", label: "All", count: countDue(for: nil)),
                            FilterPillItem(value: "a1", label: "A1", count: countDue(for: "a1")),
                            FilterPillItem(value: "a2", label: "A2", count: countDue(for: "a2")),
                            FilterPillItem(value: "b1", label: "B1", count: countDue(for: "b1")),
                            FilterPillItem(value: "b2", label: "B2", count: countDue(for: "b2"))
                        ]
                    )
                }
            }

            ResettableScrollView(trigger: "\(selectedLevelFilter)|\(dueCards.first?.itemId ?? "")") {
                Group {
                    if let card = dueCards.first {
                        reviewDeckView(card: card)
                    } else {
                        EmptyDashedState(
                            icon: "sparkles",
                            title: "No cards due!",
                            subtitle: "Missed or accent-warning answers are automatically scheduled here via SM-2.\nTracked cards: \(allCards.count)"
                        )
                    }
                }
                .padding(16)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Color.clear)
        }
        .onChange(of: dueCards.first?.itemId) { _, newId in
            if newId != activeCardId {
                resetInteractiveState(for: dueCards.first)
            }
        }
        .onAppear {
            if activeCardId != dueCards.first?.itemId {
                resetInteractiveState(for: dueCards.first)
            }
        }
        .sheet(item: $inspectTheoryUnit) { unit in
            UnitDetailView(unit: unit, onBack: { inspectTheoryUnit = nil })
                .edgeSwipeBack { inspectTheoryUnit = nil }
                #if os(macOS)
                .frame(minWidth: 420, idealWidth: 460, minHeight: 680, idealHeight: 760)
                #endif
        }
        .presentExercise(item: $practiceTarget) { target in
            ExerciseSessionView(unit: target.unit, exercise: target.exercise)
        }
    }

    private func countDue(for levelId: String?) -> Int {
        let now = Date()
        return allCards.filter { card in
            card.nextReviewDate <= now && (levelId == nil || card.levelId.lowercased() == levelId)
        }.count
    }

    // MARK: - Context Resolution (Links SRSCardRecord -> Live Unit & Exercise Item)

    private func resolveContext(for card: SRSCardRecord) -> ResolvedReviewContext {
        if card.exerciseId == "dictionary_quick" {
            return ResolvedReviewContext(
                unit: nil,
                exercise: nil,
                kind: .dictionary,
                audioFile: nil,
                audioStartSec: nil,
                audioEndSec: nil,
                fullCorrectSentenceFr: card.expectedAnswer
            )
        }

        let unit = store.unit(for: card.unitId)
        let exercise = unit?.exercises.first(where: { $0.id == card.exerciseId })

        guard let exercise else {
            return ResolvedReviewContext(
                unit: unit,
                exercise: nil,
                kind: .generic,
                audioFile: nil,
                audioStartSec: nil,
                audioEndSec: nil,
                fullCorrectSentenceFr: card.expectedAnswer
            )
        }

        switch exercise.payload {
        case .inlineChoice(let payload):
            if let item = payload.items.first(where: { $0.id == card.itemId }) {
                let sentence = "\(item.beforeBlank) \(item.correctOption) \(item.afterBlank)"
                    .replacingOccurrences(of: "' ", with: "'")
                    .replacingOccurrences(of: "  ", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .inlineChoice(item),
                    audioFile: exercise.audioFile,
                    audioStartSec: item.audioStartSec,
                    audioEndSec: item.audioEndSec,
                    fullCorrectSentenceFr: item.audioTranscriptFr ?? sentence
                )
            }

        case .fillInBlank(let payload):
            if let item = payload.items.first(where: { $0.id == card.itemId }) {
                var filled = item.template
                for spec in item.blanks {
                    if let range = filled.range(of: "___") {
                        filled.replaceSubrange(range, with: spec.accepted.first ?? "")
                    }
                }
                filled = filled.replacingOccurrences(of: "' ", with: "'")
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .fillInBlank(item),
                    audioFile: exercise.audioFile,
                    audioStartSec: item.audioStartSec,
                    audioEndSec: item.audioEndSec,
                    fullCorrectSentenceFr: item.audioTranscriptFr ?? filled
                )
            }

        case .wordOrder(let payload):
            if let item = payload.items.first(where: { $0.id == card.itemId }) {
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .wordOrder(item),
                    audioFile: exercise.audioFile,
                    audioStartSec: item.audioStartSec,
                    audioEndSec: item.audioEndSec,
                    fullCorrectSentenceFr: item.audioTranscriptFr ?? item.acceptedSentences.first ?? card.expectedAnswer
                )
            }

        case .categorize(let payload):
            if let item = payload.items.first(where: { $0.id == card.itemId }) {
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .categorize(item, payload.categories),
                    audioFile: nil,
                    audioStartSec: nil,
                    audioEndSec: nil,
                    fullCorrectSentenceFr: item.text
                )
            }

        case .matchingPairs(let payload):
            if let pair = payload.pairs.first(where: { $0.id == card.itemId }) {
                let distractors = payload.pairs
                    .filter { $0.id != pair.id }
                    .map(\.right)
                var uniqueOptions: [String] = [pair.right]
                for d in distractors where !uniqueOptions.contains(d) {
                    uniqueOptions.append(d)
                    if uniqueOptions.count >= 4 { break }
                }
                // Deterministic order per itemId so chips stay stable
                let sortedOptions = uniqueOptions.sorted {
                    stableHash("\($0)|\(pair.id)") < stableHash("\($1)|\(pair.id)")
                }
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .matchingPair(pair, sortedOptions),
                    audioFile: nil,
                    audioStartSec: nil,
                    audioEndSec: nil,
                    fullCorrectSentenceFr: "\(pair.left) \(pair.right)"
                )
            }

        case .crosswordGrid(let payload):
            let wordsLine = payload.words.map { $0.answer.lowercased() }.joined(separator: ", ")
            return ResolvedReviewContext(
                unit: unit,
                exercise: exercise,
                kind: .crossword(payload),
                audioFile: nil,
                audioStartSec: nil,
                audioEndSec: nil,
                fullCorrectSentenceFr: wordsLine
            )

        case .unsupportedPlaceholder:
            break
        }

        return ResolvedReviewContext(
            unit: unit,
            exercise: exercise,
            kind: .generic,
            audioFile: exercise.audioFile,
            audioStartSec: nil,
            audioEndSec: nil,
            fullCorrectSentenceFr: card.expectedAnswer
        )
    }

    private func stableHash(_ s: String) -> UInt64 {
        var h: UInt64 = 5381
        for b in s.utf8 {
            h = ((h << 5) &+ h) &+ UInt64(b)
        }
        return h
    }

    // MARK: - Rich Contextual Review Deck

    private func reviewDeckView(card: SRSCardRecord) -> some View {
        let cefr = CEFRLevel(levelId: card.levelId) ?? .a1
        let palette = DomainPalette.forCEFR(cefr)
        let ctx = resolveContext(for: card)

        return VStack(spacing: 12) {
            // Top Metadata Row (Source Unit/Exercise + Lapses + Delete)
            HStack(spacing: 8) {
                Text(sourceBadgeText(card: card, ctx: ctx, cefr: cefr))
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.softBg))
                    .lineLimit(1)

                Spacer()

                Text("Lapses: \(card.lapses)")
                    .font(AppTheme.FontStyle.micro)
                    .foregroundStyle(AppTheme.textMuted)

                IconActionButton(
                    systemName: "trash",
                    label: "Remove from Review",
                    isDestructive: true,
                    size: 28
                ) {
                    removeCard(card)
                }
            }

            // Main Contextual Exercise Card
            VStack(alignment: .leading, spacing: 14) {
                // Exercise Context Banner (Unit Title + Instruction Fr/Vi + Example)
                exerciseContextHeader(ctx: ctx, card: card, palette: palette)

                Rectangle()
                    .fill(AppTheme.divider)
                    .frame(height: 1)

                // Interactive Exercise Body
                interactiveQuestionBody(card: card, ctx: ctx)

                // Revealed Answer + Explanation + Actions
                if showAnswer {
                    Rectangle()
                        .fill(AppTheme.divider)
                        .frame(height: 1)

                    revealedAnswerSection(card: card, ctx: ctx)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )

            // SM-2 Self-Rating Controls (with live next-interval preview)
            if showAnswer {
                recallRatingBar(card: card)
            }
        }
    }

    private func sourceBadgeText(card: SRSCardRecord, ctx: ResolvedReviewContext, cefr: CEFRLevel) -> String {
        if case .dictionary = ctx.kind {
            return "\(cefr.rawValue) · Dictionary"
        }
        if let unit = ctx.unit, let ex = ctx.exercise {
            return "\(cefr.rawValue) · U\(unit.unitNumber) Ex \(ex.exerciseNumber) · \(ex.type.badgeTitle)"
        }
        return "\(cefr.rawValue) · \(card.grammarTag)"
    }

    @ViewBuilder
    private func exerciseContextHeader(ctx: ResolvedReviewContext, card: SRSCardRecord, palette: DomainPalette) -> some View {
        if let ex = ctx.exercise {
            VStack(alignment: .leading, spacing: 4) {
                if let unit = ctx.unit {
                    Text(unit.titleFr)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.text)
                }
                SelectableFrenchText(
                    text: ex.instructionFr,
                    fontSize: 14,
                    weight: .bold,
                    color: AppTheme.textPrimary
                )
                Text(ex.instructionVi)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)

                if let example = ex.example, let p = example.promptFr, let a = example.answerFr {
                    HStack(spacing: 6) {
                        Text("EX")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(DomainPalette.blue.text)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                    .fill(DomainPalette.blue.softBg)
                            )
                        Text("\(p) → \(a)")
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textBody)
                            .lineLimit(2)
                    }
                    .padding(.top, 2)
                }
            }
        } else if case .dictionary = ctx.kind {
            VStack(alignment: .leading, spacing: 2) {
                Text("Vocabulary Recall")
                    .font(AppTheme.FontStyle.sectionTitle)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("Nhớ lại từ / cụm tiếng Pháp tương ứng với nghĩa tiếng Việt bên dưới.")
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
        } else {
            Text("RECALL")
                .font(AppTheme.FontStyle.microHeader)
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    @ViewBuilder
    private func interactiveQuestionBody(card: SRSCardRecord, ctx: ResolvedReviewContext) -> some View {
        switch ctx.kind {
        case .inlineChoice(let item):
            VStack(spacing: 14) {
                if ctx.exercise?.hasAudio == true, (ctx.audioFile != nil || item.audioTranscriptFr != nil) {
                    reviewAudioButtons(
                        audioFile: ctx.audioFile,
                        startSec: item.audioStartSec,
                        endSec: item.audioEndSec,
                        fallbackText: item.audioTranscriptFr ?? ctx.fullCorrectSentenceFr
                    )
                }

                SelectableFrenchText(
                    text: "\(item.beforeBlank)  ___  \(item.afterBlank)",
                    fontSize: 18,
                    weight: .bold,
                    color: AppTheme.textPrimary,
                    alignment: .center
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)

                HStack(spacing: 8) {
                    ForEach(item.options, id: \.self) { option in
                        Button {
                            guard !showAnswer else { return }
                            selectedChoice = option
                            let res = AnswerEvaluator.evaluateBlank(
                                userInput: option,
                                acceptedAnswers: [item.correctOption],
                                explanationVi: item.explanationVi
                            )
                            withAnimation(AppTheme.Motion.spring) {
                                attemptResult = res
                                showAnswer = true
                            }
                        } label: {
                            Text(option)
                                .font(.system(size: 14.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .fill(choiceBg(option: option, correct: item.correctOption))
                                )
                                .foregroundStyle(choiceFg(option: option, correct: item.correctOption))
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                        .stroke(choiceBorder(option: option, correct: item.correctOption), lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !showAnswer {
                    OutlineButton(title: "Show Answer", icon: "eye", compact: true, fullWidth: true) {
                        withAnimation(AppTheme.Motion.spring) {
                            showAnswer = true
                        }
                    }
                }
            }

        case .fillInBlank(let item):
            VStack(spacing: 12) {
                if let cue = item.visualCue {
                    VStack(spacing: 4) {
                        Text(cue)
                            .font(.system(size: 40))
                        if let cap = item.visualCaptionVi {
                            Text(cap)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(AppTheme.nestedBg)
                    )
                }

                if (ctx.exercise?.type == .listeningFillBlank || ctx.exercise?.hasAudio == true),
                   (ctx.audioFile != nil || item.audioTranscriptFr != nil) {
                    reviewAudioButtons(
                        audioFile: ctx.audioFile,
                        startSec: item.audioStartSec,
                        endSec: item.audioEndSec,
                        fallbackText: item.audioTranscriptFr ?? ctx.fullCorrectSentenceFr
                    )
                }

                SelectableFrenchText(
                    text: item.template,
                    fontSize: 17,
                    weight: .bold,
                    color: AppTheme.textPrimary,
                    alignment: .center
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)

                VStack(spacing: 8) {
                    ForEach(0..<item.blanks.count, id: \.self) { bIdx in
                        HStack(spacing: 8) {
                            if item.blanks.count > 1 {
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
                                        ensureBlankInputs(count: item.blanks.count)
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
                                if !showAnswer && !blankInputs.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                                    checkFillInBlank(item: item)
                                }
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 38)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(AppTheme.inputBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .stroke(activeBlankIndex == bIdx && !showAnswer ? AppTheme.selectedBorder : AppTheme.inputBorder, lineWidth: 1.2)
                            )
                            .disabled(showAnswer)
                        }
                    }
                }

                if !showAnswer {
                    FrenchAccentBar { char in
                        ensureBlankInputs(count: item.blanks.count)
                        let idx = min(activeBlankIndex, max(0, blankInputs.count - 1))
                        if idx < blankInputs.count {
                            blankInputs[idx] += char
                        }
                    }

                    HStack(spacing: 8) {
                        OutlineButton(title: "Show Answer", icon: "eye", compact: true, fullWidth: true) {
                            withAnimation(AppTheme.Motion.spring) {
                                showAnswer = true
                            }
                        }
                        PrimaryCTAButton(
                            title: "Check",
                            icon: "checkmark",
                            isDisabled: blankInputs.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty },
                            compact: true
                        ) {
                            checkFillInBlank(item: item)
                        }
                    }
                }
            }

        case .wordOrder(let item):
            VStack(alignment: .leading, spacing: 10) {
                // Built Sentence Area
                if wordOrderIndices.isEmpty {
                    Text("Tap words below to build the sentence")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textSubtle)
                        .frame(maxWidth: .infinity, minHeight: 46)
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
                    FlowChipLayout(spacing: 6) {
                        ForEach(Array(wordOrderIndices.enumerated()), id: \.offset) { pos, tokenIdx in
                            Button {
                                guard !showAnswer else { return }
                                withAnimation(AppTheme.Motion.quick) {
                                    _ = wordOrderIndices.remove(at: pos)
                                }
                            } label: {
                                Text(item.tokens[tokenIdx])
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .padding(.horizontal, 10)
                                    .frame(height: 32)
                                    .background(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                            .fill(AppTheme.activePillBg)
                                    )
                                    .foregroundStyle(AppTheme.activePillText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(AppTheme.nestedBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(AppTheme.border, lineWidth: 1)
                    )
                }

                // Word Bank
                FlowChipLayout(spacing: 6) {
                    ForEach(Array(item.tokens.enumerated()), id: \.offset) { idx, token in
                        let used = wordOrderIndices.contains(idx)
                        Button {
                            guard !showAnswer, !used else { return }
                            withAnimation(AppTheme.Motion.quick) {
                                wordOrderIndices.append(idx)
                            }
                        } label: {
                            Text(token)
                                .font(AppTheme.FontStyle.bodyMedium)
                                .padding(.horizontal, 10)
                                .frame(height: 32)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                        .fill(used ? AppTheme.subtleBg : AppTheme.cardBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                        .stroke(used ? AppTheme.border : AppTheme.inputBorder, lineWidth: 1)
                                )
                                .foregroundStyle(used ? Color.clear : AppTheme.textPrimary)
                        }
                        .buttonStyle(.plain)
                        .disabled(used || showAnswer)
                    }
                }

                if !showAnswer {
                    HStack(spacing: 8) {
                        OutlineButton(title: "Show Answer", icon: "eye", compact: true, fullWidth: true) {
                            withAnimation(AppTheme.Motion.spring) {
                                showAnswer = true
                            }
                        }
                        PrimaryCTAButton(
                            title: "Check",
                            icon: "checkmark",
                            isDisabled: wordOrderIndices.count != item.tokens.count,
                            compact: true
                        ) {
                            let built = wordOrderIndices.map { item.tokens[$0] }.joined(separator: " ")
                            let res = AnswerEvaluator.evaluateSentence(
                                userSentence: built,
                                acceptedSentences: item.acceptedSentences,
                                explanationVi: item.explanationVi
                            )
                            withAnimation(AppTheme.Motion.spring) {
                                attemptResult = res
                                showAnswer = true
                            }
                        }
                    }
                }
            }

        case .categorize(let item, let categories):
            VStack(spacing: 12) {
                SelectableFrenchText(
                    text: item.text,
                    fontSize: 18,
                    weight: .bold,
                    color: AppTheme.textPrimary,
                    alignment: .center
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)

                VStack(spacing: 8) {
                    ForEach(categories) { cat in
                        Button {
                            guard !showAnswer else { return }
                            selectedChoice = cat.id
                            let ok = (cat.id == item.categoryId)
                            let targetTitle = categories.first(where: { $0.id == item.categoryId })?.titleFr ?? item.categoryId
                            let res = EvaluationResult(
                                status: ok ? .correct : .incorrect,
                                canonicalAnswer: targetTitle,
                                feedbackVi: item.explanationVi
                            )
                            withAnimation(AppTheme.Motion.spring) {
                                attemptResult = res
                                showAnswer = true
                            }
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cat.titleFr)
                                        .font(AppTheme.FontStyle.sectionTitle)
                                        .foregroundStyle(choiceFg(option: cat.id, correct: item.categoryId))
                                    Text(cat.subtitleVi)
                                        .font(AppTheme.FontStyle.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                Spacer()
                                if showAnswer && cat.id == item.categoryId {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(DomainPalette.emerald.solid)
                                } else if showAnswer && cat.id == selectedChoice {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(DomainPalette.rose.solid)
                                }
                            }
                            .padding(11)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(choiceBg(option: cat.id, correct: item.categoryId))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .stroke(choiceBorder(option: cat.id, correct: item.categoryId), lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(showAnswer)
                    }
                }

                if !showAnswer {
                    OutlineButton(title: "Show Answer", icon: "eye", compact: true, fullWidth: true) {
                        withAnimation(AppTheme.Motion.spring) {
                            showAnswer = true
                        }
                    }
                }
            }

        case .matchingPair(let pair, let options):
            VStack(spacing: 12) {
                SelectableFrenchText(
                    text: pair.left,
                    fontSize: 18,
                    weight: .bold,
                    color: AppTheme.textPrimary,
                    alignment: .center
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(AppTheme.nestedBg)
                    )

                VStack(spacing: 8) {
                    ForEach(options, id: \.self) { opt in
                        Button {
                            guard !showAnswer else { return }
                            selectedChoice = opt
                            let ok = (opt == pair.right)
                            let res = EvaluationResult(
                                status: ok ? .correct : .incorrect,
                                canonicalAnswer: "\(pair.left) \(pair.right)",
                                feedbackVi: pair.explanationVi
                            )
                            withAnimation(AppTheme.Motion.spring) {
                                attemptResult = res
                                showAnswer = true
                            }
                        } label: {
                            HStack {
                                Text(opt)
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .foregroundStyle(choiceFg(option: opt, correct: pair.right))
                                    .multilineTextAlignment(.leading)
                                Spacer()
                                if showAnswer && opt == pair.right {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(DomainPalette.emerald.solid)
                                } else if showAnswer && opt == selectedChoice {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(DomainPalette.rose.solid)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(choiceBg(option: opt, correct: pair.right))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .stroke(choiceBorder(option: opt, correct: pair.right), lineWidth: 1.2)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(showAnswer)
                    }
                }

                if !showAnswer {
                    OutlineButton(title: "Show Answer", icon: "eye", compact: true, fullWidth: true) {
                        withAnimation(AppTheme.Motion.spring) {
                            showAnswer = true
                        }
                    }
                }
            }

        case .crossword(let payload):
            VStack(alignment: .leading, spacing: 10) {
                Text("CLUES")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)
                FlowChipLayout(spacing: 6) {
                    ForEach(payload.words) { word in
                        Text("\(word.direction == .across ? "→" : "↓") \(word.clueVi) (\(word.answer.count))")
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(AppTheme.textBody)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                    .fill(AppTheme.subtleBg)
                            )
                    }
                }

                if !showAnswer {
                    PrimaryCTAButton(title: "Show Answer", icon: "eye") {
                        withAnimation(AppTheme.Motion.spring) {
                            showAnswer = true
                        }
                    }
                }
            }

        case .dictionary, .generic:
            VStack(spacing: 14) {
                SelectableFrenchText(
                    text: card.promptFr,
                    fontSize: 22,
                    weight: .heavy,
                    color: AppTheme.textPrimary,
                    alignment: .center
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)

                if !showAnswer {
                    PrimaryCTAButton(title: "Show Answer", icon: "eye") {
                        withAnimation(AppTheme.Motion.spring) {
                            showAnswer = true
                        }
                    }
                }
            }
        }
    }

    private func reviewAudioButtons(
        audioFile: String?,
        startSec: Double?,
        endSec: Double?,
        fallbackText: String
    ) -> some View {
        HStack(spacing: 8) {
            PrimaryCTAButton(
                title: audioFile != nil ? "Play CD" : "Listen",
                icon: audioFile != nil ? "headphones" : "speaker.wave.2.fill",
                compact: true
            ) {
                speech.playExerciseAudio(
                    audioFile: audioFile,
                    startSec: startSec,
                    endSec: endSec,
                    fallbackText: fallbackText,
                    slow: false
                )
            }

            OutlineButton(title: "Slow", icon: "tortoise.fill", compact: true) {
                speech.playExerciseAudio(
                    audioFile: audioFile,
                    startSec: startSec,
                    endSec: endSec,
                    fallbackText: fallbackText,
                    slow: true
                )
            }
        }
    }

    private func revealedAnswerSection(card: SRSCardRecord, ctx: ResolvedReviewContext) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let attempt = attemptResult {
                let p: DomainPalette = attempt.status == .correct ? .emerald : (attempt.status == .accentWarning ? .amber : .rose)
                let label = attempt.status == .correct ? "Correct" : (attempt.status == .accentWarning ? "Check Accents" : "Incorrect")
                let icon = attempt.status == .correct ? "checkmark.circle.fill" : (attempt.status == .accentWarning ? "exclamationmark.circle.fill" : "xmark.circle.fill")

                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(p.solid)
                    Text(label)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(p.text)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(p.softBg))
            }

            // Full completed sentence + exact answer
            VStack(alignment: .leading, spacing: 4) {
                SelectableFrenchText(
                    text: ctx.fullCorrectSentenceFr,
                    fontSize: 17.5,
                    weight: .heavy,
                    color: AppTheme.success
                )

                if ctx.fullCorrectSentenceFr.lowercased() != card.expectedAnswer.lowercased()
                    && !card.expectedAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Đáp án: \(card.expectedAnswer)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppTheme.textPrimary)
                }
            }

            if !card.explanationVi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                SelectableFrenchText(
                    text: card.explanationVi,
                    fontSize: 13.5,
                    weight: .regular,
                    color: AppTheme.textBody
                )
            }

            HStack(spacing: 8) {
                OutlineButton(
                    title: ctx.audioFile != nil ? "CD" : "Listen",
                    icon: ctx.audioFile != nil ? "headphones" : "speaker.wave.2",
                    compact: true
                ) {
                    speech.playExerciseAudio(
                        audioFile: ctx.audioFile,
                        startSec: ctx.audioStartSec,
                        endSec: ctx.audioEndSec,
                        fallbackText: ctx.fullCorrectSentenceFr,
                        slow: settings.slowSpeechDefault
                    )
                }

                if let unit = ctx.unit {
                    OutlineButton(title: "Theory", icon: "book", compact: true) {
                        inspectTheoryUnit = unit
                    }
                    if let ex = ctx.exercise {
                        OutlineButton(title: "Ex \(ex.exerciseNumber)", icon: "pencil", compact: true) {
                            practiceTarget = ExercisePracticeTarget(unit: unit, exercise: ex)
                        }
                    }
                }
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func recallRatingBar(card: SRSCardRecord) -> some View {
        let state = SRSScheduleState(
            easeFactor: card.easeFactor,
            intervalDays: card.intervalDays,
            repetitions: card.repetitions,
            lapses: card.lapses,
            nextReviewDate: card.nextReviewDate
        )
        let againDays = SRSEngine.nextState(from: state, quality: .again).intervalDays
        let hardDays = SRSEngine.nextState(from: state, quality: .hard).intervalDays
        let goodDays = SRSEngine.nextState(from: state, quality: .good).intervalDays

        let suggested: SRSReviewQuality? = {
            guard let status = attemptResult?.status else { return nil }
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
                qualityButton(
                    title: "Again",
                    subtitle: formatDays(againDays),
                    palette: .rose,
                    isSuggested: suggested == .again
                ) {
                    grade(card, quality: .again)
                }
                qualityButton(
                    title: "Hard",
                    subtitle: formatDays(hardDays),
                    palette: .amber,
                    isSuggested: suggested == .hard
                ) {
                    grade(card, quality: .hard)
                }
                qualityButton(
                    title: "Good",
                    subtitle: formatDays(goodDays),
                    palette: .emerald,
                    isSuggested: suggested == .good
                ) {
                    grade(card, quality: .good)
                }
            }
        }
    }

    private func formatDays(_ days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    private func qualityButton(
        title: String,
        subtitle: String,
        palette: DomainPalette,
        isSuggested: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(AppTheme.FontStyle.control)
                Text(subtitle)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .opacity(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(isSuggested ? palette.solid : palette.softBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(isSuggested ? palette.solid : palette.border, lineWidth: isSuggested ? 1.5 : 1)
            )
            .foregroundStyle(isSuggested ? Color.white : palette.text)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers & Grading

    private func ensureBlankInputs(count: Int) {
        if blankInputs.count != count {
            blankInputs = Array(repeating: "", count: count)
        }
    }

    private func checkFillInBlank(item: FillInBlankPayload.Item) {
        ensureBlankInputs(count: item.blanks.count)
        let results = item.blanks.enumerated().map { idx, spec in
            AnswerEvaluator.evaluateBlank(
                userInput: blankInputs[idx],
                acceptedAnswers: spec.accepted,
                explanationVi: item.explanationVi
            )
        }
        let status: GradeStatus
        if results.allSatisfy({ $0.status == .correct }) {
            status = .correct
        } else if results.allSatisfy({ $0.status != .incorrect }) {
            status = .accentWarning
        } else {
            status = .incorrect
        }
        let res = EvaluationResult(
            status: status,
            canonicalAnswer: results.map(\.canonicalAnswer).joined(separator: " / "),
            feedbackVi: item.explanationVi
        )
        withAnimation(AppTheme.Motion.spring) {
            attemptResult = res
            showAnswer = true
        }
    }

    private func choiceBg(option: String, correct: String) -> Color {
        guard showAnswer else { return AppTheme.nestedBg }
        if option == correct { return DomainPalette.emerald.softBg }
        if option == selectedChoice { return DomainPalette.rose.softBg }
        return AppTheme.subtleBg
    }

    private func choiceFg(option: String, correct: String) -> Color {
        guard showAnswer else { return AppTheme.textPrimary }
        if option == correct { return DomainPalette.emerald.text }
        if option == selectedChoice { return DomainPalette.rose.text }
        return AppTheme.textSubtle
    }

    private func choiceBorder(option: String, correct: String) -> Color {
        guard showAnswer else { return AppTheme.inputBorder }
        if option == correct { return DomainPalette.emerald.solid }
        if option == selectedChoice { return DomainPalette.rose.solid }
        return AppTheme.border
    }

    private func resetInteractiveState(for card: SRSCardRecord?) {
        speech.stop()
        activeCardId = card?.itemId
        showAnswer = false
        selectedChoice = nil
        activeBlankIndex = 0
        wordOrderIndices = []
        attemptResult = nil
        if let card {
            let ctx = resolveContext(for: card)
            if case .fillInBlank(let item) = ctx.kind {
                blankInputs = Array(repeating: "", count: item.blanks.count)
            } else {
                blankInputs = []
            }
        } else {
            blankInputs = []
        }
    }

    private func grade(_ card: SRSCardRecord, quality: SRSReviewQuality) {
        speech.stop()
        card.applyReview(quality: quality)
        try? modelContext.save()
        withAnimation(AppTheme.Motion.spring) {
            resetInteractiveState(for: dueCards.first)
        }
    }

    private func removeCard(_ card: SRSCardRecord) {
        speech.stop()
        let snapshot = AppBackupPayload.SRSCardSnapshot(
            itemId: card.itemId,
            levelId: card.levelId,
            unitId: card.unitId,
            exerciseId: card.exerciseId,
            grammarTag: card.grammarTag,
            promptFr: card.promptFr,
            expectedAnswer: card.expectedAnswer,
            explanationVi: card.explanationVi,
            easeFactor: card.easeFactor,
            intervalDays: card.intervalDays,
            repetitions: card.repetitions,
            lapses: card.lapses,
            nextReviewDate: card.nextReviewDate,
            lastReviewedAt: card.lastReviewedAt
        )

        withAnimation(AppTheme.Motion.spring) {
            modelContext.delete(card)
            try? modelContext.save()
            resetInteractiveState(for: dueCards.first)
        }

        let ctx = modelContext
        toast.show("Removed from Review", undoLabel: "Undo") {
            let restored = SRSCardRecord(
                itemId: snapshot.itemId,
                levelId: snapshot.levelId,
                unitId: snapshot.unitId,
                exerciseId: snapshot.exerciseId,
                grammarTag: snapshot.grammarTag,
                promptFr: snapshot.promptFr,
                expectedAnswer: snapshot.expectedAnswer,
                explanationVi: snapshot.explanationVi,
                nextReviewDate: snapshot.nextReviewDate
            )
            restored.easeFactor = snapshot.easeFactor
            restored.intervalDays = snapshot.intervalDays
            restored.repetitions = snapshot.repetitions
            restored.lapses = snapshot.lapses
            restored.lastReviewedAt = snapshot.lastReviewedAt
            withAnimation(AppTheme.Motion.spring) {
                ctx.insert(restored)
                try? ctx.save()
            }
        }
    }
}
