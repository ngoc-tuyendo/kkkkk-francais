import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct RoadmapView: View {
    private enum BrowseMode: Hashable {
        case byLevel
        case bySpiral
    }

    @Environment(CurriculumStore.self) private var store
    @Environment(AppSettingsStore.self) private var settings

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var progressStore
    private var progressRecords: [UnitProgressRecord] {
        progressStore.progressRecords.sorted { $0.lastStudiedAt > $1.lastStudiedAt }
    }
    #else
    @Query(sort: \UnitProgressRecord.lastStudiedAt, order: .reverse) private var progressRecords: [UnitProgressRecord]
    #endif

    @State private var browseMode: BrowseMode = .byLevel
    @State private var showSearch: Bool = false
    @State private var searchQuery: String = ""
    @State private var openModuleId: String?
    @State private var selectedConceptId: String = "concept_verbs_aux"
    @State private var activeUnit: GrammarUnit?

    private var totalXP: Int {
        progressRecords.reduce(0) { $0 + $1.xpEarned }
    }

    private var completedUnitIds: Set<String> {
        Set(
            progressRecords
                .filter { $0.totalExercises > 0 && $0.completedExerciseIds.count >= $0.totalExercises }
                .map(\.unitId)
        )
    }

    private var recommendedEntry: UnitIndexEntry? {
        store.graph?.recommendedUnit(
            lastStudiedUnitId: progressRecords.first?.unitId,
            completedUnitIds: completedUnitIds,
            preferredLevel: store.selectedLevel
        )
    }

    var body: some View {
        Group {
            if let unit = activeUnit {
                UnitDetailView(unit: unit, onBack: {
                    withAnimation(AppTheme.Motion.spring) {
                        activeUnit = nil
                    }
                }, onJumpToUnit: { target in
                    withAnimation(AppTheme.Motion.spring) {
                        activeUnit = target
                    }
                })
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                roadmapBody
                    .transition(.opacity)
            }
        }
        .onAppear {
            if openModuleId == nil {
                openModuleId = store.manifest(for: store.selectedLevel)?.modules.first?.id
            }
        }
    }

    private var roadmapBody: some View {
        VStack(spacing: 0) {
            // Sticky Frosted Header with Global Search & Mode Toggle
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Grammaire Active")
                                .font(AppTheme.FontStyle.pageTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text("Lộ trình CEFR A1 → B2")
                                .font(AppTheme.FontStyle.micro)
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
                            systemName: showSearch ? "xmark" : "magnifyingglass",
                            label: showSearch ? "Đóng tìm kiếm" : "Tìm kiếm xuyên A1–B2",
                            isActive: showSearch,
                            size: 32
                        ) {
                            withAnimation(AppTheme.Motion.spring) {
                                showSearch.toggle()
                                if !showSearch { searchQuery = "" }
                            }
                        }
                    }

                    if showSearch {
                        ExpandableSearchBar(
                            text: $searchQuery,
                            placeholder: "Tìm xuyên A1–B2 (vd: être, subjonctif, mạo từ...)"
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    } else {
                        SegmentedPillControl(
                            selection: $browseMode,
                            options: [
                                SegmentedPillOption(value: .byLevel, title: "Theo cấp độ", badge: store.selectedLevel.rawValue),
                                SegmentedPillOption(value: .bySpiral, title: "Xoắn ốc A1→B2", badge: "\(store.catalog?.concepts.count ?? 0)")
                            ]
                        )
                    }
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        globalSearchResults
                    } else {
                        if let rec = recommendedEntry, let recUnit = store.unit(for: rec.id) {
                            smartResumeCard(entry: rec, unit: recUnit)
                        }

                        if browseMode == .byLevel {
                            cefrLevelStrip
                            selectedLevelModules
                        } else {
                            spiralConceptBrowser
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: 960)
                .frame(maxWidth: .infinity)
            }
            .background(AppTheme.pageBg)
        }
    }

    // MARK: - 1. Smart Resume Card

    private func smartResumeCard(entry: UnitIndexEntry, unit: GrammarUnit) -> some View {
        let palette = DomainPalette.forCEFR(entry.cefr)
        let record = progressRecords.first(where: { $0.unitId == entry.id })
        let done = record?.completedExerciseIds.count ?? 0
        let fraction = Double(done) / Double(max(1, unit.exercises.count))

        return Button {
            withAnimation(AppTheme.Motion.spring) {
                activeUnit = unit
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(done > 0 ? "TIẾP TỤC HỌC" : "GỢI Ý BẮT ĐẦU")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(palette.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.softBg))
                        .overlay(Capsule().stroke(palette.border, lineWidth: 1))

                    Text(entry.shortCode)
                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)

                    Spacer()

                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(palette.solid)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.titleFr)
                        .font(AppTheme.FontStyle.cardTitle)
                        .foregroundStyle(AppTheme.textPrimary)
                    Text(entry.titleVi)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }

                HStack(spacing: 10) {
                    FlatProgressBar(value: fraction, color: palette.solid, height: 6)
                    Text("\(done)/\(unit.exercises.count) bài")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(palette.border, lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. CEFR Level Switcher Strip (A1 · A2 · B1 · B2)

    private var cefrLevelStrip: some View {
        let levels = store.catalog?.levels ?? []
        return HStack(spacing: 8) {
            ForEach(levels) { level in
                let isSelected = store.selectedLevel == level.cefr
                let palette = DomainPalette.forCEFR(level.cefr)
                let readyCount = level.availableUnitIds.count

                Button {
                    withAnimation(AppTheme.Motion.spring) {
                        store.selectedLevel = level.cefr
                        openModuleId = store.manifest(for: level.cefr)?.modules.first?.id
                    }
                } label: {
                    VStack(spacing: 3) {
                        Text(level.code)
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(isSelected ? .white : (readyCount > 0 ? palette.text : AppTheme.textMuted))
                        Text(readyCount > 0 ? "\(readyCount) bài sẵn" : "Sẵn sàng")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isSelected ? .white.opacity(0.9) : AppTheme.textSubtle)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(isSelected ? palette.solid : AppTheme.cardBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(isSelected ? palette.solid : AppTheme.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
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
                        Text("Khung \(summary.code) đã nối xoắn ốc với A1. Thêm file vào data/levels/\(summary.id)/units/ và chạy sync_resources.sh để mở khóa ngay.")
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
                let isOpen = openModuleId == module.id
                let readyInMod = units.filter(\.isAvailable).count

                AccordionCard(
                    isOpen: isOpen,
                    onToggle: {
                        openModuleId = isOpen ? nil : module.id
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
                                Text("\(units.count) bài")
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
                            Text("\(readyInMod) mở")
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
            ErrorRetryCard(title: "Không tải được danh mục", message: err) {
                store.loadBundledContent()
            }
        }
    }

    // MARK: - 4. Cross-Level Spiral Grammar Map (A1 -> A2 -> B1 -> B2)

    private var spiralConceptBrowser: some View {
        let concepts = store.catalog?.concepts ?? []
        let activeConcept = concepts.first(where: { $0.id == selectedConceptId }) ?? concepts.first

        return VStack(alignment: .leading, spacing: 12) {
            FilterPillStrip(
                selection: $selectedConceptId,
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
        let hits = store.graph?.search(query: searchQuery) ?? []
        return VStack(alignment: .leading, spacing: 10) {
            Text("KẾT QUẢ XUYÊN A1–B2 (\(hits.count))")
                .font(AppTheme.FontStyle.microHeader)
                .foregroundStyle(AppTheme.textMuted)

            if hits.isEmpty {
                EmptyDashedState(
                    icon: "magnifyingglass",
                    title: "Không tìm thấy chủ điểm « \(searchQuery) »",
                    subtitle: "Thử tìm bằng tiếng Pháp hoặc tiếng Việt không dấu (vd: etre, subjonctif, mao tu).",
                    ctaTitle: "Xóa tìm kiếm",
                    onCTA: { searchQuery = "" }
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
                withAnimation(AppTheme.Motion.spring) {
                    activeUnit = unit
                }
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
                            Text("\(done)/\(unit.exercises.count) bài tập")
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
