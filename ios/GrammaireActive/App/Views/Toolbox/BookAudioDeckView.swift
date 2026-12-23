import SwiftUI
import GrammaireCore

struct BookAudioDeckView: View {
    @Environment(CurriculumStore.self) private var store
    @Environment(BookAudioPlayerService.self) private var audio
    @Environment(AppSettingsStore.self) private var settings

    let searchQuery: String

    // Tier 2: Module inside the selected CEFR book
    private enum ModuleFilter: Hashable {
        case all
        case module(String)
        case ipa
    }

    // Tier 3: Specific Unit inside the selected Module
    private enum UnitFilter: Hashable {
        case allInModule
        case unit(Int)
    }

    private enum ListDisplayMode: Hashable {
        case byTrack
        case flatCards
    }

    @State private var selectedModule: ModuleFilter = .all
    @State private var selectedUnit: UnitFilter = .allInModule
    @State private var exactChunksOnly: Bool = false
    @State private var displayMode: ListDisplayMode = .byTrack
    @State private var openTrackKey: String?
    @State private var cardDragOffset: CGFloat = 0

    // MARK: - Derived Multi-Level Hierarchy Data

    private var selectedLevel: CEFRLevel {
        settings.selectedAudioLevel
    }

    private var selectedManifest: LevelManifest? {
        store.manifest(for: selectedLevel)
    }

    private var selectedCatalog: CDTranscriptCatalog? {
        store.cdCatalog(for: selectedLevel)
    }

    private func trackCount(for level: CEFRLevel) -> Int {
        guard let cd = store.cdCatalog(for: level) else { return 0 }
        return cd.tracks.count + (cd.ipaAudio == nil ? 0 : 1)
    }

    private var levelCards: [AudioChunkCard] {
        guard let catalog = selectedCatalog else { return [] }
        return BookAudioDeckBuilder.buildCards(
            catalog: catalog,
            manifest: selectedManifest,
            loadedUnits: store.loadedUnits,
            ipaCatalog: store.ipaCatalog
        )
    }

    private var moduleScopedCards: [AudioChunkCard] {
        switch selectedModule {
        case .all:
            return levelCards
        case .module(let modId):
            return levelCards.filter { $0.moduleId == modId }
        case .ipa:
            return levelCards.filter(\.isIPATrack)
        }
    }

    private var hierarchyScopedCards: [AudioChunkCard] {
        switch selectedUnit {
        case .allInModule:
            return moduleScopedCards
        case .unit(let uNum):
            return moduleScopedCards.filter { $0.unitNumber == uNum }
        }
    }

