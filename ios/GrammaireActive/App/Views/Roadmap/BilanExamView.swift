import SwiftUI
import GrammaireCore

enum BilanStorage {
    static func bestScoreKey(for levelId: String) -> String { "bilan_best_score_\(levelId)" }
    static func lastScoreKey(for levelId: String) -> String { "bilan_last_score_\(levelId)" }

    static func bestScore(for levelId: String) -> Int {
        UserDefaults.standard.integer(forKey: bestScoreKey(for: levelId))
    }

    static func lastScore(for levelId: String) -> Int {
        UserDefaults.standard.integer(forKey: lastScoreKey(for: levelId))
    }

    static func recordScore(_ score: Int, for levelId: String) {
        UserDefaults.standard.set(score, forKey: lastScoreKey(for: levelId))
        if score > bestScore(for: levelId) {
            UserDefaults.standard.set(score, forKey: bestScoreKey(for: levelId))
        }
    }
}

struct BilanExamView: View {
    let exam: BilanExam
    let onOpenUnit: (String) -> Void

    private enum Phase {
        case overview
        case taking
        case report
    }

    private struct SectionResult: Identifiable {
        let id: String
        let section: BilanSection
        let correct: Int
        let total: Int

        var accuracy: Double {
            guard total > 0 else { return 0 }
            return Double(correct) / Double(total)
        }

