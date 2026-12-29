import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct SelfEvaluationView: View {
    @Environment(CurriculumStore.self) private var store
    @Environment(AppSettingsStore.self) private var settings

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var evalRecords: [AutoEvaluationRecord] { modelContext.evalRecords }
    private var progressRecords: [UnitProgressRecord] { modelContext.progressRecords }
    #else
    @Environment(\.modelContext) private var modelContext
    @Query private var evalRecords: [AutoEvaluationRecord]
    @Query private var progressRecords: [UnitProgressRecord]
    #endif

    @State private var selectedLevel: CEFRLevel = .a1

    private var criteria: [AutoEvaluationCriterion] {
        store.manifest(for: selectedLevel)?.autoEvaluation ?? []
    }

    private var masteredCount: Int {
        criteria.filter { currentLevel(for: $0.id) == .toujours }.count
    }

    private var familiarCount: Int {
        criteria.filter { currentLevel(for: $0.id) == .souvent }.count
    }

    private var readinessPercent: Double {
        guard !criteria.isEmpty else { return 0 }
        let total = criteria.reduce(0.0) { $0 + currentLevel(for: $1.id).scoreWeight }
        return (total / Double(criteria.count)) * 100.0
    }

    private var totalXP: Int {
        progressRecords.reduce(0) { $0 + $1.xpEarned }
    }

    var body: some View {
        VStack(spacing: 0) {
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        ProfileAvatarView(
                            imageData: settings.avatarImageData,
                            initials: settings.userInitials,
                            size: 38,
                            palette: DomainPalette.forCEFR(selectedLevel)
                        )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(settings.displayName)
                                .font(AppTheme.FontStyle.pageTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                                .lineLimit(1)
                            Text("Auto-évaluation · Self-Assessment")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Spacer()
                        Text("\(totalXP) XP")
                            .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(DomainPalette.orange.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(DomainPalette.orange.softBg))
                    }

                    SegmentedPillControl(
                        selection: $selectedLevel,
                        options: CEFRLevel.allCases.map { lvl in
                            SegmentedPillOption(value: lvl, title: lvl.rawValue)
                        }
                    )
                }
            }

            ResettableScrollView(trigger: selectedLevel) {
                VStack(alignment: .leading, spacing: 14) {
                    readinessSummaryCard

                    Text("CEFR \(selectedLevel.rawValue) CRITERIA (\(criteria.count))")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)

                    ForEach(criteria) { criterion in
                        criterionCard(criterion)
                    }
                }
                .padding(16)
                .frame(maxWidth: 960)
                .frame(maxWidth: .infinity)
            }
            .background(Color.clear)
        }
        .onAppear {
            selectedLevel = store.selectedLevel
        }
    }

    private var readinessSummaryCard: some View {
        let total = max(1, criteria.count)
        return HStack(spacing: 16) {
            CircularScoreGauge(percent: readinessPercent, size: 78, lineWidth: 7, subtitle: selectedLevel.rawValue)

            VStack(alignment: .leading, spacing: 8) {
                Text("\(selectedLevel.rawValue) Readiness")
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(AppTheme.textPrimary)

                MultiSegmentProgressBar(
                    primaryFraction: Double(masteredCount) / Double(total),
                    secondaryFraction: Double(familiarCount) / Double(total),
                    height: 6
                )

                HStack(spacing: 12) {
                    Label("\(masteredCount) Mastered", systemImage: "circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DomainPalette.emerald.text)
                    Label("\(familiarCount) Familiar", systemImage: "circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DomainPalette.amber.text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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

    private func criterionCard(_ criterion: AutoEvaluationCriterion) -> some View {
        let level = currentLevel(for: criterion.id)
        return VStack(alignment: .leading, spacing: 10) {
            SelectableFrenchText(
                text: criterion.statementFr,
                fontSize: 13.5,
                weight: .medium,
                color: AppTheme.textPrimary
            )
            Text(criterion.statementVi)
                .font(AppTheme.FontStyle.caption)
                .foregroundStyle(AppTheme.textMuted)

            if !criterion.linkedUnitIds.isEmpty {
                FlowChipLayout(spacing: 5) {
                    ForEach(criterion.linkedUnitIds, id: \.self) { uid in
                        if let entry = store.graph?.allUnitsById[uid] {
                            Text("\(entry.cefr.rawValue) · U\(entry.unitNumber)")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(DomainPalette.forCEFR(entry.cefr).text)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(DomainPalette.forCEFR(entry.cefr).softBg))
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                ForEach(SelfEvaluationLevel.allCases, id: \.self) { option in
                    let isSelected = option == level
                    let palette = paletteForLevel(option)
                    Button {
                        withAnimation(AppTheme.Motion.quick) {
                            setLevel(option, for: criterion.id)
                        }
                    } label: {
                        Text(option.labelFr)
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(isSelected ? palette.solid : AppTheme.subtleBg)
                            )
                            .foregroundStyle(isSelected ? .white : AppTheme.textMuted)
                    }
                    .buttonStyle(.plain)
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

    private func currentLevel(for id: String) -> SelfEvaluationLevel {
        evalRecords.first(where: { $0.criterionId == id })?.level ?? .pasEncore
    }

    private func setLevel(_ level: SelfEvaluationLevel, for id: String) {
        if let existing = evalRecords.first(where: { $0.criterionId == id }) {
            existing.level = level
        } else {
            modelContext.insert(
                AutoEvaluationRecord(criterionId: id, levelId: selectedLevel.levelId, level: level)
            )
        }
        try? modelContext.save()
    }

    private func paletteForLevel(_ level: SelfEvaluationLevel) -> DomainPalette {
        switch level {
        case .pasEncore: return .indigo
        case .souvent: return .amber
        case .toujours: return .emerald
        }
    }
}