    private var filteredCards: [AudioChunkCard] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return hierarchyScopedCards.filter { card in
            if exactChunksOnly && !card.isExactChunk {
                return false
            }
            if q.isEmpty { return true }
            return card.textFr.matchesQuery(q)
                || card.unitTitleFr.matchesQuery(q)
                || card.unitTitleVi.matchesQuery(q)
                || card.shortBadge.matchesQuery(q)
                || "u\(card.unitNumber)".matchesQuery(q)
                || "unite \(card.unitNumber)".matchesQuery(q)
                || "track \(card.trackNumber)".matchesQuery(q)
                || "cd \(card.trackNumber)".matchesQuery(q)
        }
    }

    private var syncedChunksInScopeCount: Int {
        hierarchyScopedCards.filter(\.isExactChunk).count
    }

    private var hasMixedChunkAndFullTracks: Bool {
        syncedChunksInScopeCount > 0 && syncedChunksInScopeCount < hierarchyScopedCards.count
    }

    // Tier 2 Filter Items: All + M1 · U1–6 ... + IPA
    private var moduleFilterItems: [FilterPillItem<ModuleFilter>] {
        var items: [FilterPillItem<ModuleFilter>] = [
            FilterPillItem(value: .all, label: "All")
        ]

        if let manifest = selectedManifest {
            for mod in manifest.modules.sorted(by: { $0.order < $1.order }) {
                let hasCards = levelCards.contains { $0.moduleId == mod.id }
                guard hasCards else { continue }
                let modUnits = manifest.unitsIndex
                    .filter { $0.moduleId == mod.id }
                    .map(\.unitNumber)
                let rangeSuffix: String = {
                    guard let lo = modUnits.min(), let hi = modUnits.max() else { return "" }
                    return lo == hi ? " · U\(lo)" : " · U\(lo)–\(hi)"
                }()
                items.append(
                    FilterPillItem(
                        value: .module(mod.id),
                        label: "M\(mod.order)\(rangeSuffix)"
                    )
                )
            }
        }

        if selectedCatalog?.ipaAudio != nil {
            items.append(
                FilterPillItem(
                    value: .ipa,
                    label: "IPA"
                )
            )
        }
        return items
    }

    // Tier 3 Unit numbers within selected Module (no "All" pill; tap active unit again to clear)
    private var moduleUnitNumbers: [Int] {
        guard case .module = selectedModule else { return [] }
        var seen = Set<Int>()
        for card in moduleScopedCards where card.unitNumber > 0 {
            seen.insert(card.unitNumber)
        }
        guard seen.count > 1 else { return [] }
        return seen.sorted()
    }

    private struct TrackGroup: Identifiable {
        let id: String
        let trackNumber: Int
        let unitNumber: Int
        let exerciseNumber: Int
        let moduleOrder: Int
        let unitTitleFr: String
        let trackDurationSec: Double
        let isExactChunk: Bool
        let isIPATrack: Bool
        let cards: [AudioChunkCard]
    }

    private var groupedTracks: [TrackGroup] {
        var order: [String] = []
        var bucket: [String: [AudioChunkCard]] = [:]
        for card in filteredCards {
            if bucket[card.trackKey] == nil {
                order.append(card.trackKey)
            }
            bucket[card.trackKey, default: []].append(card)
        }
        return order.compactMap { key in
            guard let items = bucket[key], let first = items.first else { return nil }
            return TrackGroup(
                id: key,
                trackNumber: first.trackNumber,
                unitNumber: first.unitNumber,
                exerciseNumber: first.exerciseNumber,
                moduleOrder: first.moduleOrder,
                unitTitleFr: first.unitTitleFr,
                trackDurationSec: first.trackDurationSec,
                isExactChunk: first.isExactChunk,
                isIPATrack: first.isIPATrack,
                cards: items
            )
        }
    }

    private var stageCard: AudioChunkCard? {
        if let current = audio.currentCard,
           current.cefr == selectedLevel,
           (audio.isPlaying || audio.isWaitingGap || filteredCards.contains(where: { $0.id == current.id })) {
            return current
        }
        return filteredCards.first ?? (audio.currentCard?.cefr == selectedLevel ? audio.currentCard : nil)
    }

    private var stageCardPositionText: String {
        guard let card = stageCard else { return "0/0" }
        if audio.currentCard?.id == card.id && !audio.deck.isEmpty {
            return "\(audio.currentIndex + 1)/\(audio.deck.count)"
        }
        if let idx = filteredCards.firstIndex(where: { $0.id == card.id }) {
            return "\(idx + 1)/\(filteredCards.count)"
        }
        return "1/\(max(1, filteredCards.count))"
    }

    // MARK: - Body (Pinned Top Stage + Independently Scrollable Playlist)

    var body: some View {
        VStack(spacing: 0) {
            // PINNED HEADER: Tier 1 Book Level Strip + Fixed Main Focus Card
            VStack(spacing: 8) {
                levelBookSelector

                if let card = stageCard, !levelCards.isEmpty {
                    activeCardStage(card)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 10)
            .background(AppTheme.barBg.opacity(0.65))

            if !levelCards.isEmpty {
                Rectangle()
                    .fill(AppTheme.border)
                    .frame(height: 1)
            }

            // SCROLLABLE PLAYLIST BELOW THE PINNED CARD
            ResettableScrollView(
                trigger: "\(selectedLevel.rawValue)|\(selectedModule)|\(selectedUnit)|\(exactChunksOnly)|\(displayMode)"
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    if levelCards.isEmpty {
                        comingSoonLevelCard
                    } else {
                        // Tier 2: Module Strip
                        FilterPillStrip(selection: $selectedModule, items: moduleFilterItems)

                        // Tier 3: Unit Strip (only when a multi-unit Module is selected; tap again to clear)
                        if !moduleUnitNumbers.isEmpty {
                            unitToggleStrip
                        }

                        if filteredCards.isEmpty {
                            EmptyDashedState(
                                icon: "magnifyingglass",
                                title: "No matching cards",
                                ctaTitle: exactChunksOnly ? "Show all" : "Reset",
                                onCTA: {
                                    if exactChunksOnly {
                                        exactChunksOnly = false
                                    } else {
                                        selectedModule = .all
                                        selectedUnit = .allInModule
                                    }
                                }
                            )
                        } else {
                            compactPlaylistToolbar

                            if displayMode == .byTrack {
                                tracksAccordionList
                            } else {
                                flatCardsList
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(Color.clear)
        }
        .onAppear {
            audio.prepareDeckIfIdle(filteredCards)
            if openTrackKey == nil {
                openTrackKey = (audio.currentCard?.cefr == selectedLevel ? audio.currentCard?.trackKey : nil)
                    ?? groupedTracks.first?.id
            }
        }
        .onChange(of: settings.selectedAudioLevel) { _, _ in
            selectedModule = .all
            selectedUnit = .allInModule
            exactChunksOnly = false
            audio.prepareDeckIfIdle(filteredCards)
            openTrackKey = groupedTracks.first?.id
        }
        .onChange(of: selectedModule) { _, _ in
            selectedUnit = .allInModule
            if exactChunksOnly && syncedChunksInScopeCount == 0 {
                exactChunksOnly = false
            }
            audio.prepareDeckIfIdle(filteredCards)
            openTrackKey = groupedTracks.first?.id
        }
        .onChange(of: selectedUnit) { _, _ in
            if exactChunksOnly && syncedChunksInScopeCount == 0 {
                exactChunksOnly = false
            }
            audio.prepareDeckIfIdle(filteredCards)
            openTrackKey = groupedTracks.first?.id
        }
        .onChange(of: exactChunksOnly) { _, _ in
            audio.prepareDeckIfIdle(filteredCards)
            openTrackKey = groupedTracks.first?.id
        }
        .onChange(of: audio.currentCard?.id) { _, _ in
            if let current = audio.currentCard, current.cefr == selectedLevel {
                withAnimation(AppTheme.Motion.spring) {
                    openTrackKey = current.trackKey
                }
            }
        }
    }

    // MARK: - Tier 3: Toggleable Unit Strip (No "All" Pill)

    private var unitToggleStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(moduleUnitNumbers, id: \.self) { uNum in
                        let isSelected = selectedUnit == .unit(uNum)
                        Button {
                            withAnimation(AppTheme.Motion.spring) {
                                if isSelected {
                                    selectedUnit = .allInModule
                                } else {
                                    selectedUnit = .unit(uNum)
                                }
                            }
                            if !isSelected {
                                Task { @MainActor in
                                    withAnimation(AppTheme.Motion.spring) {
                                        proxy.scrollTo(uNum, anchor: .center)
                                    }
                                }
                            }
                        } label: {
                            Text("U\(uNum)")
                                .font(AppTheme.FontStyle.control)
                                .lineLimit(1)
                                .padding(.horizontal, 11)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                        .fill(isSelected ? AppTheme.activePillBg : AppTheme.cardBg)
                                )
                                .foregroundStyle(isSelected ? AppTheme.activePillText : AppTheme.textMuted)
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                        .stroke(isSelected ? Color.clear : AppTheme.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .id(uNum)
                    }
                }
            }
            .onChange(of: selectedUnit) { _, newValue in
                if case .unit(let uNum) = newValue {
                    withAnimation(AppTheme.Motion.spring) {
                        proxy.scrollTo(uNum, anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Tier 1: Compact CEFR Book Strip (A1 · A2 · B1 · B2)

    private var levelBookSelector: some View {
        HStack(spacing: 6) {
            ForEach(CEFRLevel.allCases) { level in
                let isSelected = selectedLevel == level
                let palette = DomainPalette.forCEFR(level)
                let count = trackCount(for: level)
                let isAvailable = count > 0
                let isPlayingThisLevel = audio.currentCard?.cefr == level && (audio.isPlaying || audio.isWaitingGap)

                Button {
                    withAnimation(AppTheme.Motion.spring) {
                        settings.selectedAudioLevel = level
                    }
                } label: {
                    HStack(spacing: 4) {
                        if isPlayingThisLevel {
                            Image(systemName: "waveform")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(isSelected ? .white : palette.solid)
                        }
                        Text(level.rawValue)
                            .font(.system(size: 12, weight: .heavy))
                    }
                    .foregroundStyle(
                        isSelected
                            ? Color.white
                            : (isAvailable ? AppTheme.textPrimary : AppTheme.textSubtle)
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                            .fill(isSelected ? palette.solid : AppTheme.cardBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                            .stroke(
                                isSelected ? Color.clear : (isAvailable ? palette.border.opacity(0.8) : AppTheme.border),
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Book \(level.rawValue)")
            }
        }
    }

    // MARK: - Pinned Compact Focus Card Stage

    private func activeCardStage(_ card: AudioChunkCard) -> some View {
        let palette = DomainPalette.forModuleOrder(card.moduleOrder)
        let isCardActiveInEngine = (audio.currentCard?.id == card.id)
        let isThisPlaying = isCardActiveInEngine && (audio.isPlaying || audio.isWaitingGap)
        let progress = isCardActiveInEngine ? audio.chunkProgress : 0
        let elapsed = isCardActiveInEngine ? audio.chunkElapsedSec : 0
        let duration = isCardActiveInEngine ? audio.chunkDurationSec : card.durationSec
        let hideText = audio.blindListeningMode

        let compactTag = card.isIPATrack
            ? "CD \(card.trackNumber) · IPA"
            : "CD \(String(format: "%02d", card.trackNumber)) · U\(card.unitNumber)·\(card.exerciseNumber)"

        return VStack(alignment: .leading, spacing: 8) {
            // Row 1: Single-line metadata (CD/Unit + title + counter)
            HStack(spacing: 6) {
                Text(compactTag)
                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.softBg))

                Text(card.unitTitleFr)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.textBody)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(stageCardPositionText)
                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }

            // Row 2: French Transcript Surface (Tap to hide/reveal; double-tap word or drag-select phrase -> Speak)
            Group {
                if hideText {
                    HStack(spacing: 8) {
                        Image(systemName: "ear.and.waveform")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(palette.solid)
                        Text("Tap to reveal")
                            .font(AppTheme.FontStyle.control)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(AppTheme.Motion.quick) {
                            audio.blindListeningMode = false
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 24)
                            .onChanged { value in
                                if abs(value.translation.width) > abs(value.translation.height) {
                                    cardDragOffset = value.translation.width * 0.35
                                }
                            }
                            .onEnded { value in
                                let threshold: CGFloat = 55
                                withAnimation(AppTheme.Motion.spring) {
                                    cardDragOffset = 0
                                }
                                if value.translation.width < -threshold {
                                    advanceDeckForward()
                                } else if value.translation.width > threshold {
                                    advanceDeckBackward()
                                }
                            }
                    )
                } else if card.isExactChunk {
                    SelectableFrenchText(
                        text: card.textFr,
                        fontSize: 16.5,
                        weight: .bold,
                        color: AppTheme.textPrimary,
                        onSingleTap: {
                            withAnimation(AppTheme.Motion.quick) {
                                audio.blindListeningMode = true
                            }
                        }
                    )
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                } else {
                    ResettableScrollView(trigger: card.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(card.linesFr.enumerated()), id: \.offset) { idx, line in
                                HStack(alignment: .top, spacing: 5) {
                                    if card.linesFr.count > 1 && !card.isIPATrack {
                                        Text("\(idx + 1).")
                                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                                            .foregroundStyle(palette.text)
                                            .frame(width: 20, alignment: .trailing)
                                    }
                                    SelectableFrenchText(
                                        text: line,
                                        fontSize: 13.5,
                                        weight: .medium,
                                        color: AppTheme.textPrimary,
                                        onSingleTap: {
                                            withAnimation(AppTheme.Motion.quick) {
                                                audio.blindListeningMode = true
                                            }
                                        }
                                    )
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 92)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(isThisPlaying ? palette.softBg.opacity(0.6) : AppTheme.nestedBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(isThisPlaying ? palette.border : AppTheme.border, lineWidth: isThisPlaying ? 1.5 : 1)
            )
            .offset(x: cardDragOffset)

            // Row 3: Slim Scrubber + Compact Time / Active Repeat Badge
            VStack(spacing: 3) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(AppTheme.border)
                            .frame(height: 5)

                        Capsule()
                            .fill(isThisPlaying ? palette.solid : AppTheme.accent)
                            .frame(
                                width: max(progress > 0 ? 5 : 0, geo.size.width * min(1, max(0, progress))),
                                height: 5
                            )
                    }
                    .frame(height: 14)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard geo.size.width > 0 else { return }
                                let frac = Double(value.location.x / geo.size.width)
                                if !isCardActiveInEngine {
                                    audio.play(card: card, in: filteredCards)
                                }
                                audio.seek(toProgress: frac)
                            }
                    )
                }
                .frame(height: 14)

                HStack(spacing: 6) {
                    Text("\(AudioChunkCard.formatClock(elapsed)) / \(AudioChunkCard.formatClock(duration))")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)

                    Spacer()

                    if isCardActiveInEngine && audio.isWaitingGap {
                        Text("Pause \(audio.pauseGap.label)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(DomainPalette.amber.text)
                    } else if isCardActiveInEngine && audio.loopMode == .loopCard {
                        Text("∞ #\(audio.currentRepeatIteration)")
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(DomainPalette.violet.text)
                    } else if isCardActiveInEngine && audio.repeatPerCard.rawValue > 1 && audio.isPlaying {
                        Text("\(audio.currentRepeatIteration)/\(audio.repeatPerCard.rawValue)×")
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(palette.text)
                    } else if card.isExactChunk {
                        Text(card.chunkBadge)
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(AppTheme.textSubtle)
                    }
                }
            }

            // Row 4: Compact Transport Controls
            HStack(spacing: 12) {
                IconActionButton(
                    systemName: audio.loopMode.icon,
                    label: audio.loopMode.shortLabel,
                    isActive: audio.loopMode != .playOnce,
                    size: 34
                ) {
                    withAnimation(AppTheme.Motion.quick) {
                        audio.loopMode = audio.loopMode.next
                    }
                }

                Spacer()

                IconActionButton(
                    systemName: "backward.end.fill",
                    label: "Previous card",
                    size: 34
                ) {
                    advanceDeckBackward()
                }

                Button {
                    if isCardActiveInEngine {
                        audio.togglePlayPause(fallbackCards: filteredCards)
                    } else {
                        audio.play(card: card, in: filteredCards)
                    }
                } label: {
                    Image(systemName: isThisPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: isThisPlaying ? 0 : 1.5)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(isThisPlaying ? palette.solid : AppTheme.primaryCtaBg)
                        )
                        .shadow(color: (isThisPlaying ? palette.solid : AppTheme.primaryCtaBg).opacity(0.24), radius: 6, y: 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isThisPlaying ? "Pause audio" : "Play audio")

                IconActionButton(
                    systemName: "forward.end.fill",
                    label: "Next card",
                    size: 34
                ) {
                    advanceDeckForward()
                }

                Spacer()

                IconActionButton(
                    systemName: "gobackward",
                    label: "Replay card",
                    size: 34
                ) {
                    if isCardActiveInEngine {
                        audio.replayCurrentCard()
                    } else {
                        audio.play(card: card, in: filteredCards)
                    }
                }
            }

            // Row 5: Minimal 1-Tap Commute Pills (icon + value only)
            HStack(spacing: 6) {
                commutePill(
                    icon: "arrow.clockwise",
                    title: audio.repeatPerCard.label,
                    isActive: audio.repeatPerCard != .x1
                ) {
                    withAnimation(AppTheme.Motion.quick) {
                        audio.repeatPerCard = audio.repeatPerCard.next
                    }
                }

                commutePill(
                    icon: "gauge.with.needle",
                    title: audio.playbackRate.label,
                    isActive: audio.playbackRate != .normal
                ) {
                    withAnimation(AppTheme.Motion.quick) {
                        let all = SpeechSpeedPreset.allCases
                        if let idx = all.firstIndex(of: audio.playbackRate) {
                            audio.playbackRate = all[(idx + 1) % all.count]
                        }
                    }
                }

                commutePill(
                    icon: "timer",
                    title: audio.pauseGap.label,
                    isActive: audio.pauseGap != .none
                ) {
                    withAnimation(AppTheme.Motion.quick) {
                        audio.pauseGap = audio.pauseGap.next
                    }
                }

                commutePill(
                    icon: audio.autoAdvance ? "play.circle.fill" : "stop.circle",
                    title: "Auto",
                    isActive: audio.autoAdvance
                ) {
                    withAnimation(AppTheme.Motion.quick) {
                        audio.autoAdvance.toggle()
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
                .stroke(isThisPlaying ? palette.border : AppTheme.border, lineWidth: isThisPlaying ? 1.5 : 1)
        )
        .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
    }

    private func commutePill(
        icon: String,
        title: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? AppTheme.accent : AppTheme.textMuted)
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                    .fill(isActive ? AppTheme.selectedBg : AppTheme.subtleBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                    .stroke(isActive ? AppTheme.selectedBorder.opacity(0.5) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Compact Playlist Toolbar (No Redundant Headings)

    private var compactPlaylistToolbar: some View {
        HStack(spacing: 8) {
            Text("\(groupedTracks.count) tracks · \(filteredCards.count) cards")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(AppTheme.textMuted)

            Spacer()

            if hasMixedChunkAndFullTracks || exactChunksOnly {
                Button {
                    withAnimation(AppTheme.Motion.quick) {
                        exactChunksOnly.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: exactChunksOnly ? "checkmark.circle.fill" : "waveform")
                            .font(.system(size: 10, weight: .bold))
                        Text("Chunks")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(exactChunksOnly ? DomainPalette.emerald.text : AppTheme.textMuted)
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                            .fill(exactChunksOnly ? DomainPalette.emerald.softBg : AppTheme.cardBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                            .stroke(exactChunksOnly ? DomainPalette.emerald.border : AppTheme.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 2) {
                modeIconButton(mode: .byTrack, icon: "list.bullet.indent", label: "By track")
                modeIconButton(mode: .flatCards, icon: "rectangle.stack", label: "All cards")
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                    .fill(AppTheme.subtleBg)
            )
        }
    }

    private func modeIconButton(mode: ListDisplayMode, icon: String, label: String) -> some View {
        let active = displayMode == mode
        return Button {
            withAnimation(AppTheme.Motion.quick) {
                displayMode = mode
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(active ? AppTheme.textPrimary : AppTheme.textMuted)
                .frame(width: 28, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(active ? AppTheme.cardBg : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    // MARK: - Grouped By Track Accordion List

    private var tracksAccordionList: some View {
        let isSearching = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return LazyVStack(spacing: 8) {
            ForEach(groupedTracks) { group in
                let palette = DomainPalette.forModuleOrder(group.moduleOrder)
                let isTrackPlaying = audio.currentCard?.trackKey == group.id && (audio.isPlaying || audio.isWaitingGap)
                let isOpen = isSearching || openTrackKey == group.id

                AccordionCard(
                    isOpen: isOpen,
                    onToggle: {
                        openTrackKey = (openTrackKey == group.id) ? nil : group.id
                    },
                    header: {
                        HStack(spacing: 9) {
                            Text(String(format: "%02d", group.trackNumber))
                                .font(.system(size: 11.5, weight: .heavy).monospacedDigit())
                                .foregroundStyle(isTrackPlaying ? .white : palette.text)
                                .frame(width: 26, height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                        .fill(isTrackPlaying ? palette.solid : palette.softBg)
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Text(group.isIPATrack ? "IPA" : "U\(group.unitNumber)·\(group.exerciseNumber)")
                                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                                        .foregroundStyle(palette.text)
                                    Text(group.unitTitleFr)
                                        .font(AppTheme.FontStyle.sectionTitle)
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .lineLimit(1)
                                }

                                HStack(spacing: 5) {
                                    Text(group.isExactChunk ? "\(group.cards.count) chunks" : "Full")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundStyle(group.isExactChunk ? DomainPalette.emerald.text : AppTheme.textMuted)
                                    Text("·")
                                        .foregroundStyle(AppTheme.textSubtle)
                                    Text(AudioChunkCard.formatClock(group.trackDurationSec))
                                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                            }
                        }
                    },
                    trailing: {
                        Button {
                            if isTrackPlaying {
                                audio.pause()
                            } else if let firstCard = group.cards.first {
                                audio.play(card: firstCard, in: filteredCards)
                            }
                        } label: {
                            Image(systemName: isTrackPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(isTrackPlaying ? .white : palette.text)
                                .frame(width: 28, height: 28)
                                .background(
                                    Circle()
                                        .fill(isTrackPlaying ? palette.solid : palette.softBg)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isTrackPlaying ? "Pause track \(group.trackNumber)" : "Play track \(group.trackNumber)")
                    },
                    content: {
                        VStack(spacing: 6) {
                            ForEach(group.cards) { card in
                                chunkCardRow(card, palette: palette, showTrackHeader: false)
                            }
                        }
                    }
                )
            }
        }
    }

    // MARK: - Flat Chunk Cards List

    private var flatCardsList: some View {
        LazyVStack(spacing: 7) {
            ForEach(filteredCards) { card in
                let palette = DomainPalette.forModuleOrder(card.moduleOrder)
                chunkCardRow(card, palette: palette, showTrackHeader: true)
            }
        }
    }

    private func chunkCardRow(_ card: AudioChunkCard, palette: DomainPalette, showTrackHeader: Bool) -> some View {
        let isCurrent = audio.currentCard?.id == card.id
        let isActivePlaying = isCurrent && (audio.isPlaying || audio.isWaitingGap)
        let isLoopingThis = isCurrent && audio.loopMode == .loopCard

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 9) {
                Button {
                    if isActivePlaying {
                        audio.pause()
                    } else {
                        audio.play(card: card, in: filteredCards)
                    }
                } label: {
                    HStack(alignment: .top, spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                .fill(isCurrent ? palette.solid : AppTheme.subtleBg)
                                .frame(width: 24, height: 24)

                            if isActivePlaying {
                                Image(systemName: "waveform")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Text(card.isExactChunk ? String(format: "%02d", card.chunkIndex) : "CD")
                                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                    .foregroundStyle(isCurrent ? .white : AppTheme.textMuted)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            if showTrackHeader {
                                Text(card.isIPATrack ? "CD \(card.trackNumber) · IPA" : "CD \(String(format: "%02d", card.trackNumber)) · U\(card.unitNumber)·\(card.exerciseNumber)")
                                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                                    .foregroundStyle(palette.text)
                            }

                            Text(card.textFr)
                                .font(isCurrent ? AppTheme.FontStyle.sectionTitle : AppTheme.FontStyle.bodyMedium)
                                .foregroundStyle(AppTheme.textPrimary)
                                .multilineTextAlignment(.leading)
                                .lineLimit(card.isExactChunk ? 3 : 2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Text(card.isExactChunk ? String(format: "%.0fs", max(1, card.durationSec)) : AudioChunkCard.formatClock(card.durationSec))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(AppTheme.textSubtle)

                Button {
                    if isLoopingThis && isActivePlaying {
                        audio.loopMode = .loopDeck
                    } else {
                        audio.play(card: card, in: filteredCards, forceLoopSingle: true)
                    }
                } label: {
                    Image(systemName: "repeat.1")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isLoopingThis ? .white : AppTheme.textMuted)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                .fill(isLoopingThis ? DomainPalette.violet.solid : AppTheme.subtleBg)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Loop this card")
            }

            if isCurrent {
                FlatProgressBar(
                    value: audio.chunkProgress,
                    color: palette.solid,
                    height: 3
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(isCurrent ? palette.softBg.opacity(0.65) : (showTrackHeader ? AppTheme.cardBg : AppTheme.nestedBg))
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(isCurrent ? palette.border : AppTheme.border, lineWidth: isCurrent ? 1.5 : 1)
        )
    }

    // MARK: - Coming Soon Card for A2 / B1 / B2 Books

    private var comingSoonLevelCard: some View {
        let palette = DomainPalette.forCEFR(selectedLevel)
        let summary = store.levelSummary(for: selectedLevel)

        return VStack(spacing: 12) {
            Image(systemName: "headphones")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(palette.solid)
                .frame(width: 44, height: 44)
                .background(Circle().fill(palette.softBg))

            VStack(spacing: 3) {
                Text(summary?.bookTitle ?? "Grammaire active \(selectedLevel.rawValue)")
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("Audio \(selectedLevel.rawValue) sẽ tự hiển thị khi nạp CD.")
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            if let firstAvailable = CEFRLevel.allCases.first(where: { trackCount(for: $0) > 0 }) {
                PrimaryCTAButton(
                    title: "Mở audio \(firstAvailable.rawValue)",
                    icon: "headphones",
                    compact: true
                ) {
                    withAnimation(AppTheme.Motion.spring) {
                        settings.selectedAudioLevel = firstAvailable
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(palette.border.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
    }

    // MARK: - Deck Navigation Helpers

    private func advanceDeckForward() {
        if audio.deck.isEmpty {
            audio.prepareDeckIfIdle(filteredCards)
        }
        if audio.currentCard != nil {
            audio.nextCard()
        } else if let first = filteredCards.first {
            audio.play(card: first, in: filteredCards)
        }
    }

    private func advanceDeckBackward() {
        if audio.deck.isEmpty {
            audio.prepareDeckIfIdle(filteredCards)
        }
        if audio.currentCard != nil {
            audio.previousCard()
        } else if let first = filteredCards.first {
            audio.play(card: first, in: filteredCards)
        }
    }
}
