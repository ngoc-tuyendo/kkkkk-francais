import SwiftUI
import GrammaireCore

struct ToolboxView: View {
    @Environment(CurriculumStore.self) private var store
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    private enum VerbLevelFilter: Hashable {
        case all
        case a1
        case a2

        var label: String {
            switch self {
            case .all: return "All"
            case .a1: return "A1"
            case .a2: return "A2 New"
            }
        }
    }

    private enum VerbGroupFilter: Hashable {
        case all
        case group(Int)
        case pronominal

        var label: String {
            switch self {
            case .all: return "All"
            case .group(0): return "Auxiliary"
            case .group(1): return "Group 1"
            case .group(2): return "Group 2"
            case .group(3): return "Group 3"
            case .group(let g): return "Group \(g)"
            case .pronominal: return "Pronominal"
            }
        }
    }

    private struct MinimalPairsLaunchTarget: Identifiable {
        let id = UUID()
        let initialGroupId: String?
    }

    @State private var showSearch: Bool = false
    @State private var searchQuery: String = ""

    @State private var openIPACategoryId: String?
    @State private var openVerbId: String?
    @State private var selectedVerbLevel: VerbLevelFilter = .all
    @State private var selectedVerbGroup: VerbGroupFilter = .all
    @State private var selectedVerbTense: VerbConjugation.Tense = .present
    @State private var minimalPairsTarget: MinimalPairsLaunchTarget? = nil
    @State private var showConjugationDrill: Bool = false

