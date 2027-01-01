import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

// MARK: - Draggable Floating Dictionary Bubble (AssistiveTouch-style snap-to-edge)

struct FloatingDictionaryOverlay: View {
    @Environment(AppSettingsStore.self) private var settings

    @State private var isOnRightEdge: Bool = UserDefaults.standard.object(forKey: "dict_fab_right") as? Bool ?? true
    @State private var yFraction: CGFloat = {
        let saved = UserDefaults.standard.double(forKey: "dict_fab_y")
        return saved > 0.05 && saved < 0.92 ? CGFloat(saved) : 0.72
    }()

    @State private var dragDelta: CGSize = .zero
    @State private var isDragging: Bool = false
    @State private var isDimmed: Bool = false
    @State private var showSheet: Bool = false
    @State private var dimTask: Task<Void, Never>?

    private let bubbleSize: CGFloat = 50
    private let edgeInset: CGFloat = 12
    private let topSafeMargin: CGFloat = 72
    private let bottomSafeMargin: CGFloat = 86

    var body: some View {
        if settings.showFloatingDictionary {
            GeometryReader { geo in
                let size = geo.size
                let minX = edgeInset + bubbleSize / 2
                let maxX = max(minX, size.width - edgeInset - bubbleSize / 2)
                let minY = topSafeMargin + bubbleSize / 2
                let maxY = max(minY, size.height - bottomSafeMargin - bubbleSize / 2)

                let baseX = isOnRightEdge ? maxX : minX
                let baseY = minY + (maxY - minY) * yFraction

                let currentX = min(maxX, max(minX, baseX + dragDelta.width))
                let currentY = min(maxY, max(minY, baseY + dragDelta.height))

                bubbleButton
                    .position(x: currentX, y: currentY)
                    .opacity(isDragging || showSheet ? 1.0 : (isDimmed ? 0.62 : 0.95))
                    .scaleEffect(isDragging ? 1.08 : 1.0)
                    .gesture(
                        DragGesture(minimumDistance: 3)
                            .onChanged { value in
                                cancelDimTimer()
                                if !isDragging {
                                    withAnimation(AppTheme.Motion.quick) {
                                        isDragging = true
                                    }
                                }
                                dragDelta = value.translation
                            }
                            .onEnded { value in
                                let finalX = baseX + value.translation.width
                                let finalY = min(maxY, max(minY, baseY + value.translation.height))
                                let snapRight = finalX >= size.width / 2
                                let newFraction = (maxY > minY) ? (finalY - minY) / (maxY - minY) : 0.72

                                withAnimation(AppTheme.Motion.spring) {
                                    isOnRightEdge = snapRight
                                    yFraction = min(1, max(0, newFraction))
                                    dragDelta = .zero
                                    isDragging = false
                                }
                                UserDefaults.standard.set(snapRight, forKey: "dict_fab_right")
                                UserDefaults.standard.set(Double(yFraction), forKey: "dict_fab_y")
                                scheduleDimTimer()
                            }
                    )
                    .onAppear {
                        scheduleDimTimer()
                    }
                    .onDisappear {
                        cancelDimTimer()
                    }
            }
            .sheet(isPresented: $showSheet, onDismiss: {
                scheduleDimTimer()
            }) {
                QuickDictionarySheetView()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    #if os(macOS)
                    .frame(minWidth: 400, idealWidth: 430, minHeight: 540, idealHeight: 620)
                    #endif
            }
        }
    }

    private var bubbleButton: some View {
        Button {
            guard !isDragging else { return }
            cancelDimTimer()
            isDimmed = false
            showSheet = true
        } label: {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [AppTheme.accent, DomainPalette.violet.solid],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: bubbleSize, height: bubbleSize)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.35), lineWidth: 1.2)
                    )
                    .shadow(color: AppTheme.accent.opacity(0.35), radius: 10, x: 0, y: 4)

                VStack(spacing: 1) {
                    Image(systemName: "character.book.closed.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Fr·Vi")
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Quick Translation (Fr–Vi)")
        .help("Drag anywhere for quick Fr ↔ Vi lookup")
    }

    private func scheduleDimTimer() {
        cancelDimTimer()
        dimTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled, !isDragging, !showSheet else { return }
            withAnimation(.easeOut(duration: 0.35)) {
                isDimmed = true
            }
        }
    }

    private func cancelDimTimer() {
        dimTask?.cancel()
        dimTask = nil
        isDimmed = false
    }
}

// MARK: - Quick Dictionary Popup Sheet (Hybrid Offline + Gemini AI)

