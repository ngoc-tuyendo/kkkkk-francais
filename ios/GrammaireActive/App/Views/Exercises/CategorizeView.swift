import SwiftUI
import GrammaireCore

struct CategorizeView: View {
    let exercise: Exercise
    let payload: CategorizePayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @State private var index: Int = 0
    @State private var selectedCategoryId: String?
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    private var currentItem: CategorizePayload.Item {
        payload.items[index]
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, payload.items.count)),
                    counterText: "\(index + 1)/\(payload.items.count)"
                )

                VStack(spacing: 8) {
                    Text("CATEGORIZE")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    SelectableFrenchText(
                        text: currentItem.text,
                        fontSize: 18,
                        weight: .bold,
                        color: AppTheme.textPrimary,
                        alignment: .center
                    )
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .fill(AppTheme.cardBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )

                VStack(spacing: 10) {
                    ForEach(payload.categories) { cat in
                        Button {
                            guard evaluation == nil else { return }
                            selectCategory(cat)
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(cat.titleFr)
                                        .font(AppTheme.FontStyle.cardTitle)
                                        .foregroundStyle(categoryTitleColor(cat.id))
                                    Text(cat.subtitleVi)
                                        .font(AppTheme.FontStyle.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                if evaluation != nil && cat.id == currentItem.categoryId {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(DomainPalette.emerald.solid)
                                } else if evaluation != nil && cat.id == selectedCategoryId {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(DomainPalette.rose.solid)
                                }
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .fill(categoryBg(cat.id))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                    .stroke(categoryBorder(cat.id), lineWidth: evaluation != nil && (cat.id == currentItem.categoryId || cat.id == selectedCategoryId) ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(evaluation != nil)
                    }
                }

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation,
                        audioTranscript: currentItem.text,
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
    }

    private func categoryBg(_ id: String) -> Color {
        guard evaluation != nil else { return AppTheme.cardBg }
        if id == currentItem.categoryId { return DomainPalette.emerald.softBg }
        if id == selectedCategoryId { return DomainPalette.rose.softBg }
        return AppTheme.nestedBg
    }

    private func categoryBorder(_ id: String) -> Color {
        guard evaluation != nil else { return AppTheme.inputBorder }
        if id == currentItem.categoryId { return DomainPalette.emerald.solid }
        if id == selectedCategoryId { return DomainPalette.rose.solid }
        return AppTheme.border
    }

    private func categoryTitleColor(_ id: String) -> Color {
        guard evaluation != nil else { return AppTheme.textPrimary }
        if id == currentItem.categoryId { return DomainPalette.emerald.text }
        if id == selectedCategoryId { return DomainPalette.rose.text }
        return AppTheme.textMuted
    }

    private func selectCategory(_ category: CategorizePayload.Category) {
        selectedCategoryId = category.id
        let isCorrect = category.id == currentItem.categoryId
        let targetTitle = payload.categories.first(where: { $0.id == currentItem.categoryId })?.titleFr ?? currentItem.categoryId
        let result = EvaluationResult(
            status: isCorrect ? .correct : .incorrect,
            canonicalAnswer: targetTitle,
            feedbackVi: isCorrect
                ? currentItem.explanationVi
                : "Thuộc « \(targetTitle) ». \(currentItem.explanationVi)"
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = result
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if isCorrect {
                correctCount += 1
            }
            onItemEvaluated(currentItem.id, currentItem.text, category.titleFr, result)
        }
    }

    private func retryCurrentItem() {
        withAnimation(AppTheme.Motion.quick) {
            selectedCategoryId = nil
            evaluation = nil
        }
    }

    private func advance() {
        if index + 1 < payload.items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                selectedCategoryId = nil
                evaluation = nil
                hasAttemptedCurrentItem = false
            }
        } else {
            onFinished(correctCount, payload.items.count)
        }
    }
}
