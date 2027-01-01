import SwiftUI
import GrammaireCore

struct CrosswordGridView: View {
    let exercise: Exercise
    let payload: CrosswordGridPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @State private var userGrid: [CrosswordCoord: String] = [:]
    @State private var selectedCoord: CrosswordCoord?
    @State private var activeWordId: String?
    @State private var evaluation: EvaluationResult?
    @State private var hasAttemptedGrid: Bool = false

    private var solutionMap: [CrosswordCoord: String] {
        (try? AnswerEvaluator.buildCrosswordSolution(payload: payload)) ?? [:]
    }

    private var solutionCoords: Set<CrosswordCoord> {
        Set(solutionMap.keys)
    }

    private var prefilledMap: [CrosswordCoord: String] {
        Dictionary(uniqueKeysWithValues: payload.prefilledCells.map {
            (CrosswordCoord(row: $0.row, col: $0.col), $0.letter.uppercased())
        })
    }

    /// Responsive cell size so wide crosswords (up to 24 columns in A2 U4 Ex 7) stay comfortable.
    private var cellSize: CGFloat {
        if payload.cols <= 7 { return 42 }
        if payload.cols <= 12 { return 36 }
        return 30
    }

    /// 1-based clue number displayed at the starting cell of each word.
    private var startCellNumbers: [CrosswordCoord: Int] {
        var map: [CrosswordCoord: Int] = [:]
        for (idx, word) in payload.words.enumerated() {
            let coord = CrosswordCoord(row: word.row, col: word.col)
            if map[coord] == nil {
                map[coord] = idx + 1
            }
        }
        return map
    }

    private func coords(for word: CrosswordGridPayload.WordEntry) -> [CrosswordCoord] {
        let len = word.answer.count
        return (0..<len).map { offset in
            let r = word.direction == .across ? word.row : word.row + offset
            let c = word.direction == .across ? word.col + offset : word.col
            return CrosswordCoord(row: r, col: c)
        }
    }

    private func wordsContaining(_ coord: CrosswordCoord) -> [CrosswordGridPayload.WordEntry] {
        payload.words.filter { coords(for: $0).contains(coord) }
    }

    private var activeWord: CrosswordGridPayload.WordEntry? {
        if let activeWordId, let match = payload.words.first(where: { $0.id == activeWordId }) {
            return match
        }
        if let selectedCoord {
            return wordsContaining(selectedCoord).first
        }
        return payload.words.first
    }

    private var activeWordCoords: Set<CrosswordCoord> {
        guard let activeWord else { return [] }
        return Set(coords(for: activeWord))
    }

    private var letterPadRows: [[String]] {
        let uniqueLetters = Set(
            payload.words.flatMap { $0.answer.uppercased().map { String($0) } }
        ).sorted { $0.localizedCompare($1) == .orderedAscending }
        let keys = uniqueLetters + ["⌫"]
        let rowSize = keys.count <= 12 ? 6 : 7
        return stride(from: 0, to: keys.count, by: rowSize).map { idx in
            Array(keys[idx..<min(idx + rowSize, keys.count)])
        }
    }

    private var summaryAudioTranscript: String {
        payload.words.map { $0.answer.lowercased() }.joined(separator: ", ") + "."
    }

    var body: some View {
        ResettableScrollView(trigger: exercise.id) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: evaluation != nil ? 1.0 : Double(filledCount) / Double(max(1, solutionCoords.count)),
                    counterText: "\(filledCount)/\(solutionCoords.count)"
                )

