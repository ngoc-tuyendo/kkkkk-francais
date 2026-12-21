import SwiftUI
import GrammaireCore

struct CrosswordGridView: View {
    let exercise: Exercise
    let payload: CrosswordGridPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @State private var userGrid: [CrosswordCoord: String] = [:]
    @State private var selectedCoord: CrosswordCoord?
    @State private var evaluation: EvaluationResult?

    private var solutionCoords: Set<CrosswordCoord> {
        let map = (try? AnswerEvaluator.buildCrosswordSolution(payload: payload)) ?? [:]
        return Set(map.keys)
    }

    private var prefilledMap: [CrosswordCoord: String] {
        Dictionary(uniqueKeysWithValues: payload.prefilledCells.map {
            (CrosswordCoord(row: $0.row, col: $0.col), $0.letter.uppercased())
        })
    }

    private let frenchLetters = [
        ["A", "E", "Ê", "I", "M", "N"],
        ["O", "S", "T", "U", "⌫"]
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: evaluation != nil ? 1.0 : Double(filledCount) / Double(max(1, solutionCoords.count)),
                    counterText: "\(filledCount)/\(solutionCoords.count)"
                )

                // Interactive Crossword Grid
                VStack(spacing: 4) {
                    ForEach(0..<payload.rows, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(0..<payload.cols, id: \.self) { col in
                                let coord = CrosswordCoord(row: row, col: col)
                                if solutionCoords.contains(coord) {
                                    cellButton(coord: coord)
                                } else {
                                    Color.clear
                                        .frame(width: 42, height: 42)
                                }
                            }
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .fill(AppTheme.cardBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                // Clues
                VStack(alignment: .leading, spacing: 8) {
                    Text("GỢI Ý")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    FlowChipLayout(spacing: 6) {
                        ForEach(payload.words) { word in
                            Text("\(word.direction == .across ? "→" : "↓") \(word.clueVi) (\(word.answer.count))")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(AppTheme.textBody)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                        .fill(AppTheme.subtleBg)
                                )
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
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                // Compact French Letter Pad
                if evaluation == nil {
                    VStack(spacing: 8) {
                        ForEach(frenchLetters, id: \.self) { row in
                            HStack(spacing: 6) {
                                ForEach(row, id: \.self) { key in
                                    let isDelete = key == "⌫"
                                    Button {
                                        handleKeyTap(key)
                                    } label: {
                                        Text(key)
                                            .font(.system(size: 15, weight: .bold))
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .background(
                                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                                    .fill(isDelete ? DomainPalette.rose.softBg : AppTheme.subtleBg)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                                    .stroke(isDelete ? DomainPalette.rose.border : AppTheme.border, lineWidth: 1)
                                            )
                                            .foregroundStyle(isDelete ? DomainPalette.rose.text : AppTheme.textPrimary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        PrimaryCTAButton(title: "Kiểm tra") {
                            checkGrid()
                        }
                        .padding(.top, 4)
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

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation,
                        audioTranscript: "Je suis, tu es, il est, nous sommes, vous êtes, ils sont.",
                        onNext: {
                            onFinished(evaluation.status == .incorrect ? 0 : 1, 1)
                        },
                        nextLabel: "Kết quả"
                    )
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            seedPrefilled()
        }
    }

    private var filledCount: Int {
        solutionCoords.filter { !(userGrid[$0] ?? "").isEmpty }.count
    }

    private func cellButton(coord: CrosswordCoord) -> some View {
        let isPrefilled = prefilledMap[coord] != nil
        let isSelected = selectedCoord == coord
        let value = userGrid[coord] ?? ""

        return Button {
            guard !isPrefilled, evaluation == nil else { return }
            selectedCoord = coord
        } label: {
            Text(value)
                .font(.system(size: 17, weight: .bold).monospaced())
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .fill(
                            isPrefilled ? AppTheme.subtleBg :
                            isSelected ? AppTheme.selectedBg : AppTheme.inputBg
                        )
                )
                .foregroundStyle(
                    isSelected ? AppTheme.accent :
                    isPrefilled ? AppTheme.textMuted : AppTheme.textPrimary
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .stroke(
                            isSelected ? AppTheme.selectedBorder : AppTheme.inputBorder,
                            lineWidth: isSelected ? 2 : 1
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func seedPrefilled() {
        for (coord, letter) in prefilledMap {
            userGrid[coord] = letter
        }
        if selectedCoord == nil {
            selectedCoord = solutionCoords
                .filter { prefilledMap[$0] == nil }
                .sorted { ($0.row, $0.col) < ($1.row, $1.col) }
                .first
        }
    }

    private func handleKeyTap(_ key: String) {
        guard let coord = selectedCoord else { return }
        if key == "⌫" {
            userGrid[coord] = ""
            return
        }
        userGrid[coord] = key
        let ordered = solutionCoords
            .filter { prefilledMap[$0] == nil }
            .sorted { ($0.row, $0.col) < ($1.row, $1.col) }
        if let nextEmpty = ordered.first(where: { (userGrid[$0] ?? "").isEmpty }) {
            selectedCoord = nextEmpty
        }
    }

    private func checkGrid() {
        let result = AnswerEvaluator.evaluateCrossword(userGrid: userGrid, payload: payload)
        withAnimation(AppTheme.Motion.flip) {
            evaluation = result
        }
        onItemEvaluated(exercise.id, "Grille du verbe être", "grid_submitted", result)
    }
}
