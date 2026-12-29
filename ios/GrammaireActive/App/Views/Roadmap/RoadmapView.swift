import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct RoadmapView: View {
    @Environment(CurriculumStore.self) private var store
    @Environment(AppSettingsStore.self) private var settings
    @Environment(VocabularyStore.self) private var vocab

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var progressStore
    private var progressRecords: [UnitProgressRecord] {
        progressStore.progressRecords.sorted { $0.lastStudiedAt > $1.lastStudiedAt }
    }
    private var evalRecords: [AutoEvaluationRecord] { progressStore.evalRecords }
    private var srsCards: [SRSCardRecord] { progressStore.srsCards }
    #else
    @Query(sort: \UnitProgressRecord.lastStudiedAt, order: .reverse) private var progressRecords: [UnitProgressRecord]
    @Query private var evalRecords: [AutoEvaluationRecord]
    @Query private var srsCards: [SRSCardRecord]
    #endif

    @State private var activeBilanExam: BilanExam? = nil

    private var totalXP: Int {
        progressRecords.reduce(0) { $0 + $1.xpEarned }
    }

    var body: some View {
        @Bindable var settings = settings
        NavigationStack(path: $settings.roadmapNavigationPath) {
            roadmapBody
                .hideNavigationChrome()
                .navigationDestination(for: String.self) { unitId in
                    if let unit = store.unit(for: unitId) {
                        UnitDetailView(
                            unit: unit,
                            onBack: {
                                if !settings.roadmapNavigationPath.isEmpty {
                                    settings.roadmapNavigationPath.removeLast()
                                }
                            },
                            onJumpToUnit: { target in
                                settings.roadmapNavigationPath.append(target.id)
                            }
                        )
                        .hideNavigationChrome()
                        .enableNativeSwipeBack()
                        #if os(macOS)
                        .edgeSwipeBack {
                            if !settings.roadmapNavigationPath.isEmpty {
                                settings.roadmapNavigationPath.removeLast()
                            }
                        }
                        #endif
                    }
                }
        }
        .onAppear {
            if settings.roadmapOpenModuleId == nil {
                settings.roadmapOpenModuleId = store.manifest(for: store.selectedLevel)?.modules.first?.id
            }
        }
    }

    private var roadmapBody: some View {
        @Bindable var settings = settings
        return VStack(spacing: 0) {
            // Sticky Frosted Header with Global Search & Mode Toggle
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Grammaire Active")
                                .font(AppTheme.FontStyle.pageTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text("Le français, simplement.")
                                .font(AppTheme.FontStyle.micro.italic())
                                .foregroundStyle(AppTheme.textMuted)
                        }

                        Spacer()

                        HStack(spacing: 4) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(DomainPalette.orange.solid)
                            Text("\(totalXP) XP")
                                .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                                .foregroundStyle(DomainPalette.orange.text)
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 28)
                        .background(Capsule().fill(DomainPalette.orange.softBg))
                        .overlay(Capsule().stroke(DomainPalette.orange.border, lineWidth: 1))

                        IconActionButton(
                            systemName: settings.roadmapShowSearch ? "xmark" : "magnifyingglass",
                            label: settings.roadmapShowSearch ? "Close search" : "Search A1–B2",
                            isActive: settings.roadmapShowSearch,
                            size: 32
                        ) {
                            withAnimation(AppTheme.Motion.spring) {
                                settings.roadmapShowSearch.toggle()
                                if !settings.roadmapShowSearch { settings.roadmapSearchQuery = "" }
                            }
                        }
                    }

                    if settings.roadmapShowSearch {
                        ExpandableSearchBar(
                            text: $settings.roadmapSearchQuery,
                            placeholder: "Search A1–B2 (e.g. être, subjonctif...)"
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }

            ResettableScrollView(
                trigger: "\(settings.roadmapResetToken)|\(settings.roadmapBrowseMode)|\(store.selectedLevel.rawValue)|\(settings.roadmapSelectedConceptId)|\(settings.roadmapSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)"
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    if !settings.roadmapSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        globalSearchResults
                    } else {
                        profileStatusCard

                        SegmentedPillControl(
                            selection: $settings.roadmapBrowseMode,
                            options: [
                                SegmentedPillOption(value: .byLevel, title: "Level", badge: store.selectedLevel.rawValue),
                                SegmentedPillOption(value: .bySpiral, title: "Shuffle A1→B2", badge: "\(store.catalog?.concepts.count ?? 0)")
                            ]
                        )

                        if settings.roadmapBrowseMode == .byLevel {
                            cefrLevelStrip
                            selectedLevelModules
                            if let bilan = store.bilan(for: store.selectedLevel) {
                                bilanLauncherCard(bilan)
                            }
                        } else {
                            spiralConceptBrowser
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 960)
                .frame(maxWidth: .infinity)
            }
            .background(Color.clear)
        }
        .background(AppBackgroundView())
        .sheet(item: $activeBilanExam) { exam in
            BilanExamView(exam: exam) { unitId in
                settings.roadmapNavigationPath.append(unitId)
            }
            #if os(macOS)
            .frame(minWidth: 680, minHeight: 720)
            #endif
        }
    }

    private func bilanLauncherCard(_ exam: BilanExam) -> some View {
        let palette = DomainPalette.forCEFR(exam.cefr)
        let best = BilanStorage.bestScore(for: exam.levelId)
        return Button {
            activeBilanExam = exam
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(palette.softBg)
                        .frame(width: 44, height: 44)
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(palette.solid)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(exam.titleFr)
                            .font(AppTheme.FontStyle.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("\(exam.sections.count) bài · \(exam.totalPoints) pts")
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(palette.text)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.softBg))
                    }
                    Text(best > 0
                         ? "Điểm cao nhất: \(best)/\(exam.totalPoints) · Chẩn đoán điểm yếu từng chuyên đề"
                         : "Thi thử tổng hợp toàn quyển \(exam.cefrLevel) & dẫn thẳng về Unité cần ôn")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.solid)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 0. Compact Profile Status Summary

    private var profileStatusCard: some View {
        let level = store.selectedLevel
        let palette = DomainPalette.forCEFR(level)
        let criteria = store.manifest(for: level)?.autoEvaluation ?? []
        let mastered = criteria.filter { evalLevel(for: $0.id) == .toujours }.count
        let readinessPct: Double = {
            guard !criteria.isEmpty else { return 0 }
            let sum = criteria.reduce(0.0) { $0 + evalLevel(for: $1.id).scoreWeight }
            return (sum / Double(criteria.count)) * 100.0
        }()
        let now = Date()
        let grammarDue = srsCards.filter {
            $0.exerciseId != "dictionary_quick" && $0.nextReviewDate <= now
        }.count
        let dueCount = vocab.dueCount + grammarDue
        let stats = levelCompletionStats(for: level)

        return Button {
            withAnimation(AppTheme.Motion.quick) {
                settings.selectedTab = .profile
            }
        } label: {
            HStack(spacing: 12) {
                ProfileAvatarView(
                    imageData: settings.avatarImageData,
                    initials: settings.userInitials,
                    size: 44,
                    palette: palette
                )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(settings.displayName)
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(level.rawValue) · \(Int(readinessPct.rounded()))% CEFR")
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(palette.text)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.softBg))
                    }

                    HStack(spacing: 10) {
                        Label("\(stats.doneExercises)/\(stats.totalExercises) ex", systemImage: "checkmark.circle")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(AppTheme.textMuted)
                        Label("\(mastered)/\(criteria.count) skills", systemImage: "star.fill")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(DomainPalette.emerald.text)
                        Label("\(dueCount) due", systemImage: "rectangle.stack")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(dueCount > 0 ? DomainPalette.rose.text : AppTheme.textMuted)
                    }
                    .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppTheme.textSubtle)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 1. CEFR Circular Status Ring Switcher (A1 · A2 · B1 · B2)

    private var cefrLevelStrip: some View {
        let levels = store.catalog?.levels ?? []
        return HStack(spacing: 10) {
            ForEach(levels) { level in
                let isSelected = store.selectedLevel == level.cefr
                let palette = DomainPalette.forCEFR(level.cefr)
                let pct = levelCompletionStats(for: level.cefr).percent

                Button {
                    withAnimation(AppTheme.Motion.spring) {
                        store.selectedLevel = level.cefr
                        settings.roadmapOpenModuleId = store.manifest(for: level.cefr)?.modules.first?.id
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(isSelected ? palette.softBg : AppTheme.cardBg)

                        Circle()
                            .stroke(isSelected ? palette.border : AppTheme.border, lineWidth: 5.5)

                        Circle()
                            .trim(from: 0, to: min(1.0, max(0.0, pct / 100.0)))
                            .stroke(
                                palette.solid,
                                style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(AppTheme.Motion.spring, value: pct)

                        if isSelected {
                            Circle()
                                .stroke(palette.solid.opacity(0.45), lineWidth: 2)
                                .padding(-5)
                        }

                        VStack(spacing: 1) {
                            Text(level.code)
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundStyle(isSelected ? palette.text : AppTheme.textPrimary)
                            Text("\(Int(pct.rounded()))%")
                                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                .foregroundStyle(isSelected ? palette.text.opacity(0.9) : AppTheme.textMuted)
                        }
                    }
                    .frame(width: 70, height: 70)
                    .scaleEffect(isSelected ? 1.04 : 1.0)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(level.code) \(Int(pct.rounded()))%")
            }
        }
        .padding(.vertical, 4)
    }

    private func evalLevel(for criterionId: String) -> SelfEvaluationLevel {
        evalRecords.first(where: { $0.criterionId == criterionId })?.level ?? .pasEncore
    }

    private func levelCompletionStats(for level: CEFRLevel) -> (doneExercises: Int, totalExercises: Int, percent: Double) {
        guard let summary = store.levelSummary(for: level) else {
            return (0, 0, 0)
        }
        let units = summary.availableUnitIds.compactMap { store.unit(for: $0) }
        guard !units.isEmpty else {
            return (0, 0, 0)
        }
        var totalEx = 0
        var doneEx = 0
        var totalSteps = 0
        var doneSteps = 0
        for unit in units {
            let exCount = unit.exercises.count
            totalEx += exCount
            totalSteps += 1 + exCount // 1 theory + exercises
            if let rec = progressRecords.first(where: { $0.unitId == unit.id }) {
                let unitDoneEx = min(rec.completedExerciseIds.count, exCount)
                doneEx += unitDoneEx
                doneSteps += (rec.theoryCompleted ? 1 : 0) + unitDoneEx
            }
        }
        let pct = totalSteps > 0 ? (Double(doneSteps) / Double(totalSteps)) * 100.0 : 0
        return (doneEx, totalEx, pct)
    }

    // MARK: - 3. Selected Level Modules (AccordionCards)

    @ViewBuilder
    private var selectedLevelModules: some View {
        if let summary = store.levelSummary(for: store.selectedLevel),
           let manifest = store.manifest(for: store.selectedLevel) {
            let levelPalette = DomainPalette.forCEFR(summary.cefr)

            // Level info card
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(summary.bookTitle)
                        .font(AppTheme.FontStyle.sectionTitle)
                        .foregroundStyle(levelPalette.text)
                    Spacer()
                    Text("\(summary.availableUnitIds.count)/\(summary.plannedUnitCount) Unités")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                }
                Text(summary.subtitleVi)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)

                if summary.availableUnitIds.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(levelPalette.solid)
                        Text("\(summary.code) framework ready. Add unit JSONs to data/levels/\(summary.id)/units/ and run sync_resources.sh to unlock.")
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textBody)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                            .fill(levelPalette.softBg)
                    )
                    .padding(.top, 4)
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

            // Single-Focus Accordion Modules
            ForEach(manifest.modules) { module in
                let units = manifest.unitsIndex.filter { $0.moduleId == module.id }
                let palette = DomainPalette.forModuleOrder(module.order)
                let isOpen = settings.roadmapOpenModuleId == module.id
                let readyInMod = units.filter(\.isAvailable).count

                AccordionCard(
                    isOpen: isOpen,
                    onToggle: {
                        settings.roadmapOpenModuleId = isOpen ? nil : module.id
                    },
                    header: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("MODULE \(module.order)")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(palette.text)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(palette.softBg))
                                Text("\(units.count) units")
                                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                            Text(module.titleFr)
                                .font(AppTheme.FontStyle.sectionTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text(module.descriptionVi)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textMuted)
                                .lineLimit(2)
                        }
                    },
                    trailing: {
                        if readyInMod > 0 {
                            Text("\(readyInMod) open")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(DomainPalette.emerald.text)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(DomainPalette.emerald.softBg))
                        }
                    },
                    content: {
                        VStack(spacing: 8) {
                            ForEach(units) { entry in
                                unitRow(entry: entry, palette: palette, showLevelBadge: false)
                            }
                        }
                    }
                )
            }
        } else if let err = store.loadError {
            ErrorRetryCard(title: "Failed to load catalog", message: err) {
                store.loadBundledContent()
            }
        }
    }

    // MARK: - 4. Cross-Level Spiral Grammar Map (A1 -> A2 -> B1 -> B2)

    private var spiralConceptBrowser: some View {
        @Bindable var settings = settings
        let concepts = store.catalog?.concepts ?? []
        let activeConcept = concepts.first(where: { $0.id == settings.roadmapSelectedConceptId }) ?? concepts.first

        return VStack(alignment: .leading, spacing: 12) {
            FilterPillStrip(
                selection: $settings.roadmapSelectedConceptId,
                items: concepts.map { c in
                    let count = store.graph?.units(forConcept: c.id).count ?? 0
                    return FilterPillItem(value: c.id, label: c.titleFr, count: count)
                }
            )

            if let concept = activeConcept,
               let spiralUnits = store.graph?.units(forConcept: concept.id) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: concept.iconSymbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AppTheme.accent)
                        Text("\(concept.titleFr) — \(concept.titleVi)")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    Text(concept.descriptionVi)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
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

                VStack(spacing: 8) {
                    ForEach(spiralUnits) { entry in
                        unitRow(entry: entry, palette: DomainPalette.forCEFR(entry.cefr), showLevelBadge: true)
                    }
                }
            }
        }
    }

    // MARK: - 5. Global Multi-Level Search

    private var globalSearchResults: some View {
        let hits = store.graph?.search(query: settings.roadmapSearchQuery) ?? []
        return VStack(alignment: .leading, spacing: 10) {
            Text("RESULTS A1–B2 (\(hits.count))")
                .font(AppTheme.FontStyle.microHeader)
                .foregroundStyle(AppTheme.textMuted)

            if hits.isEmpty {
                EmptyDashedState(
                    icon: "magnifyingglass",
                    title: "No topic found for « \(settings.roadmapSearchQuery) »",
                    subtitle: "Try searching in French or Vietnamese (e.g. etre, subjonctif, mao tu).",
                    ctaTitle: "Clear search",
                    onCTA: { settings.roadmapSearchQuery = "" }
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(hits) { entry in
                        unitRow(entry: entry, palette: DomainPalette.forCEFR(entry.cefr), showLevelBadge: true)
                    }
                }
            }
        }
    }

    // MARK: - Shared Unit Card Row

    @ViewBuilder
    private func unitRow(entry: UnitIndexEntry, palette: DomainPalette, showLevelBadge: Bool) -> some View {
        let fullUnit = store.unit(for: entry.id)
        let record = progressRecords.first(where: { $0.unitId == entry.id })
        let isLocked = fullUnit == nil

        Button {
            if let unit = fullUnit {
                settings.roadmapNavigationPath.append(unit.id)
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .fill(isLocked ? palette.softBg : palette.solid)
                        .frame(width: 42, height: 42)
                    VStack(spacing: 0) {
                        if showLevelBadge {
                            Text(entry.cefr.rawValue)
                                .font(.system(size: 9.5, weight: .black))
                                .foregroundStyle(isLocked ? palette.text : .white.opacity(0.9))
                        }
                        Text(String(format: "%02d", entry.unitNumber))
                            .font(.system(size: 13, weight: .heavy).monospacedDigit())
                            .foregroundStyle(isLocked ? palette.text : .white)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.titleFr)
                        .font(AppTheme.FontStyle.bodyMedium)
                        .foregroundStyle(isLocked ? AppTheme.textMuted : AppTheme.textPrimary)
                        .multilineTextAlignment(.leading)
                    Text(entry.titleVi)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .multilineTextAlignment(.leading)

                    if let unit = fullUnit {
                        let done = record?.completedExerciseIds.count ?? 0
                        HStack(spacing: 8) {
                            FlatProgressBar(
                                value: Double(done) / Double(max(1, unit.exercises.count)),
                                color: palette.solid,
                                height: 5
                            )
                            .frame(maxWidth: 100)
                            Text("\(done)/\(unit.exercises.count) done")
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        .padding(.top, 2)
                    }
                }

                Spacer()

                Image(systemName: isLocked ? "lock.fill" : "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(isLocked ? AppTheme.textSubtle : AppTheme.textMuted)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(AppTheme.nestedBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(isLocked ? AppTheme.border.opacity(0.7) : palette.border, lineWidth: 1)
            )
            .opacity(isLocked ? 0.78 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }
}
