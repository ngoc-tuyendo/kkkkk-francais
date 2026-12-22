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
    @State private var matchedIds: Set<String> = []
    @State private var wrongFlashIds: Set<String> = []
    @State private var mistakes: Int = 0
    @State private var statusMessage: String?
    @State private var statusIsError: Bool = false

    var body: some View {
        ResettableScrollView(trigger: exercise.id) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(matchedIds.count) / Double(max(1, payload.pairs.count)),
                    counterText: "\(matchedIds.count)/\(payload.pairs.count)"
                )

                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 8) {
                        Text("PRONOUN")
                            .font(AppTheme.FontStyle.microHeader)
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(payload.pairs) { pair in
                            pairChip(
                                title: pair.left,
                                isMatched: matchedIds.contains(pair.id),
                                isSelected: selectedLeftId == pair.id,
                                isWrong: wrongFlashIds.contains("L_\(pair.id)")
                            ) {
                                guard !matchedIds.contains(pair.id) else { return }
                                withAnimation(AppTheme.Motion.quick) {
                                    selectedLeftId = pair.id
                                }
                            }
                        }
                    }

                    VStack(spacing: 8) {
                        Text("VERB")
                            .font(AppTheme.FontStyle.microHeader)
                            .foregroundStyle(AppTheme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(shuffledRight) { pair in
                            pairChip(
                                title: pair.right,
                                isMatched: matchedIds.contains(pair.id),
                                isSelected: false,
                                isWrong: wrongFlashIds.contains("R_\(pair.id)")
                            ) {
                                guard !matchedIds.contains(pair.id), let leftId = selectedLeftId else { return }
                                attemptMatch(leftId: leftId, rightPair: pair)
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
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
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

    private func attemptMatch(leftId: String, rightPair: MatchingPairsPayload.Pair) {
        guard let leftPair = payload.pairs.first(where: { $0.id == leftId }) else { return }
        if leftId == rightPair.id {
            withAnimation(AppTheme.Motion.quick) {
                matchedIds.insert(leftId)
                selectedLeftId = nil
                statusIsError = false
                statusMessage = "\(leftPair.left) \(leftPair.right) — \(leftPair.explanationVi)"
            }
            speech.speakFrench("\(leftPair.left) \(leftPair.right)", slow: settings.slowSpeechDefault)

            let eval = EvaluationResult(
                status: .correct,
                canonicalAnswer: "\(leftPair.left) \(leftPair.right)",
                feedbackVi: leftPair.explanationVi
            )
            onItemEvaluated(leftPair.id, "\(leftPair.left) + être", rightPair.right, eval)

            if matchedIds.count == payload.pairs.count {
                let score = max(0, payload.pairs.count - mistakes)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                    onFinished(score, payload.pairs.count)
                }
            }
        } else {
            mistakes += 1
            withAnimation(AppTheme.Motion.quick) {
                wrongFlashIds = ["L_\(leftId)", "R_\(rightPair.id)"]
                statusIsError = true
                statusMessage = "« \(leftPair.left) » không đi với « \(rightPair.right) »."
            }
            let eval = EvaluationResult(
                status: .incorrect,
                canonicalAnswer: "\(leftPair.left) \(leftPair.right)",
                feedbackVi: leftPair.explanationVi
            )
            onItemEvaluated(leftPair.id, "\(leftPair.left) + être", rightPair.right, eval)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.50) {
                withAnimation(AppTheme.Motion.quick) {
                    wrongFlashIds.removeAll()
                    selectedLeftId = nil
                }
            }
        }
    }
}
