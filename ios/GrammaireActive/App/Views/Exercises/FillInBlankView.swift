import SwiftUI
import GrammaireCore

struct FillInBlankView: View {
    let exercise: Exercise
    let payload: FillInBlankPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var blankInputs: [String] = [""]
    @State private var activeBlankIndex: Int = 0
    @State private var blankResults: [EvaluationResult] = []
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false
    @FocusState private var focusedBlank: Int?

    private var currentItem: FillInBlankPayload.Item {
        payload.items[index]
    }

    private var blankCount: Int {
        max(1, currentItem.blanks.count)
    }

    /// Passages with 4+ blanks (e.g. Prévert poem 16 blanks, long emails) use an interactive inline
    /// passage + synchronized single active input bar so learners never lose track scrolling.
    private var usePassageStepperMode: Bool {
        blankCount >= 4
    }

    private var isDialogueExercise: Bool {
        exercise.type == .dialogueFillBlank
    }

    private enum InlinePiece: Identifiable {
        case word(id: String, text: String)
        case blank(id: String, index: Int)

        var id: String {
            switch self {
            case .word(let id, _): return id
            case .blank(let id, _): return id
            }
        }
    }

    private struct TemplateLine: Identifiable {
        let id: Int
        let speakerLabel: String?
        let isRightBubble: Bool
        let pieces: [InlinePiece]
    }

