import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct UnitDetailView: View {
    let unit: GrammarUnit
    let onBack: () -> Void
    var onJumpToUnit: ((GrammarUnit) -> Void)? = nil

    @Environment(CurriculumStore.self) private var store
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var progressRecords: [UnitProgressRecord] { modelContext.progressRecords }
    #else
    @Environment(\.modelContext) private var modelContext
    @Query private var progressRecords: [UnitProgressRecord]
    #endif

    @State private var activeExercise: Exercise?

    private var segment: UnitDetailSegment {
        settings.roadmapUnitSegments[unit.id] ?? .theory
    }

    private var segmentBinding: Binding<UnitDetailSegment> {
        Binding(
            get: { settings.roadmapUnitSegments[unit.id] ?? .theory },
            set: { settings.roadmapUnitSegments[unit.id] = $0 }
        )
    }

    private var record: UnitProgressRecord? {
        progressRecords.first(where: { $0.unitId == unit.id })
    }

    private var levelPalette: DomainPalette {
        DomainPalette.forCEFR(unit.cefr)
    }

    private var prerequisites: [UnitIndexEntry] {
        store.graph?.prerequisites(for: unit.id) ?? []
    }

    private var nextInSpiral: [UnitIndexEntry] {
        store.graph?.nextInSpiral(for: unit.id) ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            SubPageHeaderBar(
                title: "\(unit.cefrLevel) · Unité \(unit.unitNumber)",
                subtitle: unit.titleFr,
                onBack: onBack
            ) {
                Text("\(unit.estimatedMinutes)m")
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(levelPalette.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(levelPalette.softBg))
            }

            ResettableScrollView(trigger: "\(unit.id)|\(segment)") {
                VStack(alignment: .leading, spacing: 14) {
                    unitBanner

                    if !prerequisites.isEmpty || !nextInSpiral.isEmpty {
                        spiralLinksCard
                    }

                    SegmentedPillControl(
                        selection: segmentBinding,
                        options: [
                            SegmentedPillOption(value: .theory, title: "Theory"),
                            SegmentedPillOption(value: .exercises, title: "Exercise", badge: "\(unit.exercises.count)")
                        ]
                    )

                    if segment == .theory {
                        theoryContent
                    } else {
                        exercisesListContent
                    }
                }
                .padding(16)
                .frame(maxWidth: 960)
                .frame(maxWidth: .infinity)
            }
            .background(Color.clear)
        }
        .background(AppBackgroundView())
        .presentExercise(item: $activeExercise) { exercise in
            ExerciseSessionView(unit: unit, exercise: exercise)
        }
        .onAppear {
            settings.activeStudyUnitCode = "\(unit.cefrLevel) · U\(unit.unitNumber)"
        }
    }

    private var unitBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(unit.cefrLevel) · UNITÉ \(unit.unitNumber) · \(unit.sourcePages.count > 1 ? "PAGES" : "PAGE") \(unit.sourcePages.map(String.init).joined(separator: ", "))")
                .font(.system(size: 10.5, weight: .heavy))
                .foregroundStyle(levelPalette.text)
            SelectableFrenchText(
                text: unit.titleFr,
                fontSize: 22,
                weight: .heavy,
                color: AppTheme.textPrimary
            )
            Text(unit.titleVi)
                .font(AppTheme.FontStyle.body)
                .foregroundStyle(AppTheme.textMuted)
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
    }

    private var spiralLinksCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppTheme.accent)
                Text("CROSS-LEVEL (A1 → B2)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)
            }

            if !prerequisites.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Previous:")
                        .font(AppTheme.FontStyle.micro)
                        .foregroundStyle(AppTheme.textMuted)
                    FlowChipLayout(spacing: 6) {
                        ForEach(prerequisites) { pre in
                            spiralPill(entry: pre, prefix: "←")
                        }
                    }
                }
            }

            if !nextInSpiral.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Next:")
                        .font(AppTheme.FontStyle.micro)
                        .foregroundStyle(AppTheme.textMuted)
                    FlowChipLayout(spacing: 6) {
                        ForEach(nextInSpiral) { nxt in
                            spiralPill(entry: nxt, prefix: "→")
                        }
                    }
                }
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
                .stroke(AppTheme.selectedBorder.opacity(0.45), lineWidth: 1)
        )
    }

    private func spiralPill(entry: UnitIndexEntry, prefix: String) -> some View {
        let target = store.unit(for: entry.id)
        let palette = DomainPalette.forCEFR(entry.cefr)

        return Button {
            if let target {
                onJumpToUnit?(target)
            }
        } label: {
            Text("\(prefix) \(entry.shortCode): \(entry.titleFr)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(target != nil ? palette.text : AppTheme.textMuted)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(target != nil ? palette.softBg : AppTheme.subtleBg)
                )
                .overlay(
                    Capsule().stroke(target != nil ? palette.border : AppTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(target == nil)
    }

    private var theoryContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            SelectableFrenchText(
                text: unit.grammarLesson.summaryVi,
                fontSize: 13.5,
                weight: .regular,
                color: AppTheme.textBody
            )
            .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(levelPalette.softBg)
                )

            ForEach(unit.grammarLesson.tables) { table in
                grammarTableCard(table)
            }

            ForEach(unit.grammarLesson.rules) { rule in
                grammarRuleCard(rule)
            }

            PrimaryCTAButton(title: "Got it — Start Exercises", icon: "arrow.right") {
                markTheoryCompleted()
                withAnimation(AppTheme.Motion.spring) {
                    settings.roadmapUnitSegments[unit.id] = .exercises
                }
            }
        }
    }

    private func columnWeights(for table: GrammarTable, colCount: Int) -> [CGFloat] {
        guard colCount > 0 else { return [] }
        return (0..<colCount).map { col in
            let headerLen = col < table.headers.count ? table.headers[col].count : 0
            let maxCellLen = table.rows.reduce(headerLen) { best, row in
                guard col < row.count else { return best }
                return max(best, row[col].count)
            }
            let clamped = min(42, max(8, maxCellLen))
            return sqrt(CGFloat(clamped))
        }
    }

    private func normalizedHeader(_ header: String) -> String {
        header
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func isVietnameseColumn(header: String) -> Bool {
        let h = normalizedHeader(header)
        return h.contains("nghia")
            || h.contains("tieng viet")
            || h.contains("vietnamese")
            || h.contains("ghi chu")
            || h.contains("sac thai")
            || h.contains("thanh phan")
            || h.contains("thu tu")
            || h.contains("chu so")
            || h.contains("giong / so")
            || h == "dich"
            || h == "registre"
            || h == "loai"
            || h == "gio"
            || h == "so"
            || h == "duoi"
    }

    private func isNonSpokenMetadataColumn(header: String) -> Bool {
        let h = normalizedHeader(header)
        return h == "structure"
            || h.contains("formule")
            || h == "cas"
            || h == "personne"
            || h == "terminaison"
            || h == "pourcentage"
            || h == "categorie"
            || h == "elements"
    }

    private func isRowLabelColumn(header: String, colIdx: Int) -> Bool {
        guard colIdx == 0 else { return false }
        let h = normalizedHeader(header)
        return h == "personne"
            || h == "so"
            || h == "categorie"
            || h == "cas"
            || h == "methode"
            || h == "information"
            || h == "situation"
    }

    private func spokenTextForTableCell(_ cell: String, header: String) -> String? {
        guard !isVietnameseColumn(header: header),
              !isNonSpokenMetadataColumn(header: header) else { return nil }
        var cleaned = cell.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        // Strip Vietnamese parenthetical glosses in mixed label columns (e.g. "Nom (Tên)")
        let h = normalizedHeader(header)
        if h == "information" || h == "situation" {
            cleaned = cleaned.replacingOccurrences(
                of: #"\s*\([^)]*\)"#,
                with: "",
                options: .regularExpression
            )
        }

        cleaned = cleaned
            .replacingOccurrences(of: "‿", with: " ")
            .replacingOccurrences(of: "pers.", with: "personne")
            .replacingOccurrences(of: "/", with: ", ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Skip pure punctuation/dash placeholders
        let hasLettersOrDigits = cleaned.unicodeScalars.contains {
            CharacterSet.alphanumerics.contains($0)
        }
        return hasLettersOrDigits ? cleaned : nil
    }

    private func grammarTableCard(_ table: GrammarTable) -> some View {
        let colCount = max(table.headers.count, table.rows.map(\.count).max() ?? 0)
        let weights = columnWeights(for: table, colCount: colCount)
        let paddedHeaders: [String] = (0..<colCount).map { idx in
            idx < table.headers.count ? table.headers[idx] : ""
        }

        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(table.titleFr)
                    .font(AppTheme.FontStyle.sectionTitle)
                    .foregroundStyle(AppTheme.textPrimary)
                Text(table.titleVi)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            if colCount > 0 {
                VStack(spacing: 0) {
                    // Unified Header Row
                    ProportionalTableRowLayout(weights: weights) {
                        ForEach(Array(paddedHeaders.enumerated()), id: \.offset) { colIdx, header in
                            Text(header)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .overlay(alignment: .trailing) {
                                    if colIdx < colCount - 1 {
                                        Rectangle()
                                            .fill(Color.white.opacity(0.20))
                                            .frame(width: 1)
                                    }
                                }
                        }
                    }
                    .background(levelPalette.solid)

                    // Unified Body Rows (full-width continuous background + aligned vertical dividers)
                    ForEach(Array(table.rows.enumerated()), id: \.offset) { rowIdx, row in
                        let paddedRow: [String] = (0..<colCount).map { idx in
                            idx < row.count ? row[idx] : ""
                        }

                        Rectangle()
                            .fill(AppTheme.divider)
                            .frame(height: 1)

                        ProportionalTableRowLayout(weights: weights) {
                            ForEach(Array(paddedRow.enumerated()), id: \.offset) { colIdx, cell in
                                let header = paddedHeaders[colIdx]
                                let isViCol = isVietnameseColumn(header: header)
                                let isRowLabel = isRowLabelColumn(header: header, colIdx: colIdx)
                                let spokenText = spokenTextForTableCell(cell, header: header)
                                let speakAction: (() -> Void)? = spokenText.map { textToSpeak in
                                    {
                                        speech.speakFrench(
                                            textToSpeak,
                                            slow: settings.slowSpeechDefault
                                        )
                                    }
                                }

                                ZStack(alignment: .topLeading) {
                                    if let speakAction {
                                        Color.clear
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                speakAction()
                                            }
                                    }

                                    if isViCol {
                                        Text(cell)
                                            .font(.system(size: 12.5, weight: .regular))
                                            .foregroundStyle(AppTheme.textMuted)
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .padding(.vertical, 8)
                                            .padding(.horizontal, 8)
                                    } else {
                                        SelectableFrenchText(
                                            text: cell,
                                            fontSize: isRowLabel ? 11.5 : 13.5,
                                            weight: isRowLabel ? .bold : .medium,
                                            color: AppTheme.textPrimary,
                                            onSingleTap: speakAction
                                        )
                                        .padding(.vertical, 8)
                                        .padding(.horizontal, 8)
                                    }
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .overlay(alignment: .trailing) {
                                    if colIdx < colCount - 1 {
                                        Rectangle()
                                            .fill(AppTheme.divider)
                                            .frame(width: 1)
                                    }
                                }
                            }
                        }
                        .background(rowIdx.isMultiple(of: 2) ? AppTheme.nestedBg : AppTheme.cardBg)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )
            }

            Text("Tap any French cell to listen.")
                .font(AppTheme.FontStyle.micro)
                .foregroundStyle(AppTheme.textSubtle)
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

    private func grammarRuleCard(_ rule: GrammarRule) -> some View {
        let palette: DomainPalette = {
            switch rule.kind {
            case .attention: return .rose
            case .tipVi: return .amber
            case .registerB2: return .violet
            case .rule: return .blue
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: rule.kind == .attention ? "exclamationmark.triangle.fill" : (rule.kind == .tipVi ? "lightbulb.fill" : "book.fill"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.solid)
                Text(rule.titleVi ?? rule.titleFr ?? "Rule")
                    .font(AppTheme.FontStyle.sectionTitle)
                    .foregroundStyle(palette.text)
            }

            SelectableFrenchText(
                text: rule.bodyFr,
                fontSize: 13.5,
                weight: .medium,
                italic: true,
                color: AppTheme.textPrimary
            )
            SelectableFrenchText(
                text: rule.bodyVi,
                fontSize: 13.5,
                weight: .regular,
                color: AppTheme.textMuted
            )

            if let examples = rule.examples, !examples.isEmpty {
                Rectangle().fill(AppTheme.divider).frame(height: 1)
                ForEach(examples, id: \.self) { ex in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            SelectableFrenchText(
                                text: ex.fr,
                                fontSize: 13.5,
                                weight: .medium,
                                color: AppTheme.textPrimary
                            )
                            Text(ex.vi)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Spacer()
                        IconActionButton(systemName: "speaker.wave.2", label: "Listen to example", size: 32) {
                            let spoken = ex.fr.replacingOccurrences(of: "‿", with: " ")
                            speech.speakFrench(spoken, slow: settings.slowSpeechDefault)
                        }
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
                .stroke(palette.border, lineWidth: 1.2)
        )
    }

    private var exercisesListContent: some View {
        VStack(spacing: 10) {
            ForEach(unit.exercises) { exercise in
                let isDone = record?.completedExerciseIds.contains(exercise.id) ?? false
                Button {
                    activeExercise = exercise
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(isDone ? DomainPalette.emerald.solid : levelPalette.softBg)
                                .frame(width: 38, height: 38)
                            if isDone {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Text("\(exercise.exerciseNumber)")
                                    .font(.system(size: 13, weight: .heavy).monospacedDigit())
                                    .foregroundStyle(levelPalette.text)
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(exerciseBadgeTitle(for: exercise))
                                    .font(.system(size: 10.5, weight: .bold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(levelPalette.softBg))
                                    .foregroundStyle(levelPalette.text)
                                if exercise.hasAudio == true {
                                    Label("Audio", systemImage: "headphones")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundStyle(DomainPalette.rose.text)
                                }
                            }
                            Text(exercise.instructionFr)
                                .font(AppTheme.FontStyle.bodyMedium)
                                .foregroundStyle(AppTheme.textPrimary)
                                .multilineTextAlignment(.leading)
                            Text(exercise.instructionVi)
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textMuted)
                                .multilineTextAlignment(.leading)
                        }

                        Spacer()
                        Image(systemName: "play.circle.fill")
                            .font(.title3)
                            .foregroundStyle(levelPalette.solid)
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
                .buttonStyle(.plain)
            }
        }
    }

    private func exerciseBadgeTitle(for exercise: Exercise) -> String {
        if let diagram = exercise.resolvedLabelDiagramPayload {
            switch diagram.diagramKind {
            case .clock: return "Clock"
            case .postcard: return "Postcard"
            }
        }
        return exercise.type.badgeTitle
    }

    private func markTheoryCompleted() {
        if let existing = record {
            existing.theoryCompleted = true
            existing.lastStudiedAt = Date()
        } else {
            let newRecord = UnitProgressRecord(
                unitId: unit.id,
                levelId: unit.levelId,
                theoryCompleted: true,
                completedExerciseIds: [],
                totalExercises: unit.exercises.count,
                xpEarned: 10
            )
            modelContext.insert(newRecord)
        }
        try? modelContext.save()
    }
}