struct QuickDictionarySheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DictionaryService.self) private var dictionary
    @Environment(VocabularyStore.self) private var vocab
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var srsCards: [SRSCardRecord] { modelContext.srsCards }
    #else
    @Environment(\.modelContext) private var modelContext
    @Query private var srsCards: [SRSCardRecord]
    #endif

    @State private var query: String = ""
    @State private var direction: DictionaryDirection = {
        if let raw = UserDefaults.standard.string(forKey: "dict_search_direction"),
           let saved = DictionaryDirection(rawValue: raw) {
            return saved
        }
        return .frToVi
    }()
    @State private var aiResult: DictionaryEntry?
    @State private var showKeyInput: Bool = false
    @State private var tempApiKey: String = ""
    @State private var manuallyUnsavedIds: Set<String> = []
    @State private var sheetToast = ToastCenter()
    @FocusState private var isInputFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var localMatches: [DictionaryEntry] {
        dictionary.searchLocal(query: trimmedQuery, direction: direction, limit: 15)
    }

    private var searchPlaceholder: String {
        switch direction {
        case .frToVi: return "Search French word, verb, or sentence..."
        case .viToFr: return "Search Vietnamese word or sentence..."
        }
    }

    private var sampleQueries: [String] {
        switch direction {
        case .frToVi: return ["boulangerie", "prendrons", "chevaux", "gentille", "parapluie", "chocolat"]
        case .viToFr: return ["bánh mì", "ô tô", "bệnh viện", "con ngựa", "cái bàn", "trường học"]
        }
    }

    private var hasExactLocalMatch: Bool {
        let norm = DictionaryMatcher.stripLeadingArticle(DictionaryMatcher.normalize(trimmedQuery))
        return localMatches.contains { DictionaryMatcher.normalize($0.headword) == norm }
    }

    private var resolvedKey: String? {
        dictionary.resolvedAPIKey(userConfiguredKey: settings.geminiApiKey)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "character.book.closed.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppTheme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Translation")
                            .font(AppTheme.FontStyle.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("\(dictionary.offlineEntryCount.formatted()) offline words · \(dictionary.cachedAIEntries.count) AI cached")
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textMuted)
                            .monospacedDigit()
                    }
                }
                Spacer()
                IconActionButton(systemName: "xmark", label: "Close", size: 30) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(AppTheme.cardBg)

            Rectangle().fill(AppTheme.divider).frame(height: 1)

            // Direction Selector + Search Box + French Accent Bar
            VStack(spacing: 8) {
                SegmentedPillControl(
                    selection: Binding(
                        get: { direction },
                        set: { newDir in
                            direction = newDir
                            aiResult = nil
                            UserDefaults.standard.set(newDir.rawValue, forKey: "dict_search_direction")
                        }
                    ),
                    options: DictionaryDirection.allCases.map {
                        SegmentedPillOption(value: $0, title: $0.label)
                    }
                )

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppTheme.textMuted)

                    TextField(searchPlaceholder, text: $query)
                        .font(AppTheme.FontStyle.bodyMedium)
                        .foregroundStyle(AppTheme.textPrimary)
                        .disableAutocapitalization()
                        .autocorrectionDisabled()
                        .textFieldStyle(.plain)
                        .focused($isInputFocused)
                        .onSubmit {
                            handleSubmit()
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                            aiResult = nil
                            dictionary.aiErrorMessage = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(AppTheme.textSubtle)
                        }
                        .buttonStyle(.plain)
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
                        .stroke(isInputFocused ? AppTheme.selectedBorder : AppTheme.inputBorder, lineWidth: isInputFocused ? 1.5 : 1)
                )

                if direction != .viToFr {
                    FrenchAccentBar { ch in
                        query += ch
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(AppTheme.cardBg)

            Rectangle().fill(AppTheme.divider).frame(height: 1)

            // Results Body
            ResettableScrollView(trigger: "\(direction.rawValue)|\(trimmedQuery)|\(dictionary.cachedAIEntries.first?.id ?? "")") {
                VStack(alignment: .leading, spacing: 12) {
                    if trimmedQuery.isEmpty {
                        emptyPromptSection
                    } else {
                        aiLookupActionBar

                        if let err = dictionary.aiErrorMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(DomainPalette.rose.solid)
                                Text(err)
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(DomainPalette.rose.text)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(DomainPalette.rose.softBg)
                            )
                        }

                        if showKeyInput {
                            inlineApiKeySetupCard
                        }

                        if let aiEntry = aiResult {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("GEMINI AI (CACHED)")
                                    .font(AppTheme.FontStyle.microHeader)
                                    .foregroundStyle(DomainPalette.violet.text)
                                entryCard(aiEntry, isHighlightedAI: true)
                            }
                        }

                        let filteredLocal = localMatches.filter { item in
                            guard let ai = aiResult else { return true }
                            return DictionaryMatcher.normalize(item.headword) != DictionaryMatcher.normalize(ai.headword)
                        }

                        if !filteredLocal.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("OFFLINE (\(filteredLocal.count))")
                                    .font(AppTheme.FontStyle.microHeader)
                                    .foregroundStyle(AppTheme.textMuted)
                                ForEach(filteredLocal) { entry in
                                    entryCard(entry, isHighlightedAI: false)
                                }
                            }
                        } else if aiResult == nil && !dictionary.isTranslatingAI {
                            VStack(spacing: 8) {
                                Text("No offline match for « \(trimmedQuery) ».")
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .foregroundStyle(AppTheme.textMuted)
                                Text("Tap « Translate with Gemini » above to translate and save offline.")
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(AppTheme.textSubtle)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(20)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(AppTheme.nestedBg)
                            )
                        }
                    }
                }
                .padding(16)
            }
            .background(AppTheme.pageBg)
        }
        .background(AppTheme.pageBg)
        .overlay(alignment: .bottom) {
            ToastOverlay()
                .environment(sheetToast)
                .padding(.bottom, 12)
        }
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            speech.stop()
            dismiss()
        }
        .onAppear {
            isInputFocused = true
        }
    }

    // MARK: - Subviews

    private var emptyPromptSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !dictionary.recentQueries.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("RECENT")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)

                    FlowChipLayout(spacing: 6) {
                        ForEach(dictionary.recentQueries, id: \.self) { recent in
                            Button {
                                query = recent
                                aiResult = nil
                            } label: {
                                Text(recent)
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(AppTheme.textBody)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(AppTheme.cardBg))
                                    .overlay(Capsule().stroke(AppTheme.border, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("QUICK A1")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                FlowChipLayout(spacing: 6) {
                    ForEach(sampleQueries, id: \.self) { sample in
                        Button {
                            query = sample
                            aiResult = nil
                        } label: {
                            Text(sample)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(DomainPalette.blue.text)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(DomainPalette.blue.softBg))
                                .overlay(Capsule().stroke(DomainPalette.blue.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if resolvedKey == nil {
                inlineApiKeyBanner
            }
        }
    }

    private var aiLookupActionBar: some View {
        HStack(spacing: 8) {
            Button {
                triggerGeminiLookup()
            } label: {
                HStack(spacing: 7) {
                    if dictionary.isTranslatingAI {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .bold))
                    }
                    Text(dictionary.isTranslatingAI ? "Translating..." : "Translate with Gemini")
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .fill(DomainPalette.violet.solid)
                )
            }
            .buttonStyle(.plain)
            .disabled(dictionary.isTranslatingAI)

            if resolvedKey == nil {
                IconActionButton(systemName: "key.fill", label: "Set Gemini API Key", isActive: showKeyInput, size: 36) {
                    tempApiKey = settings.geminiApiKey
                    showKeyInput.toggle()
                }
            }
        }
    }

    private var inlineApiKeyBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DomainPalette.violet.solid)
            VStack(alignment: .leading, spacing: 2) {
                Text("Enable Gemini AI")
                    .font(AppTheme.FontStyle.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("Offline dictionary is ready. Add a Gemini API Key for full sentences & grammar notes.")
                    .font(AppTheme.FontStyle.micro)
                    .foregroundStyle(AppTheme.textMuted)
            }
            Spacer()
            Button {
                tempApiKey = settings.geminiApiKey
                showKeyInput.toggle()
            } label: {
                Text("Set Key")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(DomainPalette.violet.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(DomainPalette.violet.softBg))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(DomainPalette.violet.border, lineWidth: 1)
        )
    }

    private var inlineApiKeySetupCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("GEMINI API KEY (SAVED LOCALLY)")
                .font(AppTheme.FontStyle.microHeader)
                .foregroundStyle(DomainPalette.violet.text)

            SecureField("Paste GEMINI_API_KEY...", text: $tempApiKey)
                .font(AppTheme.FontStyle.body)
                .textFieldStyle(.plain)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .fill(AppTheme.inputBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .stroke(AppTheme.inputBorder, lineWidth: 1)
                )

            HStack(spacing: 8) {
                OutlineButton(title: "Cancel", compact: true) {
                    showKeyInput = false
                }
                PrimaryCTAButton(title: "Save & Translate", icon: "checkmark", tint: DomainPalette.violet.solid, compact: true) {
                    settings.geminiApiKey = tempApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    showKeyInput = false
                    if !trimmedQuery.isEmpty {
                        triggerGeminiLookup()
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(DomainPalette.violet.border, lineWidth: 1)
        )
    }

    private func entryCard(_ entry: DictionaryEntry, isHighlightedAI: Bool) -> some View {
        let isAI = entry.source == "gemini"
        let badgePalette: DomainPalette = isAI ? .violet : .emerald
        let alreadyInVocab = vocab.contains(entry)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(entry.displayFrench)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppTheme.textPrimary)

                        if let gender = entry.gender {
                            Text(gender)
                                .font(.system(size: 10.5, weight: .heavy))
                                .foregroundStyle(gender.contains("f") && !gender.contains("m") ? DomainPalette.rose.text : DomainPalette.blue.text)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule().fill(gender.contains("f") && !gender.contains("m") ? DomainPalette.rose.softBg : DomainPalette.blue.softBg)
                                )
                        }

                        Text(entry.partOfSpeech)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AppTheme.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(AppTheme.subtleBg))
                    }

                    HStack(spacing: 8) {
                        if let ipa = entry.ipa {
                            Text(ipa)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Text(isAI ? "AI CACHE" : "OFFLINE")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(badgePalette.text)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(badgePalette.softBg))
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 32) {
                        autoSaveIfAllowed(entry)
                        speech.speakFrench(entry.displayFrench, slow: settings.slowSpeechDefault)
                    }

                    IconActionButton(
                        systemName: alreadyInVocab ? "bookmark.fill" : "bookmark",
                        label: alreadyInVocab ? "Remove from Vocab" : "Save to Vocab",
                        isActive: alreadyInVocab,
                        size: 32
                    ) {
                        toggleEntryInVocab(entry)
                    }
                }
            }

            Text(entry.meaningVi)
                .font(AppTheme.FontStyle.bodyMedium)
                .foregroundStyle(AppTheme.textPrimary)

            if let forms = entry.formsNote, !forms.isEmpty {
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

            if let exFr = entry.exampleFr {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        SelectableFrenchText(
                            text: exFr,
                            fontSize: 12,
                            weight: .semibold,
                            color: AppTheme.textPrimary
                        )
                            .foregroundStyle(AppTheme.textBody)
                        if let exVi = entry.exampleVi {
                            Text(exVi)
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }
                    Spacer()
                    Button {
                        speech.speakFrench(exFr, slow: settings.slowSpeechDefault)
                    } label: {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(AppTheme.accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(isHighlightedAI ? DomainPalette.violet.border : AppTheme.border, lineWidth: isHighlightedAI ? 1.4 : 1)
        )
    }

    // MARK: - Actions

    private func handleSubmit() {
        guard !trimmedQuery.isEmpty else { return }
        dictionary.recordRecentQuery(trimmedQuery)
        if let exactHit = localMatches.first, hasExactLocalMatch {
            autoSaveIfAllowed(exactHit)
        }
        // If user typed a multi-word sentence or no exact offline match, auto-call Gemini if key is available
        if (!hasExactLocalMatch || trimmedQuery.contains(" ")) && resolvedKey != nil {
            triggerGeminiLookup()
        }
    }

    private func triggerGeminiLookup() {
        guard !trimmedQuery.isEmpty else { return }
        guard let key = resolvedKey else {
            tempApiKey = settings.geminiApiKey
            showKeyInput = true
            return
        }
        Task {
            if let entry = await dictionary.translateWithGemini(query: trimmedQuery, direction: direction, apiKey: key) {
                autoSaveIfAllowed(entry)
                withAnimation(AppTheme.Motion.spring) {
                    aiResult = entry
                }
            }
        }
    }

    private func autoSaveIfAllowed(_ entry: DictionaryEntry) {
        let wordId = SavedVocabWord.canonicalId(for: entry)
        guard !manuallyUnsavedIds.contains(wordId) else { return }
        withAnimation(AppTheme.Motion.quick) {
            _ = vocab.recordLookup(entry, contextUnitCode: settings.activeStudyUnitCode)
        }
    }

    private func toggleEntryInVocab(_ entry: DictionaryEntry) {
        let wordId = SavedVocabWord.canonicalId(for: entry)
        if vocab.contains(entry) {
            guard let removed = withAnimation(AppTheme.Motion.quick, {
                vocab.remove(entry)
            }) else { return }
            manuallyUnsavedIds.insert(wordId)
            sheetToast.show("Removed « \(entry.displayFrench) » from Vocab", undoLabel: "Undo") {
                manuallyUnsavedIds.remove(wordId)
                withAnimation(AppTheme.Motion.quick) {
                    vocab.restoreWord(removed)
                }
            }
        } else {
            manuallyUnsavedIds.remove(wordId)
            withAnimation(AppTheme.Motion.quick) {
                _ = vocab.recordLookup(
                    entry,
                    contextUnitCode: settings.activeStudyUnitCode
                )
            }
            sheetToast.show("Saved « \(entry.displayFrench) » to Vocab")
        }
    }
}