    private var searchPlaceholder: String {
        switch settings.selectedToolboxTab {
        case .audio: return "Search CD audio, unit, French text..."
        case .ipa: return "Search IPA or examples..."
        case .conjugaison: return "Search verb (e.g. être, aller)..."
        }
    }

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            // Sticky Frosted 2-Row Header
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack {
                        Text("Tools")
                            .font(AppTheme.FontStyle.pageTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Spacer()
                        IconActionButton(
                            systemName: showSearch ? "xmark" : "magnifyingglass",
                            label: showSearch ? "Close search" : "Search",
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
                        selection: $settings.selectedToolboxTab,
                        options: [
                            SegmentedPillOption(value: .audio, title: "Audio"),
                            SegmentedPillOption(value: .ipa, title: "IPA"),
                            SegmentedPillOption(value: .conjugaison, title: "Verbe")
                        ]
                    )

                    if showSearch {
                        ExpandableSearchBar(
                            text: $searchQuery,
                            placeholder: searchPlaceholder
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }

            // Content
            Group {
                if settings.selectedToolboxTab == .audio {
                    BookAudioDeckView(searchQuery: searchQuery)
                        .frame(maxWidth: 960)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ResettableScrollView(trigger: "\(settings.selectedToolboxTab.rawValue)|\(selectedVerbGroup)") {
                        Group {
                            switch settings.selectedToolboxTab {
                            case .audio:
                                EmptyView()
                            case .ipa:
                                ipaContent
                            case .conjugaison:
                                conjugationContent
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: 960)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .id(settings.selectedToolboxTab)
            .transition(.opacity.combined(with: .offset(y: 6)))
            .background(Color.clear)
        }
        .onAppear {
            if openIPACategoryId == nil {
                openIPACategoryId = store.ipaCatalog?.categories.first?.id
            }
            if openVerbId == nil {
                openVerbId = store.conjugationCatalog?.verbs.first?.id
            }
        }
        .presentExercise(item: $minimalPairsTarget) { target in
            IPAMinimalPairsView(
                groups: store.ipaCatalog?.minimalPairs ?? [],
                initialGroupId: target.initialGroupId
            )
        }
        .sheet(isPresented: $showConjugationDrill) {
            ConjugationDrillView(verbs: store.conjugationCatalog?.verbs ?? [])
                #if os(macOS)
                .frame(minWidth: 420, idealWidth: 460, minHeight: 680, idealHeight: 780)
                #endif
        }
    }

    // MARK: - IPA View (Single-Focus AccordionCards)

    @ViewBuilder
    private var ipaContent: some View {
        if let catalog = store.ipaCatalog {
            let isSearching = !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
            let filteredCategories: [(IPACategory, [IPASound])] = catalog.categories.compactMap { cat in
                let sounds = cat.sounds.filter { sound in
                    !isSearching ||
                    sound.ipa.matchesQuery(searchQuery) ||
                    sound.tipVi.matchesQuery(searchQuery) ||
                    sound.examples.contains(where: { $0.matchesQuery(searchQuery) })
                }
                return sounds.isEmpty ? nil : (cat, sounds)
            }

            if filteredCategories.isEmpty {
                EmptyDashedState(
                    icon: "waveform",
                    title: "No IPA sound found",
                    ctaTitle: "Clear filter",
                    onCTA: { searchQuery = "" }
                )
            } else {
                VStack(spacing: 12) {
                    if !isSearching {
                        if let ipaAudio = store.cdCatalog(for: .a1)?.ipaAudio {
                            IPATrack43PlayerCard(
                                audioFile: ipaAudio.audioFile,
                                trackNumber: ipaAudio.trackNumber
                            )
                        }

                        if let pairs = catalog.minimalPairs, !pairs.isEmpty {
                            ipaMinimalPairsLauncherCard(pairs)
                        }
                    }

                    ForEach(Array(filteredCategories.enumerated()), id: \.element.0.id) { idx, pair in
                        let category = pair.0
                        let sounds = pair.1
                        let palette = DomainPalette.forModuleOrder(idx + 1)
                        let isOpen = isSearching || openIPACategoryId == category.id

                        AccordionCard(
                            isOpen: isOpen,
                            onToggle: {
                                openIPACategoryId = (openIPACategoryId == category.id) ? nil : category.id
                            },
                            header: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(palette.dot)
                                        .frame(width: 8, height: 8)
                                    Text(category.titleFr)
                                        .font(AppTheme.FontStyle.sectionTitle)
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .lineLimit(1)
                                }
                            },
                            trailing: {
                                Text("\(sounds.count)")
                                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                                    .foregroundStyle(AppTheme.textMuted)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(AppTheme.subtleBg))
                            },
                            content: {
                                VStack(spacing: 10) {
                                    ForEach(sounds) { sound in
                                        ipaSoundCard(sound, palette: palette)
                                    }
                                }
                            }
                        )
                    }
                }
            }
        } else {
            EmptyDashedState(icon: "waveform", title: "No IPA data")
        }
    }

    private func ipaMinimalPairsLauncherCard(_ groups: [IPAMinimalPairGroup]) -> some View {
        let bestAcc = UserDefaults.standard.integer(forKey: "ipa_minimal_pairs_best_accuracy")
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(DomainPalette.violet.softBg)
                        .frame(width: 40, height: 40)
                    Image(systemName: "ear.and.waveform")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(DomainPalette.violet.solid)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Minimal Pairs Drill")
                            .font(AppTheme.FontStyle.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        if bestAcc > 0 {
                            Text("Best \(bestAcc)%")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(DomainPalette.emerald.text)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(DomainPalette.emerald.softBg))
                        }
                    }
                    Text("Nghe & phân biệt cặp âm dễ nhầm với người Việt")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }

                Spacer()

                Button {
                    minimalPairsTarget = MinimalPairsLaunchTarget(initialGroupId: nil)
                } label: {
                    Text("Practice")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(DomainPalette.violet.solid))
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(groups) { group in
                        Button {
                            minimalPairsTarget = MinimalPairsLaunchTarget(initialGroupId: group.id)
                        } label: {
                            Text(group.label)
                                .font(.system(size: 11.5, weight: .bold).monospaced())
                                .foregroundStyle(DomainPalette.violet.text)
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                        .fill(DomainPalette.violet.softBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                        .stroke(DomainPalette.violet.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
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
                .stroke(DomainPalette.violet.border, lineWidth: 1)
        )
    }

    private func ipaSoundCard(_ sound: IPASound, palette: DomainPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(sound.ipa)
                    .font(.system(size: 16, weight: .heavy).monospaced())
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                            .fill(palette.softBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )

                Spacer()

                IconActionButton(systemName: "speaker.wave.2", label: "Listen slowly", size: 32) {
                    speech.speakFrench(sound.examples.joined(separator: ", "), slow: true)
                }
            }

            FlowChipLayout(spacing: 6) {
                ForEach(sound.examples, id: \.self) { word in
                    Button {
                        speech.speakFrench(word, slow: settings.slowSpeechDefault)
                    } label: {
                        Text(word)
                            .font(AppTheme.FontStyle.bodyMedium)
                            .foregroundStyle(AppTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(AppTheme.cardBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .stroke(AppTheme.inputBorder, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(sound.tipVi)
                .font(AppTheme.FontStyle.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(AppTheme.nestedBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Conjugaison View (Level + Group Filter + 5-Tense AccordionCards)

    private var conjugationContent: some View {
        let allVerbs = store.conjugationCatalog?.verbs ?? []
        let isSearching = !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
        let levelScoped = allVerbs.filter { verb in
            switch selectedVerbLevel {
            case .all: return true
            case .a1: return verb.effectiveLevel == .a1
            case .a2: return verb.effectiveLevel == .a2
            }
        }
        let verbs = levelScoped.filter { verb in
            let matchesGroup: Bool
            switch selectedVerbGroup {
            case .all:
                matchesGroup = true
            case .group(let g):
                matchesGroup = (verb.group == g)
            case .pronominal:
                matchesGroup = verb.isPronominal
            }
            let matchesText = !isSearching ||
                verb.infinitive.matchesQuery(searchQuery) ||
                verb.meaningVi.matchesQuery(searchQuery) ||
                (verb.relatedVerbs?.contains(where: { $0.matchesQuery(searchQuery) }) ?? false) ||
                (verb.participePasse?.matchesQuery(searchQuery) ?? false)
            return matchesGroup && matchesText
        }

        let levelItems: [FilterPillItem<VerbLevelFilter>] = [
            FilterPillItem(value: .all, label: VerbLevelFilter.all.label, count: allVerbs.count),
            FilterPillItem(value: .a1, label: VerbLevelFilter.a1.label, count: allVerbs.filter { $0.effectiveLevel == .a1 }.count),
            FilterPillItem(value: .a2, label: VerbLevelFilter.a2.label, count: allVerbs.filter { $0.effectiveLevel == .a2 }.count)
        ]

        let groups = Array(Set(levelScoped.map(\.group))).sorted()
        let pronominalCount = levelScoped.filter(\.isPronominal).count
        let filterItems: [FilterPillItem<VerbGroupFilter>] = [
            FilterPillItem(value: .all, label: VerbGroupFilter.all.label, count: levelScoped.count)
        ] + groups.map { g in
            let filter = VerbGroupFilter.group(g)
            return FilterPillItem(
                value: filter,
                label: filter.label,
                count: levelScoped.filter { $0.group == g }.count
            )
        } + (pronominalCount > 0 ? [
            FilterPillItem(value: .pronominal, label: VerbGroupFilter.pronominal.label, count: pronominalCount)
        ] : [])

        return VStack(alignment: .leading, spacing: 12) {
            if !isSearching && !allVerbs.isEmpty {
                conjugationDrillLauncherCard(verbCount: allVerbs.count)
            }

            FilterPillStrip(selection: $selectedVerbLevel, items: levelItems)
                .onChange(of: selectedVerbLevel) { _, _ in
                    selectedVerbGroup = .all
                }

            FilterPillStrip(selection: $selectedVerbGroup, items: filterItems)
                .onChange(of: selectedVerbGroup) { _, newValue in
                    let filtered = levelScoped.filter { verb in
                        switch newValue {
                        case .all: return true
                        case .group(let g): return verb.group == g
                        case .pronominal: return verb.isPronominal
                        }
                    }
                    if let current = openVerbId, filtered.contains(where: { $0.id == current }) {
                        return
                    }
                    openVerbId = filtered.first?.id
                }

            if verbs.isEmpty {
                EmptyDashedState(
                    icon: "text.magnifyingglass",
                    title: "No verbs found",
                    ctaTitle: "Reset",
                    onCTA: {
                        searchQuery = ""
                        selectedVerbLevel = .all
                        selectedVerbGroup = .all
                    }
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(verbs) { verb in
                        let isOpen = isSearching || openVerbId == verb.id
                        AccordionCard(
                            isOpen: isOpen,
                            onToggle: {
                                openVerbId = (openVerbId == verb.id) ? nil : verb.id
                            },
                            header: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(verb.infinitive)
                                                .font(AppTheme.FontStyle.cardTitle)
                                                .foregroundStyle(AppTheme.textPrimary)
                                            let lvlPalette: DomainPalette = verb.effectiveLevel == .a2 ? .emerald : .blue
                                            Text("\(verb.effectiveLevel.rawValue) · U\(verb.unitRef)")
                                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                                .foregroundStyle(lvlPalette.text)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(
                                                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                                        .fill(lvlPalette.softBg)
                                                )
                                            if let pp = verb.participePasse, !pp.isEmpty {
                                                Text("p.p. \(pp)")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(AppTheme.textMuted)
                                            }
                                        }
                                        Text(verb.meaningVi)
                                            .font(AppTheme.FontStyle.caption)
                                            .foregroundStyle(AppTheme.textMuted)
                                            .lineLimit(1)
                                    }
                                }
                            },
                            trailing: {
                                IconActionButton(systemName: "speaker.wave.2", label: "Listen to conjugation", size: 30) {
                                    let activeForms = verb.forms(for: selectedVerbTense) ?? verb.present
                                    let spoken = activeForms.expandedDisplayRows
                                        .map(\.form)
                                        .joined(separator: ", ")
                                    speech.speakFrench(spoken, slow: settings.slowSpeechDefault)
                                }
                            },
                            content: {
                                verbBody(verb)
                            }
                        )
                    }
                }
            }
        }
    }

    private func verbBody(_ verb: VerbConjugation) -> some View {
        let availableTenses = verb.availableTenses
        let activeTense = availableTenses.contains(selectedVerbTense) ? selectedVerbTense : .present
        let activeForms = verb.forms(for: activeTense) ?? verb.present

        return VStack(alignment: .leading, spacing: 10) {
            if verb.participePasse != nil || verb.auxiliary != nil {
                HStack(spacing: 8) {
                    if let pp = verb.participePasse, !pp.isEmpty {
                        Button {
                            speech.speakFrench(pp, slow: settings.slowSpeechDefault)
                        } label: {
                            HStack(spacing: 4) {
                                Text("Participe passé:")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(AppTheme.textMuted)
                                Text(pp)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(DomainPalette.emerald.text)
                                Image(systemName: "speaker.wave.1")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(DomainPalette.emerald.solid)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                    .fill(DomainPalette.emerald.softBg)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    if let aux = verb.auxiliary, !aux.isEmpty {
                        let auxPalette: DomainPalette = (aux == "être") ? .amber : .blue
                        Text("Aux: \(aux)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(auxPalette.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                    .fill(auxPalette.softBg)
                            )
                    }
                    Spacer()
                }
            }

            if let related = verb.relatedVerbs, !related.isEmpty {
                HStack(spacing: 6) {
                    Text("Cùng nhóm chia:")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.textMuted)
                    Text(related.joined(separator: ", "))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(AppTheme.textBody)
                        .lineLimit(2)
                }
            }

            if availableTenses.count > 1 {
                SegmentedPillControl(
                    selection: $selectedVerbTense,
                    options: availableTenses.map {
                        SegmentedPillOption(value: $0, title: $0.shortLabelFr)
                    }
                )
            }

            VStack(spacing: 0) {
                ForEach(Array(activeForms.expandedDisplayRows.enumerated()), id: \.element.id) { idx, row in
                    if idx > 0 {
                        Rectangle()
                            .fill(AppTheme.divider)
                            .frame(height: 1)
                    }
                    Button {
                        speech.speakFrench(row.form, slow: settings.slowSpeechDefault)
                    } label: {
                        ProportionalTableRowLayout(weights: [0.58, 0.42]) {
                            HStack(spacing: 8) {
                                Text(row.form)
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 4)
                                Image(systemName: "speaker.wave.1")
                                    .font(.system(size: 10))
                                    .foregroundStyle(AppTheme.textSubtle)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .overlay(alignment: .trailing) {
                                Rectangle()
                                    .fill(AppTheme.divider)
                                    .frame(width: 1)
                            }

                            Text(row.pronounVi)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundStyle(AppTheme.textMuted)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                        .background(idx.isMultiple(of: 2) ? AppTheme.nestedBg : AppTheme.cardBg)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )

            if !verb.imperatif.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("IMPÉRATIF (TAP TO LISTEN)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DomainPalette.violet.text)
                    FlowChipLayout(spacing: 6) {
                        ForEach(verb.imperatif, id: \.self) { form in
                            Button {
                                speech.speakFrench(form, slow: settings.slowSpeechDefault)
                            } label: {
                                HStack(spacing: 4) {
                                    Text(form)
                                        .font(AppTheme.FontStyle.control)
                                        .foregroundStyle(DomainPalette.violet.text)
                                    Image(systemName: "speaker.wave.1")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(DomainPalette.violet.solid)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                        .fill(DomainPalette.violet.softBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                        .stroke(DomainPalette.violet.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Text(verb.notesVi)
                .font(AppTheme.FontStyle.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
    }

    private func conjugationDrillLauncherCard(verbCount: Int) -> some View {
        let highScore = ConjugationDrillStorage.highScore
        let bestCombo = ConjugationDrillStorage.bestCombo

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(DomainPalette.indigo.softBg)
                    .frame(width: 44, height: 44)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(DomainPalette.indigo.solid)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("60s Conjugation Drill")
                        .font(AppTheme.FontStyle.cardTitle)
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("A1–A2 · \(verbCount) verbs")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(DomainPalette.indigo.text)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(DomainPalette.indigo.softBg))
                }
                Text(highScore > 0
                     ? "High Score: \(highScore) pts · Best Combo: \(bestCombo)×"
                     : "Luyện phản xạ 5 thì (Présent, Passé composé, Imparfait, Futur, Impératif)")
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .lineLimit(2)
            }

            Spacer()

            Button {
                showConjugationDrill = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("Play")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .frame(height: 34)
                .background(Capsule().fill(DomainPalette.indigo.solid))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(DomainPalette.indigo.border, lineWidth: 1)
        )
    }
}