    /// Splits template into lines while preserving global 0-based blank indices across line breaks.
    private var parsedLines: [TemplateLine] {
        let rawLines = currentItem.template
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var globalBlankIdx = 0
        var speakerIndexMap: [String: Int] = [:]
        var lines: [TemplateLine] = []

        for (lineIdx, rawLine) in rawLines.enumerated() {
            var working = rawLine
            var speaker: String? = nil
            var rightSide = false

            if isDialogueExercise {
                if let colonRange = working.range(of: #"^([A-Za-zÀ-ÖØ-öø-ÿ][A-Za-zÀ-ÖØ-öø-ÿ0-9\s\.\-]{0,18})\s*:\s*"#, options: .regularExpression) {
                    let prefix = String(working[colonRange])
                    let name = prefix.replacingOccurrences(of: ":", with: "").trimmingCharacters(in: .whitespaces)
                    if !name.lowercased().hasPrefix("dialogue") {
                        speaker = name
                        working = String(working[colonRange.upperBound...])
                        let key = name.lowercased()
                        if speakerIndexMap[key] == nil {
                            speakerIndexMap[key] = speakerIndexMap.count
                        }
                        rightSide = (speakerIndexMap[key] ?? 0) % 2 == 1
                    }
                } else if working.hasPrefix("«") {
                    rightSide = lineIdx % 2 == 1
                }
            }

            let segments = working.components(separatedBy: "___")
            var pieces: [InlinePiece] = []
            for (segIdx, seg) in segments.enumerated() {
                let words = seg.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                for (wIdx, w) in words.enumerated() {
                    pieces.append(.word(id: "l\(lineIdx)_s\(segIdx)_w\(wIdx)", text: w))
                }
                if segIdx < segments.count - 1 {
                    let bIdx = globalBlankIdx
                    globalBlankIdx += 1
                    pieces.append(.blank(id: "l\(lineIdx)_b\(bIdx)", index: bIdx))
                }
            }

            lines.append(
                TemplateLine(
                    id: lineIdx,
                    speakerLabel: speaker,
                    isRightBubble: rightSide,
                    pieces: pieces
                )
            )
        }
        return lines
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, payload.items.count)),
                    counterText: "\(index + 1)/\(payload.items.count)"
                )

                VStack(spacing: 14) {
                    if let cue = currentItem.visualCue {
                        VStack(spacing: 6) {
                            Text(cue)
                                .font(.system(size: 48))
                            if let caption = currentItem.visualCaptionVi {
                                Text(caption)
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(AppTheme.textMuted)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.nestedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )
                    }

                    if (exercise.type == .listeningFillBlank || exercise.hasAudio == true),
                       (exercise.audioFile != nil || currentItem.audioTranscriptFr != nil) {
                        HStack(spacing: 8) {
                            PrimaryCTAButton(
                                title: exercise.audioFile != nil ? "Play CD" : "Listen",
                                icon: exercise.audioFile != nil ? "headphones" : "speaker.wave.2.fill",
                                compact: true
                            ) {
                                speech.playExerciseAudio(
                                    audioFile: exercise.audioFile,
                                    startSec: currentItem.audioStartSec,
                                    endSec: currentItem.audioEndSec,
                                    fallbackText: currentItem.audioTranscriptFr,
                                    slow: false
                                )
                            }

                            OutlineButton(title: "Slow", icon: "tortoise.fill", compact: true) {
                                speech.playExerciseAudio(
                                    audioFile: exercise.audioFile,
                                    startSec: currentItem.audioStartSec,
                                    endSec: currentItem.audioEndSec,
                                    fallbackText: currentItem.audioTranscriptFr,
                                    slow: true
                                )
                            }
                        }
                    }

                    // Interactive Sentence / Dialogue / Passage Preview with Tappable Inline Blank Pills
                    if isDialogueExercise && parsedLines.count >= 2 {
                        dialoguePreviewView
                    } else {
                        inlinePassagePreviewView
                    }

                    // Input Controls
                    if evaluation == nil {
                        if usePassageStepperMode {
                            passageStepperInputBar
                        } else {
                            stackedBlankInputs
                        }

                        FrenchAccentBar { char in
                            ensureInputsSize()
                            let target = min(activeBlankIndex, blankInputs.count - 1)
                            blankInputs[target] += char
                            focusedBlank = target
                        }

                        PrimaryCTAButton(
                            title: "Check",
                            isDisabled: blankInputs.prefix(blankCount).allSatisfy {
                                $0.trimmingCharacters(in: .whitespaces).isEmpty
                            }
                        ) {
                            checkAnswers()
                        }
                    }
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

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation,
                        audioTranscript: currentItem.audioTranscriptFr ?? filledSentenceForSpeech(),
                        audioFile: exercise.audioFile,
                        audioStartSec: currentItem.audioStartSec,
                        audioEndSec: currentItem.audioEndSec,
                        onNext: advance,
                        nextLabel: index + 1 < payload.items.count ? "Next" : "Results",
                        onRetry: retryCurrentItem
                    )
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            resetForCurrentItem()
        }
        .onChange(of: focusedBlank) { _, newFocus in
            if let newFocus {
                activeBlankIndex = newFocus
            }
        }
    }

    // MARK: - Interactive Previews

    private var inlinePassagePreviewView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if usePassageStepperMode {
                HStack {
                    Text("\(blankCount) CHỖ TRỐNG · CHẠM VÀO Ô ĐỂ ĐIỀN")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    Spacer()
                    let filledNow = blankInputs.prefix(blankCount).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
                    Text("\(filledNow)/\(blankCount)")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(DomainPalette.blue.text)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(parsedLines) { line in
                    FlowChipLayout(spacing: 5) {
                        ForEach(line.pieces) { piece in
                            switch piece {
                            case .word(_, let text):
                                Text(text)
                                    .font(.system(size: usePassageStepperMode ? 15 : 16.5, weight: usePassageStepperMode ? .medium : .bold))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .padding(.vertical, 3)

                            case .blank(_, let bIdx):
                                inlineBlankPill(bIdx: bIdx)
                            }
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(AppTheme.nestedBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
        }
    }

    private var dialoguePreviewView: some View {
        VStack(spacing: 10) {
            ForEach(parsedLines) { line in
                let bubblePalette: DomainPalette = line.isRightBubble ? .blue : .indigo
                HStack {
                    if line.isRightBubble { Spacer(minLength: 24) }

                    VStack(alignment: .leading, spacing: 5) {
                        if let speaker = line.speakerLabel {
                            Text(speaker.uppercased())
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(bubblePalette.text)
                        }

                        FlowChipLayout(spacing: 5) {
                            ForEach(line.pieces) { piece in
                                switch piece {
                                case .word(_, let text):
                                    Text(text)
                                        .font(.system(size: 15.5, weight: .semibold))
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .padding(.vertical, 3)

                                case .blank(_, let bIdx):
                                    inlineBlankPill(bIdx: bIdx)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(line.isRightBubble ? bubblePalette.softBg.opacity(0.65) : AppTheme.nestedBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(line.isRightBubble ? bubblePalette.border : AppTheme.border, lineWidth: 1)
                    )

                    if !line.isRightBubble { Spacer(minLength: 24) }
                }
            }
        }
    }

    private func inlineBlankPill(bIdx: Int) -> some View {
        let typed = bIdx < blankInputs.count ? blankInputs[bIdx].trimmingCharacters(in: .whitespaces) : ""
        let isActive = (evaluation == nil && activeBlankIndex == bIdx)
        let res = bIdx < blankResults.count ? blankResults[bIdx] : nil
        let expected = bIdx < currentItem.blanks.count ? (currentItem.blanks[bIdx].accepted.first ?? "") : ""

        let labelText: String
        let fg: Color
        let bg: Color
        let border: Color

        if let res {
            switch res.status {
            case .correct:
                labelText = expected
                fg = DomainPalette.emerald.text
                bg = DomainPalette.emerald.softBg
                border = DomainPalette.emerald.solid
            case .accentWarning:
                labelText = "\(typed) → \(expected)"
                fg = DomainPalette.amber.text
                bg = DomainPalette.amber.softBg
                border = DomainPalette.amber.solid
            case .incorrect:
                labelText = typed.isEmpty ? "(\(expected))" : "\(typed) → \(expected)"
                fg = DomainPalette.rose.text
                bg = DomainPalette.rose.softBg
                border = DomainPalette.rose.solid
            }
        } else {
            let prefix = blankCount > 1 ? "#\(bIdx + 1) " : ""
            labelText = typed.isEmpty ? "\(prefix)___" : typed
            fg = isActive ? DomainPalette.blue.text : (typed.isEmpty ? AppTheme.textMuted : AppTheme.textPrimary)
            bg = isActive ? DomainPalette.blue.softBg : AppTheme.cardBg
            border = isActive ? DomainPalette.blue.solid : AppTheme.inputBorder
        }

        return Button {
            guard evaluation == nil else { return }
            withAnimation(AppTheme.Motion.quick) {
                activeBlankIndex = min(bIdx, blankCount - 1)
                focusedBlank = activeBlankIndex
            }
        } label: {
            Text(labelText)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                        .fill(bg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                        .stroke(border, lineWidth: isActive ? 1.75 : 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(evaluation != nil)
    }

    // MARK: - Input Bars

    private var stackedBlankInputs: some View {
        VStack(spacing: 10) {
            ForEach(0..<blankCount, id: \.self) { bIdx in
                let isActive = activeBlankIndex == bIdx
                HStack(spacing: 8) {
                    if blankCount > 1 {
                        Text("#\(bIdx + 1)")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(isActive ? DomainPalette.blue.text : AppTheme.textMuted)
                            .frame(width: 24)
                    }
                    TextField(
                        blankCount > 1 ? "Điền ô #\(bIdx + 1)..." : "Nhập đáp án tiếng Pháp...",
                        text: Binding(
                            get: { bIdx < blankInputs.count ? blankInputs[bIdx] : "" },
                            set: { newVal in
                                ensureInputsSize()
                                blankInputs[bIdx] = newVal
                                activeBlankIndex = bIdx
                            }
                        )
                    )
                    .font(AppTheme.FontStyle.bodyMedium)
                    .foregroundStyle(AppTheme.textPrimary)
                    .disableAutocapitalization()
                    .autocorrectionDisabled()
                    .textFieldStyle(.plain)
                    .focused($focusedBlank, equals: bIdx)
                    .onSubmit {
                        if bIdx + 1 < blankCount {
                            activeBlankIndex = bIdx + 1
                            focusedBlank = bIdx + 1
                        } else if !blankInputs.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                            checkAnswers()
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
                            .stroke(isActive ? AppTheme.selectedBorder : AppTheme.inputBorder, lineWidth: isActive ? 1.5 : 1)
                    )

                    if isActive || blankCount == 1 {
                        hintButton(for: bIdx)
                    }
                }
            }
        }
    }

    private var passageStepperInputBar: some View {
        HStack(spacing: 8) {
            Button {
                activeBlankIndex = max(0, activeBlankIndex - 1)
                focusedBlank = activeBlankIndex
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 32, height: 38)
                    .background(RoundedRectangle(cornerRadius: AppTheme.Radius.sm).fill(AppTheme.subtleBg))
                    .foregroundStyle(activeBlankIndex > 0 ? AppTheme.textPrimary : AppTheme.disabledText)
            }
            .buttonStyle(.plain)
            .disabled(activeBlankIndex == 0)

            HStack(spacing: 6) {
                Text("#\(activeBlankIndex + 1)/\(blankCount)")
                    .font(.system(size: 11.5, weight: .heavy).monospacedDigit())
                    .foregroundStyle(DomainPalette.blue.text)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(DomainPalette.blue.softBg))

                TextField(
                    "Điền chỗ trống #\(activeBlankIndex + 1)...",
                    text: Binding(
                        get: { activeBlankIndex < blankInputs.count ? blankInputs[activeBlankIndex] : "" },
                        set: { newValue in
                            ensureInputsSize()
                            blankInputs[activeBlankIndex] = newValue
                        }
                    )
                )
                .font(AppTheme.FontStyle.bodyMedium)
                .foregroundStyle(AppTheme.textPrimary)
                .disableAutocapitalization()
                .autocorrectionDisabled()
                .textFieldStyle(.plain)
                .focused($focusedBlank, equals: activeBlankIndex)
                .onSubmit {
                    if activeBlankIndex + 1 < blankCount {
                        activeBlankIndex += 1
                        focusedBlank = activeBlankIndex
                    } else if !blankInputs.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        checkAnswers()
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(AppTheme.inputBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(AppTheme.selectedBorder, lineWidth: 1.5)
            )

            hintButton(for: activeBlankIndex)

            Button {
                activeBlankIndex = min(blankCount - 1, activeBlankIndex + 1)
                focusedBlank = activeBlankIndex
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 32, height: 38)
                    .background(RoundedRectangle(cornerRadius: AppTheme.Radius.sm).fill(AppTheme.subtleBg))
                    .foregroundStyle(activeBlankIndex + 1 < blankCount ? AppTheme.textPrimary : AppTheme.disabledText)
            }
            .buttonStyle(.plain)
            .disabled(activeBlankIndex + 1 >= blankCount)
        }
    }

    private func hintButton(for bIdx: Int) -> some View {
        Button {
            applyLetterHint(for: bIdx)
        } label: {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(DomainPalette.amber.text)
                .frame(width: 34, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .fill(DomainPalette.amber.softBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .stroke(DomainPalette.amber.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Gợi ý chữ cái tiếp theo")
    }

    // MARK: - Actions

    private func ensureInputsSize() {
        if blankInputs.count != blankCount {
            blankInputs = Array(repeating: "", count: blankCount)
        }
    }

    /// Progressively reveals one more character of the canonical answer for the target blank.
    private func applyLetterHint(for bIdx: Int) {
        ensureInputsSize()
        guard bIdx < currentItem.blanks.count,
              let canonical = currentItem.blanks[bIdx].accepted.first,
              !canonical.isEmpty else { return }
        let current = blankInputs[bIdx]
        let canonicalChars = Array(canonical)
        let currentChars = Array(current)

        var matchingPrefix = 0
        while matchingPrefix < min(canonicalChars.count, currentChars.count) {
            if String(canonicalChars[matchingPrefix]).lowercased() == String(currentChars[matchingPrefix]).lowercased() {
                matchingPrefix += 1
            } else {
                break
            }
        }
        let nextLength = min(canonicalChars.count, matchingPrefix + 1)
        blankInputs[bIdx] = String(canonicalChars.prefix(nextLength))
        activeBlankIndex = bIdx
        focusedBlank = bIdx
    }

    private func resetForCurrentItem() {
        speech.stop()
        blankInputs = Array(repeating: "", count: blankCount)
        activeBlankIndex = 0
        blankResults = []
        evaluation = nil
        hasAttemptedCurrentItem = false
        if exercise.type == .listeningFillBlank,
           (exercise.audioFile != nil || currentItem.audioTranscriptFr != nil) {
            speech.playExerciseAudio(
                audioFile: exercise.audioFile,
                startSec: currentItem.audioStartSec,
                endSec: currentItem.audioEndSec,
                fallbackText: currentItem.audioTranscriptFr,
                slow: settings.slowSpeechDefault
            )
        }
    }

    private func checkAnswers() {
        ensureInputsSize()
        var results: [EvaluationResult] = []
        for (i, spec) in currentItem.blanks.enumerated() {
            let r = AnswerEvaluator.evaluateBlank(
                userInput: blankInputs[i],
                acceptedAnswers: spec.accepted,
                explanationVi: currentItem.explanationVi
            )
            results.append(r)
        }

        let combinedStatus: GradeStatus
        if results.allSatisfy({ $0.status == .correct }) {
            combinedStatus = .correct
        } else if results.allSatisfy({ $0.status != .incorrect }) {
            combinedStatus = .accentWarning
        } else {
            combinedStatus = .incorrect
        }

        let canonicalCombined = results.map(\.canonicalAnswer).joined(separator: " / ")
        let userCombined = blankInputs.joined(separator: " / ")
        let okCount = results.filter { $0.status != .incorrect }.count
        let feedback: String
        switch combinedStatus {
        case .correct:
            feedback = currentItem.explanationVi
        case .accentWarning:
            feedback = "Lưu ý dấu: « \(canonicalCombined) ». \(currentItem.explanationVi)"
        case .incorrect:
            if results.count > 1 {
                feedback = "Đúng \(okCount)/\(results.count) chỗ trống. Đáp án: « \(canonicalCombined) ». \(currentItem.explanationVi)"
            } else {
                feedback = "Đáp án: « \(canonicalCombined) ». \(currentItem.explanationVi)"
            }
        }

        let finalResult = EvaluationResult(
            status: combinedStatus,
            canonicalAnswer: canonicalCombined,
            feedbackVi: feedback
        )
        withAnimation(AppTheme.Motion.flip) {
            blankResults = results
            evaluation = finalResult
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if combinedStatus != .incorrect {
                correctCount += 1
            }
            onItemEvaluated(currentItem.id, currentItem.template, userCombined, finalResult)
        }
    }

    private func retryCurrentItem() {
        withAnimation(AppTheme.Motion.quick) {
            if blankCount > 1 && !blankResults.isEmpty {
                // Keep already-correct blanks so retrying a multi-blank passage feels smooth!
                for i in 0..<min(blankInputs.count, blankResults.count) {
                    if blankResults[i].status == .incorrect {
                        blankInputs[i] = ""
                    }
                }
                activeBlankIndex = blankResults.firstIndex(where: { $0.status != .correct }) ?? 0
            } else if evaluation?.status != .accentWarning {
                blankInputs = Array(repeating: "", count: blankCount)
                activeBlankIndex = 0
            }
            blankResults = []
            evaluation = nil
            focusedBlank = activeBlankIndex
        }
    }

    private func filledSentenceForSpeech() -> String {
        var text = currentItem.template
        for spec in currentItem.blanks {
            if let range = text.range(of: "___") {
                text.replaceSubrange(range, with: spec.accepted.first ?? "")
            }
        }
        return text.replacingOccurrences(of: "' ", with: "'")
    }

    private func advance() {
        if index + 1 < payload.items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                resetForCurrentItem()
            }
        } else {
            onFinished(correctCount, payload.items.count)
        }
    }
}