                // Interactive Crossword Grid
                ScrollView(.horizontal, showsIndicators: payload.cols > 7) {
                    VStack(spacing: cellSize <= 32 ? 3 : 4) {
                        ForEach(0..<payload.rows, id: \.self) { row in
                            HStack(spacing: cellSize <= 32 ? 3 : 4) {
                                ForEach(0..<payload.cols, id: \.self) { col in
                                    let coord = CrosswordCoord(row: row, col: col)
                                    if solutionCoords.contains(coord) {
                                        cellButton(coord: coord)
                                    } else {
                                        Color.clear
                                            .frame(width: cellSize, height: cellSize)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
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

                // Active Clue Focus Banner (always visible right above the letter pad!)
                if let activeWord, evaluation == nil {
                    let wordIdx = (payload.words.firstIndex(where: { $0.id == activeWord.id }) ?? 0) + 1
                    HStack(spacing: 8) {
                        Text("\(wordIdx)\(activeWord.direction == .across ? "→" : "↓")")
                            .font(.system(size: 12, weight: .heavy).monospacedDigit())
                            .foregroundStyle(DomainPalette.blue.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(DomainPalette.blue.softBg))

                        Text("\(activeWord.clueVi) (\(activeWord.answer.count) chữ)")
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if selectedCoord != nil {
                            Button {
                                revealSelectedCellHint()
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "lightbulb.fill")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("Hint")
                                        .font(AppTheme.FontStyle.micro)
                                }
                                .foregroundStyle(DomainPalette.amber.text)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(DomainPalette.amber.softBg))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(AppTheme.cardBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(DomainPalette.blue.border, lineWidth: 1)
                    )
                }

                // Compact French Letter Pad
                if evaluation == nil {
                    VStack(spacing: 8) {
                        ForEach(letterPadRows, id: \.self) { row in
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

                        PrimaryCTAButton(title: "Check") {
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

                // Interactive Clues (tap any clue to jump straight to that word!)
                VStack(alignment: .leading, spacing: 8) {
                    Text("CLUES (CHẠM ĐỂ CHỌN TỪ)")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    FlowChipLayout(spacing: 6) {
                        ForEach(Array(payload.words.enumerated()), id: \.element.id) { idx, word in
                            let isCurrentWord = activeWord?.id == word.id && evaluation == nil
                            let wordCompleted = coords(for: word).allSatisfy { !(userGrid[$0] ?? "").isEmpty }
                            Button {
                                guard evaluation == nil else { return }
                                selectWord(word)
                            } label: {
                                Text("\(idx + 1)\(word.direction == .across ? "→" : "↓") \(word.clueVi) (\(word.answer.count))")
                                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(
                                        isCurrentWord ? DomainPalette.blue.text :
                                        wordCompleted ? DomainPalette.emerald.text : AppTheme.textBody
                                    )
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                            .fill(
                                                isCurrentWord ? DomainPalette.blue.softBg :
                                                wordCompleted ? DomainPalette.emerald.softBg : AppTheme.subtleBg
                                            )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                            .stroke(isCurrentWord ? DomainPalette.blue.solid : Color.clear, lineWidth: 1.2)
                                    )
                            }
                            .buttonStyle(.plain)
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

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation,
                        audioTranscript: summaryAudioTranscript,
                        onNext: {
                            onFinished(evaluation.status == .incorrect ? 0 : 1, 1)
                        },
                        nextLabel: "Results",
                        onRetry: retryGrid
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
        let isSelected = selectedCoord == coord && evaluation == nil
        let isInActiveWord = activeWordCoords.contains(coord) && evaluation == nil
        let value = userGrid[coord] ?? ""
        let clueNum = startCellNumbers[coord]

        let bg: Color
        let fg: Color
        let border: Color

        if evaluation != nil {
            let expected = (solutionMap[coord] ?? "").uppercased()
            let typed = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if typed == expected {
                bg = DomainPalette.emerald.softBg
                fg = DomainPalette.emerald.text
                border = DomainPalette.emerald.border
            } else if !typed.isEmpty && AnswerEvaluator.foldDiacritics(typed) == AnswerEvaluator.foldDiacritics(expected) {
                bg = DomainPalette.amber.softBg
                fg = DomainPalette.amber.text
                border = DomainPalette.amber.solid
            } else {
                bg = DomainPalette.rose.softBg
                fg = DomainPalette.rose.text
                border = DomainPalette.rose.solid
            }
        } else {
            bg = isPrefilled ? AppTheme.subtleBg :
                 isSelected ? AppTheme.selectedBg :
                 isInActiveWord ? DomainPalette.blue.softBg.opacity(0.55) : AppTheme.inputBg
            fg = isSelected ? AppTheme.accent :
                 isPrefilled ? AppTheme.textMuted : AppTheme.textPrimary
            border = isSelected ? AppTheme.selectedBorder :
                     isInActiveWord ? DomainPalette.blue.border : AppTheme.inputBorder
        }

        return Button {
            guard evaluation == nil else { return }
            handleCellTap(coord: coord, isPrefilled: isPrefilled)
        } label: {
            ZStack(alignment: .topLeading) {
                Text(value)
                    .font(.system(size: cellSize <= 32 ? 14 : 17, weight: .bold).monospaced())
                    .frame(width: cellSize, height: cellSize)

                if let clueNum {
                    Text("\(clueNum)")
                        .font(.system(size: cellSize <= 32 ? 7.5 : 8.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(AppTheme.textSubtle)
                        .padding(.top, 2)
                        .padding(.leading, 3)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                    .fill(bg)
            )
            .foregroundStyle(fg)
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                    .stroke(border, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func handleCellTap(coord: CrosswordCoord, isPrefilled: Bool) {
        let matchingWords = wordsContaining(coord)
        if selectedCoord == coord && matchingWords.count > 1 {
            // Toggle between across and down when tapping an already-selected intersection!
            if let currentId = activeWordId,
               let nextWord = matchingWords.first(where: { $0.id != currentId }) {
                activeWordId = nextWord.id
            }
        } else if let first = matchingWords.first(where: { $0.id == activeWordId }) ?? matchingWords.first {
            activeWordId = first.id
        }

        if !isPrefilled {
            selectedCoord = coord
        } else if let active = activeWord {
            let editable = coords(for: active).filter { prefilledMap[$0] == nil }
            selectedCoord = editable.first(where: { (userGrid[$0] ?? "").isEmpty }) ?? editable.first
        }
    }

    private func selectWord(_ word: CrosswordGridPayload.WordEntry) {
        activeWordId = word.id
        let editable = coords(for: word).filter { prefilledMap[$0] == nil }
        selectedCoord = editable.first(where: { (userGrid[$0] ?? "").isEmpty }) ?? editable.first
    }

    private func seedPrefilled() {
        for (coord, letter) in prefilledMap {
            userGrid[coord] = letter
        }
        if activeWordId == nil, let firstWord = payload.words.first {
            selectWord(firstWord)
        } else if selectedCoord == nil {
            selectedCoord = solutionCoords
                .filter { prefilledMap[$0] == nil }
                .sorted { ($0.row, $0.col) < ($1.row, $1.col) }
                .first
        }
    }

    private func revealSelectedCellHint() {
        guard let coord = selectedCoord, prefilledMap[coord] == nil,
              let expected = solutionMap[coord] else { return }
        handleKeyTap(expected)
    }

    private func handleKeyTap(_ key: String) {
        guard let coord = selectedCoord else { return }
        if key == "⌫" {
            if !(userGrid[coord] ?? "").isEmpty {
                userGrid[coord] = ""
            } else if let word = activeWord {
                // Step backwards along active word if current cell is already empty
                let editable = coords(for: word).filter { prefilledMap[$0] == nil }
                if let pos = editable.firstIndex(of: coord), pos > 0 {
                    let prev = editable[pos - 1]
                    selectedCoord = prev
                    userGrid[prev] = ""
                }
            }
            return
        }

        userGrid[coord] = key

        // Advance along the active word first, then move to the next incomplete word!
        if let word = activeWord {
            let wordCells = coords(for: word).filter { prefilledMap[$0] == nil }
            if let pos = wordCells.firstIndex(of: coord) {
                let tail = wordCells[(pos + 1)...]
                if let nextInWord = tail.first(where: { (userGrid[$0] ?? "").isEmpty }) ?? tail.first {
                    selectedCoord = nextInWord
                    return
                }
            }
            if let anyEmptyInWord = wordCells.first(where: { (userGrid[$0] ?? "").isEmpty }) {
                selectedCoord = anyEmptyInWord
                return
            }
        }

        // Current word is full -> jump to next word with an empty cell
        for w in payload.words {
            let editable = coords(for: w).filter { prefilledMap[$0] == nil }
            if let nextEmpty = editable.first(where: { (userGrid[$0] ?? "").isEmpty }) {
                activeWordId = w.id
                selectedCoord = nextEmpty
                return
            }
        }
    }

    private func checkGrid() {
        let result = AnswerEvaluator.evaluateCrossword(userGrid: userGrid, payload: payload)
        withAnimation(AppTheme.Motion.flip) {
            evaluation = result
        }
        if !hasAttemptedGrid {
            hasAttemptedGrid = true
            onItemEvaluated(exercise.id, exercise.instructionFr, "grid_submitted", result)
        }
    }

    private func retryGrid() {
        let solution = solutionMap
        withAnimation(AppTheme.Motion.quick) {
            evaluation = nil
            for (coord, expected) in solution where prefilledMap[coord] == nil {
                let typed = (userGrid[coord] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if typed != expected.uppercased() {
                    userGrid[coord] = ""
                }
            }
            for w in payload.words {
                let editable = coords(for: w).filter { prefilledMap[$0] == nil }
                if let firstWrong = editable.first(where: { (userGrid[$0] ?? "").isEmpty }) {
                    activeWordId = w.id
                    selectedCoord = firstWrong
                    return
                }
            }
        }
    }
}
