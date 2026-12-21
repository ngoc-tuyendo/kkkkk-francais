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
        .accessibilityLabel("Từ điển dịch nhanh Pháp - Việt")
        .help("Tra từ & dịch nhanh Pháp ↔ Việt (kéo thả bất kỳ đâu)")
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
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings
    @Environment(ToastCenter.self) private var toast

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
        return .auto
    }()
    @State private var aiResult: DictionaryEntry?
    @State private var showKeyInput: Bool = false
    @State private var tempApiKey: String = ""
    @FocusState private var isInputFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var localMatches: [DictionaryEntry] {
        dictionary.searchLocal(query: trimmedQuery, direction: direction, limit: 15)
    }

    private var searchPlaceholder: String {
        switch direction {
        case .auto: return "Nhập từ/câu Pháp hoặc tiếng Việt..."
        case .frToVi: return "Nhập từ, động từ chia hoặc câu tiếng Pháp..."
        case .viToFr: return "Nhập từ hoặc câu tiếng Việt cần dịch sang Pháp..."
        }
    }

    private var sampleQueries: [String] {
        switch direction {
        case .auto: return ["voiture", "boulangerie", "prendrons", "bánh mì", "bệnh viện", "avoir faim"]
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
                        Text("Từ điển nhanh Fr ↔ Vi")
                            .font(AppTheme.FontStyle.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("\(dictionary.offlineEntryCount.formatted()) từ Fr–Vi offline · \(dictionary.cachedAIEntries.count) cache AI")
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textMuted)
                            .monospacedDigit()
                    }
                }
                Spacer()
                IconActionButton(systemName: "xmark", label: "Đóng từ điển", size: 30) {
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
            ScrollView {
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
                                Text("KẾT QUẢ GEMINI AI (ĐÃ LƯU OFFLINE)")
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
                                Text("TRA NHANH OFFLINE (\(filteredLocal.count))")
                                    .font(AppTheme.FontStyle.microHeader)
                                    .foregroundStyle(AppTheme.textMuted)
                                ForEach(filteredLocal) { entry in
                                    entryCard(entry, isHighlightedAI: false)
                                }
                            }
                        } else if aiResult == nil && !dictionary.isTranslatingAI {
                            VStack(spacing: 8) {
                                Text("Chưa có « \(trimmedQuery) » trong từ điển offline.")
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .foregroundStyle(AppTheme.textMuted)
                                Text("Bấm nút « Dịch bằng Gemini AI » ở trên để dịch câu, phân tích giống/động từ và tự động lưu offline.")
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
        .preferredColorScheme(settings.theme.colorScheme)
        .onAppear {
            isInputFocused = true
        }
    }

    // MARK: - Subviews

    private var emptyPromptSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !dictionary.recentQueries.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("TRA GẦN ĐÂY")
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
                Text("GỢI Ý TRA NHANH A1")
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
                    Text(dictionary.isTranslatingAI ? "Đang dịch bằng Gemini..." : "Dịch & giải thích bằng Gemini AI")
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
                IconActionButton(systemName: "key.fill", label: "Nhập Gemini API Key", isActive: showKeyInput, size: 36) {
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
                Text("Bật dịch câu thông minh Gemini AI")
                    .font(AppTheme.FontStyle.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("Từ điển offline đang sẵn sàng. Thêm Gemini API Key để dịch câu dài & giải thích ngữ pháp.")
                    .font(AppTheme.FontStyle.micro)
                    .foregroundStyle(AppTheme.textMuted)
            }
            Spacer()
            Button {
                tempApiKey = settings.geminiApiKey
                showKeyInput.toggle()
            } label: {
                Text("Nhập Key")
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
            Text("GEMINI API KEY (LƯU TRÊN MÁY CÁ NHÂN)")
                .font(AppTheme.FontStyle.microHeader)
                .foregroundStyle(DomainPalette.violet.text)

            SecureField("Dán GEMINI_API_KEY...", text: $tempApiKey)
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
                OutlineButton(title: "Hủy", compact: true) {
                    showKeyInput = false
                }
                PrimaryCTAButton(title: "Lưu Key & Dịch", icon: "checkmark", tint: DomainPalette.violet.solid, compact: true) {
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
        let srsId = "dict_srs_\(DictionaryMatcher.normalize(entry.headword).replacingOccurrences(of: " ", with: "_"))"
        let alreadyInSRS = srsCards.contains(where: { $0.itemId == srsId })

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
                    IconActionButton(systemName: "speaker.wave.2", label: "Nghe phát âm", size: 32) {
                        speech.speakFrench(entry.displayFrench, slow: settings.slowSpeechDefault)
                    }

                    IconActionButton(
                        systemName: alreadyInSRS ? "checkmark.circle.fill" : "plus.circle",
                        label: alreadyInSRS ? "Đã lưu trong Révision" : "Lưu vào Révision (SRS)",
                        isActive: alreadyInSRS,
                        size: 32
                    ) {
                        saveEntryToSRS(entry, srsId: srsId)
                    }
                }
            }

            Text(entry.meaningVi)
                .font(AppTheme.FontStyle.bodyMedium)
                .foregroundStyle(AppTheme.textPrimary)

            if let forms = entry.formsNote, !forms.isEmpty {
                Text(forms)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(DomainPalette.amber.text)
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
                        Text(exFr)
                            .font(AppTheme.FontStyle.caption)
                            .fontWeight(.semibold)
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
                withAnimation(AppTheme.Motion.spring) {
                    aiResult = entry
                }
            }
        }
    }

    private func saveEntryToSRS(_ entry: DictionaryEntry, srsId: String) {
        if srsCards.contains(where: { $0.itemId == srsId }) {
            toast.show("« \(entry.displayFrench) » đã có trong Révision")
            return
        }
        let explanation = [entry.meaningVi, entry.formsNote].compactMap { $0 }.joined(separator: " · ")
        let card = SRSCardRecord(
            itemId: srsId,
            levelId: "a1",
            unitId: "a1_u01",
            exerciseId: "dictionary_quick",
            grammarTag: "vocabulary_\(entry.partOfSpeech)",
            promptFr: "\(entry.meaningVi) (\(entry.partOfSpeech))",
            expectedAnswer: entry.displayFrench,
            explanationVi: explanation,
            nextReviewDate: Date()
        )
        modelContext.insert(card)
        try? modelContext.save()
        toast.show("Đã thêm « \(entry.displayFrench) » vào Révision (SRS)")
    }
}
