import SwiftUI
import GrammaireCore

struct VocabStudioView: View {
    @Environment(VocabularyStore.self) private var vocab
    @Environment(DictionaryService.self) private var dictionary
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings
    @Environment(ToastCenter.self) private var toast

    let searchQuery: String

    private enum WordFilter: String, CaseIterable, Identifiable, Hashable {
        case all
        case due
        case frequent
        case pinned
        case mastered
        case nouns
        case verbs
        case adjectives
        case phrases

        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: return "All"
            case .due: return "Due"
            case .frequent: return "Frequent"
            case .pinned: return "Pinned"
            case .mastered: return "Mastered"
            case .nouns: return "Nouns"
            case .verbs: return "Verbs"
            case .adjectives: return "Adj"
            case .phrases: return "Phrases"
            }
        }
    }

    private enum PracticeSheet: Identifiable {
        case quickQuiz([SavedVocabWord])
        case activeRecall([SavedVocabWord])
        case audioLoop([SavedVocabWord])

        var id: String {
            switch self {
            case .quickQuiz: return "quick_quiz"
            case .activeRecall: return "active_recall"
            case .audioLoop: return "audio_loop"
            }
        }
    }

    @State private var selectedFilter: WordFilter = .all
    @State private var expandedWordId: String?
    @State private var activePractice: PracticeSheet?

    private var filteredWords: [SavedVocabWord] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return vocab.words.filter { word in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all: matchesFilter = true
            case .due: matchesFilter = word.isDueForReview
            case .frequent: matchesFilter = word.isFrequentlyForgotten
            case .pinned: matchesFilter = word.isPinned
            case .mastered: matchesFilter = word.masteryStage == .mastered
            case .nouns: matchesFilter = word.posCategory == .noun
            case .verbs: matchesFilter = word.posCategory == .verb
            case .adjectives: matchesFilter = word.posCategory == .adjective
            case .phrases: matchesFilter = word.posCategory == .phrase
            }
            guard matchesFilter else { return false }
            if q.isEmpty { return true }
            return word.displayFrench.matchesQuery(q)
                || word.headword.matchesQuery(q)
                || word.meaningVi.matchesQuery(q)
                || (word.contextUnitCode?.matchesQuery(q) ?? false)
                || (word.exampleFr?.matchesQuery(q) ?? false)
        }
    }

    /// Best deck to launch when user taps Quiz / Recall / Audio Loop
    private var practicePool: [SavedVocabWord] {
        if !filteredWords.isEmpty {
            return filteredWords
        }
        return vocab.dueWords.isEmpty ? vocab.words : vocab.dueWords
    }

    var body: some View {
        ResettableScrollView(trigger: "\(selectedFilter.rawValue)|\(searchQuery.isEmpty)") {
            VStack(alignment: .leading, spacing: 14) {
                if vocab.words.isEmpty {
                    emptyNotebookCard
                } else {
                    masteryAndLaunchHub

                    FilterPillStrip(
                        selection: $selectedFilter,
                        items: WordFilter.allCases.map { f in
                            FilterPillItem(value: f, label: f.label)
                        }
                    )

                    if filteredWords.isEmpty {
                        EmptyDashedState(
                            icon: "magnifyingglass",
                            title: "No words in this filter",
                            ctaTitle: "Show All",
                            onCTA: { selectedFilter = .all }
                        )
                    } else {
                        wordbookList
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Color.clear)
        .presentExercise(item: $activePractice) { sheet in
            switch sheet {
            case .quickQuiz(let words):
                VocabQuickQuizView(words: words)
            case .activeRecall(let words):
                VocabActiveRecallView(words: words)
            case .audioLoop(let words):
                VocabAudioLoopView(words: words)
            }
        }
    }

    // MARK: - Mastery Progress & 3-Mode Launch Hub

    private var masteryAndLaunchHub: some View {
        let total = max(1, vocab.words.count)
        let masteredFrac = Double(vocab.masteredCount) / Double(total)
        let learningFrac = Double(vocab.learningCount) / Double(total)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("My Vocabulary")
                        .font(AppTheme.FontStyle.cardTitle)
                        .foregroundStyle(AppTheme.textPrimary)
                    HStack(spacing: 10) {
                        statDot(color: AppTheme.danger, text: "\(vocab.dueCount) due")
                        statDot(color: AppTheme.warning, text: "\(vocab.learningCount) learning")
                        statDot(color: AppTheme.success, text: "\(vocab.masteredCount) mastered")
                    }
                }
                Spacer()
                Text("\(vocab.words.count)")
                    .font(.system(size: 16, weight: .heavy).monospacedDigit())
                    .foregroundStyle(AppTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(AppTheme.subtleBg))
            }

            MultiSegmentProgressBar(
                primaryFraction: masteredFrac,
                secondaryFraction: learningFrac,
                height: 6
            )

            // 3 Dedicated Study Launchers (icon-only compact bar)
            HStack(spacing: 8) {
                launchModeButton(
                    label: "Quick Quiz",
                    icon: "bolt.fill",
                    palette: .blue
                ) {
                    launchPractice(.quickQuiz(prioritizedPracticeDeck(limit: 10)))
                }

                launchModeButton(
                    label: "Recall & Type",
                    icon: "pencil.and.outline",
                    palette: .emerald
                ) {
                    let due = filteredWords.filter(\.isDueForReview)
                    launchPractice(.activeRecall(due.isEmpty ? practicePool : due))
                }

                launchModeButton(
                    label: "Audio Loop",
                    icon: "headphones",
                    palette: .violet
                ) {
                    launchPractice(.audioLoop(practicePool))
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
                .stroke(AppTheme.border, lineWidth: 1)
        )
    }

    private func statDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    private func launchModeButton(
        label: String,
        icon: String,
        palette: DomainPalette,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(palette.text)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(palette.softBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    private func prioritizedPracticeDeck(limit: Int) -> [SavedVocabWord] {
        let base = practicePool
        let ordered = base.sorted { lhs, rhs in
            if lhs.isDueForReview != rhs.isDueForReview { return lhs.isDueForReview }
            if lhs.isFrequentlyForgotten != rhs.isFrequentlyForgotten { return lhs.isFrequentlyForgotten }
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.lastLookedUpAt > rhs.lastLookedUpAt
        }
        return Array(ordered.prefix(limit))
    }

    private func launchPractice(_ sheet: PracticeSheet) {
        speech.stop()
        activePractice = sheet
    }

    // MARK: - Color-Coded Personal Wordbook List

    private var wordbookList: some View {
        LazyVStack(spacing: 9) {
            ForEach(filteredWords) { word in
                wordCard(word)
            }
        }
    }

    private func wordCard(_ word: SavedVocabWord) -> some View {
        let palette = word.genderPalette
        let isExpanded = expandedWordId == word.id
        let isMastered = word.masteryStage == .mastered
        let schedule = scheduleBadge(for: word)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                // Gender / POS color rail
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(palette.solid)
                    .frame(width: 4)
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        SelectableFrenchText(
                            text: word.displayFrench,
                            fontSize: 15.5,
                            weight: .bold,
                            color: AppTheme.textPrimary,
                            onSingleTap: {
                                withAnimation(AppTheme.Motion.spring) {
                                    expandedWordId = isExpanded ? nil : word.id
                                }
                            }
                        )

                        if let g = word.gender, !g.isEmpty {
                            Text(g)
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(palette.text)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.softBg))
                        }
                    }

                    // Compact Smart Metadata Chips (IPA · Context Unit · Lookup Count · Schedule)
                    HStack(spacing: 6) {
                        if let ipa = word.ipa, !ipa.isEmpty {
                            Text(ipa)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(AppTheme.textMuted)
                                .lineLimit(1)
                        }

                        if let unitCode = word.contextUnitCode, !unitCode.isEmpty {
                            Text(unitCode)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(DomainPalette.blue.text)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(DomainPalette.blue.softBg))
                        }

                        if word.lookupCount >= 2 {
                            Text("\(word.lookupCount)×")
                                .font(.system(size: 9.5, weight: .heavy).monospacedDigit())
                                .foregroundStyle(DomainPalette.orange.text)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(DomainPalette.orange.softBg))
                        }

                        Text(schedule.label)
                            .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(schedule.palette.text)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(schedule.palette.softBg))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(AppTheme.Motion.spring) {
                        expandedWordId = isExpanded ? nil : word.id
                    }
                }

                // Quick Actions (Listen + Pin)
                HStack(spacing: 5) {
                    IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 30) {
                        speech.speakFrench(word.displayFrench, slow: settings.slowSpeechDefault)
                    }

                    IconActionButton(
                        systemName: word.isPinned ? "star.fill" : "star",
                        label: word.isPinned ? "Unpin" : "Pin word",
                        isActive: word.isPinned,
                        size: 30
                    ) {
                        withAnimation(AppTheme.Motion.quick) {
                            vocab.togglePin(wordId: word.id)
                        }
                    }
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    Rectangle().fill(AppTheme.divider).frame(height: 1)

                    Text(word.meaningVi)
                        .font(AppTheme.FontStyle.bodyMedium)
                        .foregroundStyle(AppTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let forms = word.formsNote, !forms.isEmpty {
                        SelectableFrenchText(
                            text: forms,
                            fontSize: 12,
                            weight: .regular,
                            color: DomainPalette.amber.text
                        )
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                .fill(DomainPalette.amber.softBg)
                        )
                    }

                    if let exFr = word.exampleFr, !exFr.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                SelectableFrenchText(
                                    text: exFr,
                                    fontSize: 12.5,
                                    weight: .semibold,
                                    color: AppTheme.textPrimary
                                )
                                if let exVi = word.exampleVi, !exVi.isEmpty {
                                    Text(exVi)
                                        .font(AppTheme.FontStyle.micro)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                            Spacer(minLength: 4)
                            IconActionButton(systemName: "play.fill", label: "Listen to example", size: 28) {
                                speech.speakFrench(exFr, slow: settings.slowSpeechDefault)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Text(wordStatsSummary(word))
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(AppTheme.textSubtle)
                            .lineLimit(1)

                        Spacer()

                        Button {
                            launchPractice(.activeRecall([word]))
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

                        Button {
                            withAnimation(AppTheme.Motion.quick) {
                                vocab.toggleMastered(wordId: word.id)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: isMastered ? "arrow.uturn.backward" : "checkmark.circle")
                                    .font(.system(size: 10.5, weight: .bold))
                                Text(isMastered ? "Learning" : "Mastered")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .foregroundStyle(isMastered ? AppTheme.textMuted : DomainPalette.emerald.text)
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .background(Capsule().fill(isMastered ? AppTheme.subtleBg : DomainPalette.emerald.softBg))
                            .overlay(Capsule().stroke(isMastered ? AppTheme.border : DomainPalette.emerald.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        IconActionButton(
                            systemName: "trash",
                            label: "Delete word",
                            isDestructive: true,
                            size: 28
                        ) {
                            deleteWordWithUndo(word)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(
                    word.isPinned
                        ? palette.border
                        : (word.isDueForReview ? DomainPalette.rose.border.opacity(0.65) : AppTheme.border),
                    lineWidth: word.isPinned ? 1.3 : 1
                )
        )
    }

    private func scheduleBadge(for word: SavedVocabWord) -> (label: String, palette: DomainPalette) {
        if word.isManuallyMastered || word.masteryStage == .mastered {
            return ("Mastered", .emerald)
        }
        let delta = word.nextReviewDate.timeIntervalSinceNow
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
        if days >= 14 {
            return ("In \(days)d", .emerald)
        }
        return ("In \(days)d", .blue)
    }

    private func wordStatsSummary(_ word: SavedVocabWord) -> String {
        var parts: [String] = []
        if word.repetitions > 0 {
            parts.append("\(word.repetitions) streak")
        } else {
            parts.append("New")
        }
        if word.lapses > 0 {
            parts.append("\(word.lapses) \(word.lapses == 1 ? "lapse" : "lapses")")
        }
        if word.intervalDays > 0 {
            parts.append("\(word.intervalDays)d int")
        }
        return parts.joined(separator: " · ")
    }

    private func deleteWordWithUndo(_ word: SavedVocabWord) {
        guard let removed = vocab.removeWord(wordId: word.id) else { return }
        if expandedWordId == word.id {
            expandedWordId = nil
        }
        toast.show("Removed « \(removed.displayFrench) »", undoLabel: "Undo") {
            withAnimation(AppTheme.Motion.spring) {
                vocab.restoreWord(removed)
            }
        }
    }

    // MARK: - Empty Notebook State

    private var emptyNotebookCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "character.book.closed.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppTheme.accent)
                .frame(width: 56, height: 56)
                .background(Circle().fill(AppTheme.selectedBg))

            VStack(spacing: 5) {
                Text("Your wordbook is empty")
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("Every word you look up in the Fr·Vi dictionary is automatically saved here with gender, IPA, and SM-2 spaced repetition.")
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(AppTheme.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
    }
}
