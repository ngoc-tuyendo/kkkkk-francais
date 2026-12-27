import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct SRSReviewView: View {
    @Environment(CurriculumStore.self) private var store
    @Environment(VocabularyStore.self) private var vocab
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

    private enum GrammarViewMode: String, Hashable {
        case due
        case all
    }

    @State private var selectedLevelFilter: String = "all"
    @State private var grammarViewMode: GrammarViewMode = .due
    @State private var focusedCardId: String? = nil
    @State private var showSearch: Bool = false
    @State private var searchQuery: String = ""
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

    /// Strictly grammar exercise SRS cards (vocabulary now lives in VocabularyStore -> Vocab tab)
    private var grammarCards: [SRSCardRecord] {
        allCards.filter { $0.exerciseId != "dictionary_quick" }
    }

    private var levelFilteredGrammarCards: [SRSCardRecord] {
        grammarCards.filter { card in
            if selectedLevelFilter == "all" { return true }
            return card.levelId.lowercased() == selectedLevelFilter
        }
    }

    private var filteredAllGrammarCards: [SRSCardRecord] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return levelFilteredGrammarCards }
        let normQ = DictionaryMatcher.normalize(q)
        return levelFilteredGrammarCards.filter { card in
            let unit = store.unit(for: card.unitId)
            let unitCode = unit.map { "u\($0.unitNumber)" } ?? ""
            let unitTitle = unit?.titleFr ?? ""
            let haystack = "\(card.promptFr) \(card.expectedAnswer) \(card.explanationVi) \(card.grammarTag) \(card.levelId) \(unitCode) \(unitTitle)"
            return DictionaryMatcher.normalize(haystack).contains(normQ)
        }
    }

    private var dueCards: [SRSCardRecord] {
        let now = Date()
        return levelFilteredGrammarCards.filter { $0.nextReviewDate <= now }
    }

    private var isGrammarSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var activeReviewCard: SRSCardRecord? {
        if let fid = focusedCardId {
            return grammarCards.first(where: { $0.itemId == fid })
        }
        if grammarViewMode == .due && !isGrammarSearching {
            return dueCards.first
        }
        return nil
    }

    private var activeTabDueCount: Int {
        settings.selectedReviewTab == .vocab ? vocab.dueCount : dueCards.count
    }

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack {
                        Text("Review")
                            .font(AppTheme.FontStyle.pageTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Spacer()
                        Text("\(activeTabDueCount) due")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(activeTabDueCount == 0 ? DomainPalette.emerald.text : DomainPalette.rose.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(activeTabDueCount == 0 ? DomainPalette.emerald.softBg : DomainPalette.rose.softBg))

                        IconActionButton(
                            systemName: showSearch ? "xmark" : "magnifyingglass",
                            label: showSearch ? "Close search" : (settings.selectedReviewTab == .vocab ? "Search vocabulary" : "Search grammar cards"),
                            isActive: showSearch,
                            size: 32
                        ) {
                            withAnimation(AppTheme.Motion.spring) {
                                showSearch.toggle()
                                if !showSearch { searchQuery = "" }
                            }
                        }
                    }

                    SegmentedPillControl(
                        selection: $settings.selectedReviewTab,
                        options: [
                            SegmentedPillOption(value: .vocab, title: "Vocab"),
                            SegmentedPillOption(value: .grammar, title: "Grammar")
                        ]
                    )

                    if showSearch {
                        ExpandableSearchBar(
                            text: $searchQuery,
                            placeholder: settings.selectedReviewTab == .vocab
                                ? "Search French, Vietnamese, or unit (e.g. U7)..."
                                : "Search grammar card, answer, or unit (e.g. U7)..."
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if settings.selectedReviewTab == .grammar {
                        FilterPillStrip(
                            selection: $selectedLevelFilter,
                            items: [
                                FilterPillItem(value: "all", label: "All"),
                                FilterPillItem(value: "a1", label: "A1"),
                                FilterPillItem(value: "a2", label: "A2"),
                                FilterPillItem(value: "b1", label: "B1"),
                                FilterPillItem(value: "b2", label: "B2")
                            ]
                        )
                    }
                }
            }

            Group {
                if settings.selectedReviewTab == .vocab {
                    VocabStudioView(searchQuery: searchQuery)
                } else {
                    ResettableScrollView(
                        trigger: "\(selectedLevelFilter)|\(grammarViewMode)|\(focusedCardId ?? activeReviewCard?.itemId ?? "")|\(isGrammarSearching)"
                    ) {
                        VStack(spacing: 12) {
                            if let fid = focusedCardId, let card = grammarCards.first(where: { $0.itemId == fid }) {
                                focusedCardBanner(card: card)
                                reviewDeckView(card: card)
                            } else {
                                grammarModeBar

                                if grammarViewMode == .due && !isGrammarSearching {
                                    if let card = dueCards.first {
                                        reviewDeckView(card: card)
                                    } else {
                                        EmptyDashedState(
                                            icon: "sparkles",
                                            title: "No grammar cards due!",
                                            subtitle: levelFilteredGrammarCards.isEmpty
                                                ? "Missed or accent-warning exercise answers are automatically scheduled here via SM-2."
                                                : "All \(levelFilteredGrammarCards.count) tracked cards are up to date. You can still browse or review early in All.",
                                            ctaTitle: levelFilteredGrammarCards.isEmpty ? nil : "Browse All (\(levelFilteredGrammarCards.count))",
                                            onCTA: levelFilteredGrammarCards.isEmpty ? nil : {
                                                withAnimation(AppTheme.Motion.spring) {
                                                    grammarViewMode = .all
                                                }
                                            }
                                        )
                                    }
                                } else {
                                    grammarAllCardsSection
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: 720)
                        .frame(maxWidth: .infinity)
                    }
                    .background(Color.clear)
                }
            }
            .id(settings.selectedReviewTab)
            .transition(.opacity.combined(with: .offset(y: 6)))
        }
        .onChange(of: activeReviewCard?.itemId) { _, newId in
            if newId != activeCardId {
                resetInteractiveState(for: activeReviewCard)
            }
        }
        .onChange(of: selectedLevelFilter) { _, _ in
            focusedCardId = nil
        }
        .onChange(of: settings.selectedReviewTab) { _, _ in
            focusedCardId = nil
            searchQuery = ""
            showSearch = false
        }
        .onAppear {
            if activeCardId != activeReviewCard?.itemId {
                resetInteractiveState(for: activeReviewCard)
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
        return grammarCards.filter { card in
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

        case .listeningLiaison(let payload):
            let parsed = payload.parsedItems(exerciseId: exercise.id)
            if let item = parsed.first(where: { $0.id == card.itemId }) {
                let timings = unit.flatMap { store.cdCatalog(for: $0.cefr) }?
                    .tracks.first(where: { $0.trackNumber == exercise.cdTrackNumber || $0.audioFile == exercise.audioFile })?
                    .itemTimings
                let cdTiming = (timings != nil && item.index < timings!.count) ? timings![item.index] : nil
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .generic,
                    audioFile: exercise.audioFile,
                    audioStartSec: cdTiming?.startSec,
                    audioEndSec: cdTiming?.endSec,
                    fullCorrectSentenceFr: item.displayPromptFr
                )
            }

        case .listeningClozePassage(let payload):
            let parsed = payload.parsedPassages(exerciseId: exercise.id)
            if let passage = parsed.first(where: { $0.id == card.itemId }) {
                let timings = unit.flatMap { store.cdCatalog(for: $0.cefr) }?
                    .tracks.first(where: { $0.trackNumber == exercise.cdTrackNumber || $0.audioFile == exercise.audioFile })?
                    .itemTimings
                let cdTiming = (timings != nil && passage.index < timings!.count) ? timings![passage.index] : nil
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .generic,
                    audioFile: exercise.audioFile,
                    audioStartSec: cdTiming?.startSec,
                    audioEndSec: cdTiming?.endSec,
                    fullCorrectSentenceFr: passage.cleanReferenceFr
                )
            }

        case .freeWriting(let payload):
            return ResolvedReviewContext(
                unit: unit,
                exercise: exercise,
                kind: .generic,
                audioFile: nil,
                audioStartSec: nil,
                audioEndSec: nil,
                fullCorrectSentenceFr: payload.referenceAnswersFr.first ?? card.expectedAnswer
            )

        case .labelDiagram(let payload):
            if let clockItem = payload.clockItems?.first(where: { $0.id == card.itemId }) {
                return ResolvedReviewContext(
                    unit: unit,
                    exercise: exercise,
                    kind: .generic,
                    audioFile: exercise.audioFile,
                    audioStartSec: clockItem.audioStartSec,
                    audioEndSec: clockItem.audioEndSec,
                    fullCorrectSentenceFr: clockItem.audioTranscriptFr ?? clockItem.promptFr
                )
            }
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

    // MARK: - Grammar Mode Bar & All Cards Browser

    private var grammarModeBar: some View {
        let total = levelFilteredGrammarCards.count
        let due = dueCards.count
        let mastered = levelFilteredGrammarCards.filter {
            $0.repetitions >= 3 && $0.intervalDays >= 14 && $0.nextReviewDate > Date()
        }.count
        let learning = max(0, total - due - mastered)
        let denom = max(1, total)
        let masteredFrac = Double(mastered) / Double(denom)
        let learningFrac = Double(learning) / Double(denom)

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    grammarModePill(
                        mode: .due,
                        title: "Due",
                        dotColor: due > 0 ? DomainPalette.rose.solid : nil
                    )
                    grammarModePill(
                        mode: .all,
                        title: "All Cards",
                        dotColor: nil
                    )
                }
                .padding(3)
                .background(
                    Capsule()
                        .fill(AppTheme.subtleBg)
                )
                .overlay(
                    Capsule()
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                Spacer(minLength: 4)

                HStack(spacing: 9) {
                    grammarStatDot(
                        color: AppTheme.danger,
                        text: "\(due) due"
                    )
                    grammarStatDot(
                        color: AppTheme.warning,
                        text: "\(learning) learning"
                    )
                    grammarStatDot(
                        color: AppTheme.success,
                        text: "\(mastered) mastered"
                    )
                }
            }

            if total > 0 {
                MultiSegmentProgressBar(
                    primaryFraction: masteredFrac,
                    secondaryFraction: learningFrac,
                    height: 4
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 1)
        )
    }

    private func grammarModePill(mode: GrammarViewMode, title: String, dotColor: Color?) -> some View {
        let isActive = !isGrammarSearching && grammarViewMode == mode
        return Button {
            withAnimation(AppTheme.Motion.quick) {
                if isGrammarSearching {
                    searchQuery = ""
                }
                grammarViewMode = mode
                focusedCardId = nil
            }
        } label: {
            HStack(spacing: 5) {
                if let dotColor {
                    Circle()
                        .fill(isActive ? Color.white : dotColor)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundStyle(isActive ? AppTheme.activePillText : AppTheme.textMuted)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                Capsule()
                    .fill(isActive ? AppTheme.activePillBg : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private func grammarStatDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    private func focusedCardBanner(card: SRSCardRecord) -> some View {
        let badge = scheduleBadge(for: card)
        return HStack(spacing: 8) {
            Button {
                speech.stop()
                withAnimation(AppTheme.Motion.spring) {
                    focusedCardId = nil
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                    Text("All Cards")
                        .font(.system(size: 12.5, weight: .bold))
                }
                .foregroundStyle(AppTheme.textPrimary)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Capsule().fill(AppTheme.cardBg))
                .overlay(Capsule().stroke(AppTheme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Spacer()

            Text(card.nextReviewDate <= Date() ? "Due now" : "Early · \(badge.label)")
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .foregroundStyle(badge.palette.text)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(badge.palette.softBg))
        }
    }

    @ViewBuilder
    private var grammarAllCardsSection: some View {
        if filteredAllGrammarCards.isEmpty {
            if isGrammarSearching {
                EmptyDashedState(
                    icon: "magnifyingglass",
                    title: "No matching grammar cards",
                    subtitle: "Try a different French phrase, answer, or unit number.",
                    ctaTitle: "Clear Search",
                    onCTA: { searchQuery = "" }
                )
            } else {
                EmptyDashedState(
                    icon: "tray",
                    title: "No grammar cards tracked yet",
                    subtitle: "When you miss an exercise item or get an accent warning, it is automatically added here for SM-2 review."
                )
            }
        } else {
            LazyVStack(spacing: 9) {
                ForEach(filteredAllGrammarCards, id: \.itemId) { card in
                    grammarAllCardRow(card)
                }
            }
        }
    }

    private func grammarAllCardRow(_ card: SRSCardRecord) -> some View {
        let cefr = CEFRLevel(levelId: card.levelId) ?? .a1
        let palette = DomainPalette.forCEFR(cefr)
        let ctx = resolveContext(for: card)
        let schedule = scheduleBadge(for: card)
        let previewPrompt = cardPreviewPrompt(card: card, ctx: ctx)
        let cleanAnswer = card.expectedAnswer.trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(alignment: .top, spacing: 10) {
            // CEFR color rail (matches VocabStudioView wordCard)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(palette.solid)
                .frame(width: 4)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 6) {
                // Header chips: source unit/ex + schedule status
                HStack(spacing: 6) {
                    Text(compactSourceBadgeText(card: card, ctx: ctx, cefr: cefr))
                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(palette.text)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.softBg))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(schedule.label)
                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(schedule.palette.text)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(schedule.palette.softBg))
                        .lineLimit(1)
                }

                // Tappable prompt + answer preview opens focused interactive review
                Button {
                    withAnimation(AppTheme.Motion.spring) {
                        focusedCardId = card.itemId
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(previewPrompt)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AppTheme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if !cleanAnswer.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(DomainPalette.emerald.text)
                                Text(cleanAnswer)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(DomainPalette.emerald.text)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // Footer metadata + compact icon actions
                HStack(spacing: 8) {
                    Text(cardStatsSummary(card))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(AppTheme.textSubtle)
                        .lineLimit(1)

                    Spacer()

                    IconActionButton(
                        systemName: ctx.audioFile != nil ? "headphones" : "speaker.wave.2",
                        label: "Listen",
                        size: 28
                    ) {
                        speech.playExerciseAudio(
                            audioFile: ctx.audioFile,
                            startSec: ctx.audioStartSec,
                            endSec: ctx.audioEndSec,
                            fallbackText: ctx.fullCorrectSentenceFr,
                            slow: settings.slowSpeechDefault
                        )
                    }

                    Button {
                        withAnimation(AppTheme.Motion.spring) {
                            focusedCardId = card.itemId
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("Review")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(palette.text)
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .background(Capsule().fill(palette.softBg))
                        .overlay(Capsule().stroke(palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    IconActionButton(
                        systemName: "trash",
                        label: "Remove from Review",
                        isDestructive: true,
                        size: 28
                    ) {
                        removeCard(card)
                    }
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
                .stroke(card.nextReviewDate <= Date() ? DomainPalette.rose.border.opacity(0.65) : AppTheme.border, lineWidth: 1)
        )
    }

    private func compactSourceBadgeText(card: SRSCardRecord, ctx: ResolvedReviewContext, cefr: CEFRLevel) -> String {
        if let unit = ctx.unit, let ex = ctx.exercise {
            return "\(cefr.rawValue) · U\(unit.unitNumber) Ex \(ex.exerciseNumber)"
        }
        if let unit = ctx.unit {
            return "\(cefr.rawValue) · U\(unit.unitNumber)"
        }
        return "\(cefr.rawValue) · \(card.grammarTag)"
    }

    private func scheduleBadge(for card: SRSCardRecord) -> (label: String, palette: DomainPalette) {
        let delta = card.nextReviewDate.timeIntervalSinceNow
        if delta <= 0 {
            return ("Due now", .rose)
        }
        if delta < 3600 {
            return ("In <1h", .amber)
        }
        if delta < 86_400 {
            let hours = max(1, Int(ceil(delta / 3600)))
            return ("In \(hours)h", .amber)
        }
        let days = max(1, Int(ceil(delta / 86_400)))
        if days == 1 {
            return ("Tomorrow", .blue)
        }
        if days >= 21 {
            return ("In \(days)d", .emerald)
        }
        return ("In \(days)d", .blue)
    }

    private func cardStatsSummary(_ card: SRSCardRecord) -> String {
        var parts: [String] = []
        if card.repetitions > 0 {
            parts.append("\(card.repetitions) streak")
        } else {
            parts.append("New")
        }
        if card.lapses > 0 {
            parts.append("\(card.lapses) \(card.lapses == 1 ? "lapse" : "lapses")")
        }
        if card.intervalDays > 0 {
            parts.append("\(card.intervalDays)d int")
        }
        return parts.joined(separator: " · ")
    }

    private func cardPreviewPrompt(card: SRSCardRecord, ctx: ResolvedReviewContext) -> String {
        switch ctx.kind {
        case .inlineChoice(let item):
            let before = item.beforeBlank.trimmingCharacters(in: .whitespacesAndNewlines)
            let after = item.afterBlank.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(before) ___ \(after)"
                .replacingOccurrences(of: "' ", with: "'")
                .replacingOccurrences(of: "  ", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        case .fillInBlank(let item):
            return item.template.trimmingCharacters(in: .whitespacesAndNewlines)
        case .wordOrder(let item):
            return item.tokens.joined(separator: " / ")
        case .categorize(let item, _):
            return item.text
        case .matchingPair(let pair, _):
            return "\(pair.left) → ?"
        case .crossword(let payload):
            let clueList = payload.words.prefix(2).map(\.clueVi).joined(separator: " · ")
            return clueList.isEmpty ? card.promptFr : clueList
        case .dictionary, .generic:
            let p = card.promptFr.trimmingCharacters(in: .whitespacesAndNewlines)
            return p.isEmpty ? ctx.fullCorrectSentenceFr : p
        }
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
        let wasFocusedFromAll = (focusedCardId == card.itemId)
        card.applyReview(quality: quality)
        try? modelContext.save()
        let nextInterval = card.intervalDays

        withAnimation(AppTheme.Motion.spring) {
            if wasFocusedFromAll {
                focusedCardId = nil
                resetInteractiveState(for: nil)
            } else {
                resetInteractiveState(for: dueCards.first)
            }
        }

        if wasFocusedFromAll {
            let label = nextInterval <= 1 ? "tomorrow" : "in \(nextInterval)d"
            toast.show("Saved · Next review \(label)")
        }
    }

    private func removeCard(_ card: SRSCardRecord) {
        speech.stop()
        let wasFocused = (focusedCardId == card.itemId)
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
            if wasFocused {
                focusedCardId = nil
            }
            modelContext.delete(card)
            try? modelContext.save()
            resetInteractiveState(for: activeReviewCard)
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
