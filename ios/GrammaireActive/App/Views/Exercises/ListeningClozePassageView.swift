import SwiftUI
import GrammaireCore

struct ListeningClozePassageView: View {
    let unit: GrammarUnit
    let exercise: Exercise
    let payload: ListeningClozePassagePayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(CurriculumStore.self) private var store
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var passageIndex: Int = 0
    @State private var blankInputs: [String] = []
    @State private var activeBlankIndex: Int = 0
    @State private var blankResults: [EvaluationResult] = []
    @State private var passageEvaluation: EvaluationResult?
    @State private var totalCorrectBlanks: Int = 0
    @State private var hasAttemptedCurrentPassage: Bool = false

    private var passages: [ListeningClozePassagePayload.ParsedPassage] {
        payload.parsedPassages(exerciseId: exercise.id)
    }

    private var currentPassage: ListeningClozePassagePayload.ParsedPassage? {
        guard passageIndex < passages.count else { return nil }
        return passages[passageIndex]
    }

    private var totalBlanksAcrossAllPassages: Int {
        max(1, passages.reduce(0) { $0 + $1.expectedBlanks.count })
    }

    private var currentAudioTiming: CDTrackItemTiming? {
        guard let cd = store.cdCatalog(for: unit.cefr) else { return nil }
        let track = cd.tracks.first(where: { t in
            if let num = exercise.cdTrackNumber, t.trackNumber == num { return true }
            if let file = exercise.audioFile, t.audioFile == file { return true }
            return false
        })
        guard let timings = track?.itemTimings, passageIndex < timings.count else { return nil }
        return timings[passageIndex]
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

    private func buildInlinePieces(for passage: ListeningClozePassagePayload.ParsedPassage) -> [InlinePiece] {
        var pieces: [InlinePiece] = []
        for (segIdx, segment) in passage.segments.enumerated() {
            let words = segment.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            for (wIdx, w) in words.enumerated() {
                pieces.append(.word(id: "s\(segIdx)_w\(wIdx)", text: w))
            }
            if segIdx < passage.expectedBlanks.count {
                pieces.append(.blank(id: "b\(segIdx)", index: segIdx))
            }
        }
        return pieces
    }

    var body: some View {
        ResettableScrollView(trigger: passageIndex) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(passageIndex + (passageEvaluation != nil ? 1 : 0)) / Double(max(1, passages.count)),
                    counterText: "Text \(min(passageIndex + 1, max(1, passages.count)))/\(max(1, passages.count))"
                )

                if let passage = currentPassage {
                    VStack(alignment: .leading, spacing: 14) {
                        // Audio bar for current paragraph + full track toggle
                        HStack(spacing: 8) {
                            PrimaryCTAButton(
                                title: "Play Paragraph \(passageIndex + 1)",
                                icon: exercise.audioFile != nil ? "headphones" : "speaker.wave.2.fill",
                                compact: true
                            ) {
                                playPassageAudio(passage: passage, slow: false)
                            }

                            OutlineButton(title: "Slow 0.75×", icon: "tortoise.fill", compact: true) {
                                playPassageAudio(passage: passage, slow: true)
                            }
                        }

                        // Inline Passage Card with Interactive Blank Pills
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("PASSAGE \(passageIndex + 1) · \(passage.expectedBlanks.count) BLANKS")
                                    .font(AppTheme.FontStyle.microHeader)
                                    .foregroundStyle(AppTheme.textMuted)
                                Spacer()
                                if passageEvaluation == nil {
                                    Text("Tap any blank to edit")
                                        .font(AppTheme.FontStyle.micro)
                                        .foregroundStyle(AppTheme.textSubtle)
                                }
                            }

                            FlowChipLayout(spacing: 6) {
                                ForEach(buildInlinePieces(for: passage)) { piece in
                                    switch piece {
                                    case .word(_, let text):
                                        Text(text)
                                            .font(.system(size: 15.5, weight: .medium))
                                            .foregroundStyle(AppTheme.textPrimary)
                                            .padding(.vertical, 4)

                                    case .blank(_, let bIdx):
                                        inlineBlankPill(bIdx: bIdx, passage: passage)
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

                        // Synchronized Active Blank Input Bar (fast typing on iPhone + macOS)
                        if passageEvaluation == nil && !passage.expectedBlanks.isEmpty {
                            VStack(spacing: 10) {
                                HStack(spacing: 8) {
                                    Button {
                                        activeBlankIndex = max(0, activeBlankIndex - 1)
                                    } label: {
                                        Image(systemName: "chevron.left")
                                            .font(.system(size: 12, weight: .bold))
                                            .frame(width: 32, height: 36)
                                            .background(RoundedRectangle(cornerRadius: AppTheme.Radius.sm).fill(AppTheme.subtleBg))
                                            .foregroundStyle(activeBlankIndex > 0 ? AppTheme.textPrimary : AppTheme.disabledText)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(activeBlankIndex == 0)

                                    HStack(spacing: 6) {
                                        Text("#\(activeBlankIndex + 1)")
                                            .font(.system(size: 12, weight: .heavy).monospacedDigit())
                                            .foregroundStyle(DomainPalette.blue.text)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(DomainPalette.blue.softBg))

                                        TextField(
                                            "Type verb #\(activeBlankIndex + 1)...",
                                            text: Binding(
                                                get: { activeBlankIndex < blankInputs.count ? blankInputs[activeBlankIndex] : "" },
                                                set: { newValue in
                                                    ensureInputsSize(for: passage)
                                                    blankInputs[activeBlankIndex] = newValue
                                                }
                                            )
                                        )
                                        .font(AppTheme.FontStyle.bodyMedium)
                                        .foregroundStyle(AppTheme.textPrimary)
                                        .disableAutocapitalization()
                                        .autocorrectionDisabled()
                                        .textFieldStyle(.plain)
                                        .onSubmit {
                                            if activeBlankIndex + 1 < passage.expectedBlanks.count {
                                                activeBlankIndex += 1
                                            } else if !blankInputs.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                                                checkPassage(passage)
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

                                    Button {
                                        activeBlankIndex = min(passage.expectedBlanks.count - 1, activeBlankIndex + 1)
                                    } label: {
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .bold))
                                            .frame(width: 32, height: 36)
                                            .background(RoundedRectangle(cornerRadius: AppTheme.Radius.sm).fill(AppTheme.subtleBg))
                                            .foregroundStyle(activeBlankIndex + 1 < passage.expectedBlanks.count ? AppTheme.textPrimary : AppTheme.disabledText)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(activeBlankIndex + 1 >= passage.expectedBlanks.count)
                                }

                                FrenchAccentBar { char in
                                    ensureInputsSize(for: passage)
                                    let idx = min(activeBlankIndex, blankInputs.count - 1)
                                    blankInputs[idx] += char
                                }

                                PrimaryCTAButton(
                                    title: "Check Passage \(passageIndex + 1)",
                                    icon: "checkmark",
                                    isDisabled: blankInputs.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
                                ) {
                                    checkPassage(passage)
                                }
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

                    if let passageEvaluation {
                        FeedbackCardView(
                            result: passageEvaluation,
                            audioTranscript: passage.cleanReferenceFr,
                            audioFile: exercise.audioFile,
                            audioStartSec: currentAudioTiming?.startSec,
                            audioEndSec: currentAudioTiming?.endSec,
                            onNext: advance,
                            nextLabel: passageIndex + 1 < passages.count ? "Next Passage" : "Results",
                            onRetry: retryCurrentPassage
                        )
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            resetForCurrentPassage(autoPlay: true)
        }
    }

    private func inlineBlankPill(bIdx: Int, passage: ListeningClozePassagePayload.ParsedPassage) -> some View {
        let typed = bIdx < blankInputs.count ? blankInputs[bIdx].trimmingCharacters(in: .whitespaces) : ""
        let isActive = (passageEvaluation == nil && activeBlankIndex == bIdx)
        let res = bIdx < blankResults.count ? blankResults[bIdx] : nil
        let expected = bIdx < passage.expectedBlanks.count ? passage.expectedBlanks[bIdx] : ""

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
            labelText = typed.isEmpty ? "#\(bIdx + 1) ___" : typed
            fg = isActive ? DomainPalette.blue.text : (typed.isEmpty ? AppTheme.textMuted : AppTheme.textPrimary)
            bg = isActive ? DomainPalette.blue.softBg : AppTheme.cardBg
            border = isActive ? DomainPalette.blue.solid : AppTheme.inputBorder
        }

        return Button {
            guard passageEvaluation == nil else { return }
            withAnimation(AppTheme.Motion.quick) {
                activeBlankIndex = bIdx
            }
        } label: {
            Text(labelText)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(fg)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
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
        .disabled(passageEvaluation != nil)
    }

    private func ensureInputsSize(for passage: ListeningClozePassagePayload.ParsedPassage) {
        if blankInputs.count != passage.expectedBlanks.count {
            blankInputs = Array(repeating: "", count: passage.expectedBlanks.count)
        }
    }

    private func playPassageAudio(passage: ListeningClozePassagePayload.ParsedPassage, slow: Bool) {
        speech.playExerciseAudio(
            audioFile: exercise.audioFile,
            startSec: currentAudioTiming?.startSec,
            endSec: currentAudioTiming?.endSec,
            fallbackText: passage.cleanReferenceFr,
            slow: slow
        )
    }

    private func resetForCurrentPassage(autoPlay: Bool) {
        speech.stop()
        if let passage = currentPassage {
            blankInputs = Array(repeating: "", count: passage.expectedBlanks.count)
            activeBlankIndex = 0
            blankResults = []
            passageEvaluation = nil
            hasAttemptedCurrentPassage = false
            if autoPlay {
                playPassageAudio(passage: passage, slow: settings.slowSpeechDefault)
            }
        }
    }

    private func checkPassage(_ passage: ListeningClozePassagePayload.ParsedPassage) {
        ensureInputsSize(for: passage)
        var results: [EvaluationResult] = []
        var passCorrect = 0

        for (i, expected) in passage.expectedBlanks.enumerated() {
            let r = AnswerEvaluator.evaluateBlank(
                userInput: blankInputs[i],
                acceptedAnswers: [expected],
                explanationVi: ""
            )
            results.append(r)
            if r.status != .incorrect {
                passCorrect += 1
            }
        }

        let status: GradeStatus
        if results.allSatisfy({ $0.status == .correct }) {
            status = .correct
        } else if results.allSatisfy({ $0.status != .incorrect }) {
            status = .accentWarning
        } else {
            status = .incorrect
        }

        let expectedList = passage.expectedBlanks.joined(separator: ", ")
        let feedback: String
        switch status {
        case .correct:
            feedback = "Xuất sắc! Đúng cả \(passage.expectedBlanks.count)/\(passage.expectedBlanks.count) động từ (\(expectedList)). \(payload.rubricVi)"
        case .accentWarning:
            feedback = "Đúng từ nhưng kiểm tra dấu: \(expectedList). \(payload.rubricVi)"
        case .incorrect:
            feedback = "Đúng \(passCorrect)/\(passage.expectedBlanks.count) chỗ trống. Đáp án đoạn \(passageIndex + 1): \(expectedList). \(payload.rubricVi)"
        }

        let combined = EvaluationResult(
            status: status,
            canonicalAnswer: expectedList,
            feedbackVi: feedback
        )
        withAnimation(AppTheme.Motion.flip) {
            blankResults = results
            passageEvaluation = combined
        }

        if !hasAttemptedCurrentPassage {
            hasAttemptedCurrentPassage = true
            totalCorrectBlanks += passCorrect
            onItemEvaluated(
                passage.id,
                "Passage \(passageIndex + 1): \(passage.segments.joined(separator: "___"))",
                blankInputs.joined(separator: ", "),
                combined
            )
        }
    }

    private func retryCurrentPassage() {
        guard currentPassage != nil else { return }
        withAnimation(AppTheme.Motion.quick) {
            // Keep already-correct blanks filled so retrying a 5-blank paragraph feels helpful!
            for i in 0..<min(blankInputs.count, blankResults.count) {
                if blankResults[i].status == .incorrect {
                    blankInputs[i] = ""
                }
            }
            activeBlankIndex = blankResults.firstIndex(where: { $0.status != .correct }) ?? 0
            blankResults = []
            passageEvaluation = nil
        }
    }

    private func advance() {
        speech.stop()
        if passageIndex + 1 < passages.count {
            withAnimation(AppTheme.Motion.quick) {
                passageIndex += 1
                resetForCurrentPassage(autoPlay: true)
            }
        } else {
            onFinished(totalCorrectBlanks, totalBlanksAcrossAllPassages)
        }
    }
}