        var earnedPoints: Int {
            guard total > 0 else { return 0 }
            return Int((Double(section.maxPoints) * accuracy).rounded())
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(CurriculumStore.self) private var store
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var phase: Phase = .overview
    @State private var activeSections: [BilanSection] = []
    @State private var currentSectionIndex: Int = 0
    @State private var sectionResults: [String: SectionResult] = [:]
    @State private var isFullExamRun: Bool = false

    private var palette: DomainPalette {
        DomainPalette.forCEFR(exam.cefr)
    }

    private var currentSection: BilanSection? {
        guard currentSectionIndex >= 0, currentSectionIndex < activeSections.count else { return nil }
        return activeSections[currentSectionIndex]
    }

    private var orderedResults: [SectionResult] {
        activeSections.compactMap { sectionResults[$0.id] }
    }

    private var totalEarnedPoints: Int {
        orderedResults.reduce(0) { $0 + $1.earnedPoints }
    }

    private var totalPossiblePoints: Int {
        activeSections.reduce(0) { $0 + $1.maxPoints }
    }

    var body: some View {
        VStack(spacing: 0) {
            FrostedHeaderBar {
                HStack(spacing: 10) {
                    IconActionButton(systemName: "xmark", label: "Close Bilan", size: 32) {
                        speech.stop()
                        dismiss()
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(exam.titleFr)
                            .font(AppTheme.FontStyle.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text(headerSubtitle)
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if phase == .taking {
                        Button {
                            finishExam()
                        } label: {
                            Text("Finish")
                                .font(AppTheme.FontStyle.control)
                                .foregroundStyle(DomainPalette.rose.text)
                                .padding(.horizontal, 10)
                                .frame(height: 28)
                                .background(Capsule().fill(DomainPalette.rose.softBg))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            switch phase {
            case .overview:
                ResettableScrollView(trigger: "overview") {
                    overviewContent
                        .padding(16)
                        .frame(maxWidth: 760)
                        .frame(maxWidth: .infinity)
                }
            case .taking:
                if let sec = currentSection {
                    activeSectionContent(sec)
                }
            case .report:
                ResettableScrollView(trigger: "report") {
                    reportContent
                        .padding(16)
                        .frame(maxWidth: 760)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .background(AppBackgroundView())
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            speech.stop()
            dismiss()
        }
        .onDisappear {
            speech.stop()
        }
    }

    private var headerSubtitle: String {
        switch phase {
        case .overview:
            return "\(exam.sections.count) bài tập · \(exam.totalPoints) điểm · tr. \(exam.sourcePages.first ?? 78)–\(exam.sourcePages.last ?? 83)"
        case .taking:
            if let sec = currentSection {
                return "Bài \(currentSectionIndex + 1)/\(activeSections.count) · Ex \(sec.exerciseNumber): \(sec.titleFr)"
            }
            return exam.titleVi
        case .report:
            return "Báo cáo chẩn đoán & gợi ý ôn tập \(exam.cefrLevel)"
        }
    }

    // MARK: - 1. Overview & Mode Picker

    private var overviewContent: some View {
        let best = BilanStorage.bestScore(for: exam.levelId)
        let last = BilanStorage.lastScore(for: exam.levelId)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(palette.softBg)
                            .frame(width: 48, height: 48)
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(palette.solid)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(exam.titleVi)
                            .font(AppTheme.FontStyle.cardTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("Chẩn đoán điểm yếu từng chuyên đề ngữ pháp và dẫn thẳng về đúng Unité cần ôn lại.")
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }

                HStack(spacing: 10) {
                    statChip(label: "EXERCISES", value: "\(exam.sections.count)", palette: palette)
                    statChip(label: "TOTAL PTS", value: "\(exam.totalPoints)", palette: .amber)
                    statChip(label: "BEST SCORE", value: best > 0 ? "\(best)/\(exam.totalPoints)" : "—", palette: .emerald)
                }

                if last > 0 {
                    Text("Lần thi gần nhất: \(last)/\(exam.totalPoints) điểm (\(Int((Double(last) / Double(max(1, exam.totalPoints)) * 100).rounded()))%)")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                }

                HStack(spacing: 10) {
                    PrimaryCTAButton(
                        title: "Thi trọn bộ (\(exam.sections.count) bài)",
                        icon: "play.fill",
                        tint: palette.solid
                    ) {
                        startSections(exam.sections, fullRun: true)
                    }
                }

                Button {
                    // Quick diagnostic: sample 6 representative sections covering core A2 pillars
                    let keyNumbers: Set<Int> = [1, 7, 9, 10, 21, 23]
                    let quick = exam.sections.filter { keyNumbers.contains($0.exerciseNumber) }
                    startSections(quick.isEmpty ? Array(exam.sections.prefix(6)) : quick, fullRun: false)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("Chẩn đoán nhanh (6 chuyên đề trọng tâm A2)")
                            .font(AppTheme.FontStyle.control)
                    }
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
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )

            Text("HOẶC CHỌN TỪNG BÀI BILAN (\(exam.sections.count))")
                .font(AppTheme.FontStyle.microHeader)
                .foregroundStyle(AppTheme.textMuted)

            VStack(spacing: 8) {
                ForEach(exam.sections) { sec in
                    Button {
                        startSections([sec], fullRun: false)
                    } label: {
                        HStack(spacing: 10) {
                            Text(String(format: "%02d", sec.exerciseNumber))
                                .font(.system(size: 12, weight: .heavy).monospacedDigit())
                                .foregroundStyle(palette.text)
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                        .fill(palette.softBg)
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(sec.titleFr)
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    Text(sec.titleVi)
                                        .font(AppTheme.FontStyle.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                        .lineLimit(1)
                                    Text("· \(sec.maxPoints) pts")
                                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                        .foregroundStyle(palette.text)
                                }
                            }

                            Spacer()

                            if let firstUnit = sec.linkedUnitIds.first,
                               let entry = store.graph?.allUnitsById[firstUnit] {
                                Text("U\(entry.unitNumber)")
                                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                                    .foregroundStyle(AppTheme.textMuted)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(AppTheme.subtleBg))
                            }

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppTheme.textSubtle)
                        }
                        .padding(11)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.cardBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 2. Active Exam Section

    private func syntheticBilanUnit(for section: BilanSection, exercise: Exercise) -> GrammarUnit {
        GrammarUnit(
            schemaVersion: "2.0.0",
            id: "\(exam.levelId)_bilan_\(section.exerciseNumber)",
            unitNumber: section.exerciseNumber,
            moduleId: "\(exam.levelId)_bilan",
            titleFr: section.titleFr,
            titleVi: section.titleVi,
            subtitleVi: exam.titleVi,
            cefrLevel: exam.cefrLevel,
            sourcePages: [section.sourcePage],
            estimatedMinutes: 5,
            conceptIds: nil,
            prerequisiteUnitIds: nil,
            nextInSpiralUnitIds: nil,
            autoEvaluationIds: nil,
            grammarLesson: GrammarLesson(summaryVi: section.titleVi, tables: [], rules: []),
            exercises: [exercise]
        )
    }

    @ViewBuilder
    private func activeSectionContent(_ section: BilanSection) -> some View {
        let exercise = section.asExercise()
        let onItem: (String, String, String, EvaluationResult) -> Void = { _, _, _, _ in }
        let onFinish: (Int, Int) -> Void = { correct, total in
            sectionResults[section.id] = SectionResult(
                id: section.id,
                section: section,
                correct: correct,
                total: total
            )
            if currentSectionIndex + 1 < activeSections.count {
                withAnimation(AppTheme.Motion.quick) {
                    currentSectionIndex += 1
                }
            } else {
                finishExam()
            }
        }

        VStack(spacing: 0) {
            // Top Bilan progress bar
            HStack(spacing: 10) {
                FlatProgressBar(
                    value: Double(currentSectionIndex) / Double(max(1, activeSections.count)),
                    color: palette.solid,
                    height: 5
                )
                Text("\(currentSectionIndex + 1)/\(activeSections.count)")
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.text)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(AppTheme.cardBg.opacity(0.6))

            Group {
                if let diagramPayload = exercise.resolvedLabelDiagramPayload {
                    LabelDiagramView(
                        exercise: exercise,
                        payload: diagramPayload,
                        onItemEvaluated: onItem,
                        onFinished: onFinish
                    )
                } else {
                    switch section.payload {
                    case .matchingPairs(let payload):
                        MatchingPairsView(
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .inlineChoice(let payload):
                        InlineChoiceView(
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .fillInBlank(let payload):
                        if section.type == .sentenceTransform {
                            SentenceTransformView(
                                exercise: exercise,
                                payload: payload,
                                onItemEvaluated: onItem,
                                onFinished: onFinish
                            )
                        } else {
                            FillInBlankView(
                                exercise: exercise,
                                payload: payload,
                                onItemEvaluated: onItem,
                                onFinished: onFinish
                            )
                        }
                    case .wordOrder(let payload):
                        WordOrderView(
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .crosswordGrid(let payload):
                        CrosswordGridView(
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .categorize(let payload):
                        CategorizeView(
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .listeningLiaison(let payload):
                        ListeningLiaisonView(
                            unit: syntheticBilanUnit(for: section, exercise: exercise),
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .listeningClozePassage(let payload):
                        ListeningClozePassageView(
                            unit: syntheticBilanUnit(for: section, exercise: exercise),
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .freeWriting(let payload):
                        FreeWritingView(
                            unit: syntheticBilanUnit(for: section, exercise: exercise),
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    case .labelDiagram(let payload):
                        LabelDiagramView(
                            exercise: exercise,
                            payload: payload,
                            onItemEvaluated: onItem,
                            onFinished: onFinish
                        )
                    }
                }
            }
            .id(section.id)
        }
    }

    // MARK: - 3. Diagnostic Weakness Report

    private var reportContent: some View {
        let pct = totalPossiblePoints > 0
            ? (Double(totalEarnedPoints) / Double(totalPossiblePoints)) * 100.0
            : 0.0
        let scorePalette = DomainPalette.forScore(pct)
        let weakResults = orderedResults.filter { $0.accuracy < 0.8 }.sorted { $0.accuracy < $1.accuracy }
        let strongResults = orderedResults.filter { $0.accuracy >= 0.8 }

        return VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 14) {
                CircularScoreGauge(
                    percent: pct,
                    size: 96,
                    lineWidth: 8,
                    subtitle: "BILAN \(exam.cefrLevel)"
                )

                Text("\(totalEarnedPoints) / \(totalPossiblePoints) điểm")
                    .font(AppTheme.FontStyle.hero)
                    .foregroundStyle(AppTheme.textPrimary)
                    .monospacedDigit()

                Text(pct >= 80
                     ? "Xuất sắc! Bạn đã nắm vững nền tảng \(exam.cefrLevel)."
                     : "Hoàn thành bài kiểm tra! Xem danh sách chuyên đề cần ôn lại ngay bên dưới.")
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    statChip(label: "ACCURACY", value: "\(Int(pct.rounded()))%", palette: scorePalette)
                    statChip(label: "STRONG", value: "\(strongResults.count)", palette: .emerald)
                    statChip(label: "NEEDS REVIEW", value: "\(weakResults.count)", palette: weakResults.isEmpty ? .emerald : .rose)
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
                    .stroke(AppTheme.border, lineWidth: 1)
            )

            if !weakResults.isEmpty {
                Text("CHUYÊN ĐỀ CẦN ÔN LẠI (NHẤN ĐỂ MỞ ĐÚNG UNITÉ)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(DomainPalette.rose.text)

                VStack(spacing: 8) {
                    ForEach(weakResults) { res in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Ex \(res.section.exerciseNumber) · \(res.section.titleFr)")
                                    .font(AppTheme.FontStyle.bodyMedium)
                                    .foregroundStyle(AppTheme.textPrimary)
                                Spacer()
                                Text("\(res.correct)/\(res.total) (\(Int((res.accuracy * 100).rounded()))%)")
                                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                                    .foregroundStyle(DomainPalette.rose.text)
                            }
                            Text(res.section.titleVi)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textMuted)

                            FlowChipLayout(spacing: 6) {
                                ForEach(res.section.linkedUnitIds, id: \.self) { uid in
                                    if let entry = store.graph?.allUnitsById[uid] {
                                        Button {
                                            dismiss()
                                            onOpenUnit(uid)
                                        } label: {
                                            HStack(spacing: 5) {
                                                Image(systemName: "arrow.right.circle.fill")
                                                    .font(.system(size: 11))
                                                Text("Ôn U\(entry.unitNumber): \(entry.titleFr)")
                                                    .font(.system(size: 11.5, weight: .semibold))
                                                    .lineLimit(1)
                                            }
                                            .foregroundStyle(palette.text)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Capsule().fill(palette.softBg))
                                            .overlay(Capsule().stroke(palette.border, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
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
                                .stroke(DomainPalette.rose.border, lineWidth: 1)
                        )
                    }
                }
            }

            if !strongResults.isEmpty {
                Text("CHUYÊN ĐỀ ĐÃ VỮNG (≥ 80%)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(DomainPalette.emerald.text)

                FlowChipLayout(spacing: 6) {
                    ForEach(strongResults) { res in
                        Text("✓ Ex \(res.section.exerciseNumber) · \(res.section.titleFr) (\(res.earnedPoints)/\(res.section.maxPoints))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DomainPalette.emerald.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(DomainPalette.emerald.softBg))
                    }
                }
            }

            HStack(spacing: 10) {
                PrimaryCTAButton(
                    title: "Quay lại danh sách Bilan",
                    icon: "list.bullet",
                    tint: palette.solid
                ) {
                    phase = .overview
                }
            }
        }
    }

    private func statChip(label: String, value: String, palette: DomainPalette) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 16, weight: .heavy).monospacedDigit())
                .foregroundStyle(palette.text)
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(AppTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(palette.softBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private func startSections(_ sections: [BilanSection], fullRun: Bool) {
        activeSections = sections
        currentSectionIndex = 0
        sectionResults = [:]
        isFullExamRun = fullRun
        phase = .taking
    }

    private func finishExam() {
        if isFullExamRun && totalPossiblePoints == exam.totalPoints {
            BilanStorage.recordScore(totalEarnedPoints, for: exam.levelId)
        }
        phase = .report
    }
}
