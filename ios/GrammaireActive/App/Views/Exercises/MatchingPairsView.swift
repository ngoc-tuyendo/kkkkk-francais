import SwiftUI
import GrammaireCore

struct MatchingPairsView: View {
    let exercise: Exercise
    let payload: MatchingPairsPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var shuffledRight: [MatchingPairsPayload.Pair] = []
    @State private var selectedLeftId: String?
    @State private var selectedRightId: String?
    @State private var matchedLeftIds: Set<String> = []
    @State private var matchedRightIds: Set<String> = []
    @State private var wrongFlashIds: Set<String> = []
    @State private var wrongAttemptedLeftIds: Set<String> = []
    @State private var mistakes: Int = 0
    @State private var statusMessage: String?
    @State private var statusIsError: Bool = false

    private var columnTitles: (left: String, right: String) {
        payload.resolvedColumnTitles(for: exercise)
    }

    var body: some View {
        ResettableScrollView(trigger: exercise.id) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(matchedLeftIds.count) / Double(max(1, payload.pairs.count)),
                    counterText: "\(matchedLeftIds.count)/\(payload.pairs.count)"
                )

                VStack(spacing: 10) {
                    if matchedLeftIds.count < payload.pairs.count {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.left.and.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(AppTheme.textMuted)
                            Text("Chạm 1 thẻ ở cột trái và 1 thẻ tương ứng ở cột phải (có thể chọn bên nào trước cũng được)")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 8) {
                            Text(columnTitles.left)
                                .font(AppTheme.FontStyle.microHeader)
                                .foregroundStyle(AppTheme.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(payload.pairs) { pair in
                                pairChip(
                                    title: pair.left,
                                    isMatched: matchedLeftIds.contains(pair.id),
                                    isSelected: selectedLeftId == pair.id,
                                    isWrong: wrongFlashIds.contains("L_\(pair.id)")
                                ) {
                                    handleLeftTap(pair)
                                }
                            }
                        }

                        VStack(spacing: 8) {
                            Text(columnTitles.right)
                                .font(AppTheme.FontStyle.microHeader)
                                .foregroundStyle(AppTheme.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(shuffledRight) { pair in
                                pairChip(
                                    title: pair.right,
                                    isMatched: matchedRightIds.contains(pair.id),
                                    isSelected: selectedRightId == pair.id,
                                    isWrong: wrongFlashIds.contains("R_\(pair.id)")
                                ) {
                                    handleRightTap(pair)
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
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                if let statusMessage {
                    let palette: DomainPalette = statusIsError ? .rose : .emerald
                    HStack(spacing: 8) {
                        Image(systemName: statusIsError ? "xmark.circle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.solid)
                        Text(statusMessage)
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(palette.text)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(palette.softBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
                    .transition(.opacity)
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            if shuffledRight.isEmpty {
                shuffledRight = payload.pairs.shuffled()
            }
        }
    }

    private func pairChip(
        title: String,
        isMatched: Bool,
        isSelected: Bool,
        isWrong: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isMatched {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(DomainPalette.emerald.solid)
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(
                        isMatched ? DomainPalette.emerald.softBg :
                        isWrong ? DomainPalette.rose.softBg :
                        isSelected ? AppTheme.selectedBg : AppTheme.nestedBg
                    )
            )
            .foregroundStyle(
                isMatched ? DomainPalette.emerald.text :
                isWrong ? DomainPalette.rose.text :
                isSelected ? AppTheme.accent : AppTheme.textPrimary
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(
                        isMatched ? DomainPalette.emerald.border :
                        isWrong ? DomainPalette.rose.solid :
                        isSelected ? AppTheme.selectedBorder : AppTheme.inputBorder,
                        lineWidth: isSelected || isWrong ? 1.5 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(isMatched)
    }

    private func handleLeftTap(_ leftPair: MatchingPairsPayload.Pair) {
        guard !matchedLeftIds.contains(leftPair.id) else { return }
        if selectedLeftId == leftPair.id {
            withAnimation(AppTheme.Motion.quick) { selectedLeftId = nil }
            return
        }
        if let rightId = selectedRightId,
           let rightPair = shuffledRight.first(where: { $0.id == rightId }) {
            attemptMatch(leftPair: leftPair, rightPair: rightPair)
        } else {
            withAnimation(AppTheme.Motion.quick) {
                selectedLeftId = leftPair.id
            }
        }
    }

    private func handleRightTap(_ rightPair: MatchingPairsPayload.Pair) {
        guard !matchedRightIds.contains(rightPair.id) else { return }
        if selectedRightId == rightPair.id {
            withAnimation(AppTheme.Motion.quick) { selectedRightId = nil }
            return
        }
        if let leftId = selectedLeftId,
           let leftPair = payload.pairs.first(where: { $0.id == leftId }) {
            attemptMatch(leftPair: leftPair, rightPair: rightPair)
        } else {
            withAnimation(AppTheme.Motion.quick) {
                selectedRightId = rightPair.id
            }
        }
    }

    private func attemptMatch(leftPair: MatchingPairsPayload.Pair, rightPair: MatchingPairsPayload.Pair) {
        // Accept either exact pair ID OR identical normalized right-column text
        // (crucial when multiple rows share the same right value, e.g. Je/Tu -> "finis" or "celui-là").
        let isMatch = (leftPair.id == rightPair.id)
            || AnswerEvaluator.matchesPairValue(leftPair.right, rightPair.right)

        if isMatch {
            withAnimation(AppTheme.Motion.quick) {
                matchedLeftIds.insert(leftPair.id)
                matchedRightIds.insert(rightPair.id)
                selectedLeftId = nil
                selectedRightId = nil
                statusIsError = false
                statusMessage = "\(leftPair.left) → \(rightPair.right) — \(leftPair.explanationVi)"
            }
            speech.speakFrench("\(leftPair.left) \(rightPair.right)", slow: settings.slowSpeechDefault)

            if !wrongAttemptedLeftIds.contains(leftPair.id) {
                let eval = EvaluationResult(
                    status: .correct,
                    canonicalAnswer: "\(leftPair.left) → \(leftPair.right)",
                    feedbackVi: leftPair.explanationVi
                )
                onItemEvaluated(leftPair.id, "\(leftPair.left) → ___", rightPair.right, eval)
            }

            if matchedLeftIds.count == payload.pairs.count {
                let score = max(0, payload.pairs.count - mistakes)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                    onFinished(score, payload.pairs.count)
                }
            }
        } else {
            mistakes += 1
            withAnimation(AppTheme.Motion.quick) {
                wrongFlashIds = ["L_\(leftPair.id)", "R_\(rightPair.id)"]
                statusIsError = true
                statusMessage = "« \(leftPair.left) » không đi với « \(rightPair.right) »."
            }
            if !wrongAttemptedLeftIds.contains(leftPair.id) {
                wrongAttemptedLeftIds.insert(leftPair.id)
                let eval = EvaluationResult(
                    status: .incorrect,
                    canonicalAnswer: "\(leftPair.left) → \(leftPair.right)",
                    feedbackVi: leftPair.explanationVi
                )
                onItemEvaluated(leftPair.id, "\(leftPair.left) → ___", rightPair.right, eval)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.50) {
                withAnimation(AppTheme.Motion.quick) {
                    wrongFlashIds.removeAll()
                    selectedLeftId = nil
                    selectedRightId = nil
                }
            }
        }
    }
}
