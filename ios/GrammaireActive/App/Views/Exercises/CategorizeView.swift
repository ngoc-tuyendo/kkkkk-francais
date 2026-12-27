import SwiftUI
import GrammaireCore

private struct CategoryDropFramePreferenceKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct CategorizeView: View {
    let exercise: Exercise
    let payload: CategorizePayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var selectedCategoryId: String?
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    // Flashcard swipe & drag-to-bucket state
    @State private var dragOffset: CGSize = .zero
    @State private var hoveredCategoryId: String? = nil
    @State private var categoryFrames: [String: CGRect] = [:]
    @State private var cardCenterInStage: CGPoint = .zero

    private let stageCoordinateSpace = "categorizeStage"
    private let swipeCommitThreshold: CGFloat = 85

    private var currentItem: CategorizePayload.Item {
        payload.items[index]
    }

    private var isTwoCategoryDeck: Bool {
        payload.categories.count == 2
    }

    private var activeSwipeTarget: CategorizePayload.Category? {
        if let hoveredCategoryId,
           let match = payload.categories.first(where: { $0.id == hoveredCategoryId }) {
            return match
        }
        guard isTwoCategoryDeck else { return nil }
        if dragOffset.width < -28 { return payload.categories[0] }
        if dragOffset.width > 28 { return payload.categories[1] }
        return nil
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, payload.items.count)),
                    counterText: "\(index + 1)/\(payload.items.count)"
                )

                // Interactive Flashcard Stack + Category Drop Buckets
                VStack(spacing: 14) {
                    if evaluation == nil {
                        HStack(spacing: 6) {
                            Image(systemName: isTwoCategoryDeck ? "hand.draw" : "arrow.up.and.down.and.arrow.left.and.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AppTheme.textMuted)
                            Text(isTwoCategoryDeck
                                 ? "Swipe ← / →, drag card onto a category, or tap"
                                 : "Drag card onto a category below, or tap")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                    }

                    // Stacked Flashcard Deck
                    ZStack {
                        // Subtle preview of next card underneath
                        if index + 1 < payload.items.count && evaluation == nil {
                            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                                .fill(AppTheme.subtleBg)
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                                        .stroke(AppTheme.border, lineWidth: 1)
                                )
                                .frame(height: 116)
                                .scaleEffect(0.95)
                                .offset(y: 9)
                        }

                        activePromptCard
                    }
                    .zIndex(10)

                    // Category Drop Targets (2-column side-by-side for 2 categories so swipe Left/Right aligns visually!)
                    if isTwoCategoryDeck {
                        HStack(spacing: 10) {
                            categoryDropBucket(payload.categories[0], directionHint: "←")
                            categoryDropBucket(payload.categories[1], directionHint: "→")
                        }
                    } else {
                        VStack(spacing: 10) {
                            ForEach(payload.categories) { cat in
                                categoryDropBucket(cat, directionHint: nil)
                            }
                        }
                    }
                }
                .coordinateSpace(name: stageCoordinateSpace)
                .onPreferenceChange(CategoryDropFramePreferenceKey.self) { frames in
                    categoryFrames = frames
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

    private var activePromptCard: some View {
        let swipeTarget = activeSwipeTarget
        let isDragging = dragOffset != .zero
        let tintPalette: DomainPalette = {
            guard let swipeTarget else { return .blue }
            if isTwoCategoryDeck && swipeTarget.id == payload.categories[1].id {
                return .violet
            }
            return .blue
        }()

        return ZStack(alignment: .top) {
            VStack(spacing: 10) {
                HStack {
                    Text("CATEGORIZE")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)
                    Spacer()
                    IconActionButton(
                        systemName: "speaker.wave.2",
                        label: "Listen",
                        size: 28
                    ) {
                        speech.speakFrench(currentItem.text, slow: settings.slowSpeechDefault)
                    }
                }

                SelectableFrenchText(
                    text: currentItem.text,
                    fontSize: 18,
                    weight: .bold,
                    color: AppTheme.textPrimary,
                    alignment: .center
                )
                .padding(.vertical, 6)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(isDragging && swipeTarget != nil ? tintPalette.softBg : AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(
                        isDragging && swipeTarget != nil ? tintPalette.solid : AppTheme.border,
                        lineWidth: isDragging && swipeTarget != nil ? 2 : 1
                    )
            )
            .shadow(
                color: Color.black.opacity(isDragging ? 0.14 : 0.04),
                radius: isDragging ? 14 : 4,
                y: isDragging ? 8 : 2
            )

            // Directional Swipe Stamp Badge
            if let swipeTarget, evaluation == nil {
                Text(swipeTarget.titleFr)
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(tintPalette.text)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(tintPalette.softBg))
                    .overlay(Capsule().stroke(tintPalette.solid, lineWidth: 1.25))
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        let f = geo.frame(in: .named(stageCoordinateSpace))
                        cardCenterInStage = CGPoint(x: f.midX, y: f.midY)
                    }
                    .onChange(of: index) { _, _ in
                        let f = geo.frame(in: .named(stageCoordinateSpace))
                        cardCenterInStage = CGPoint(x: f.midX, y: f.midY)
                    }
            }
        )
        .offset(dragOffset)
        .rotationEffect(.degrees(Double(dragOffset.width) / 22.0))
        .scaleEffect(isDragging ? 1.02 : 1.0)
        .gesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named(stageCoordinateSpace))
                .onChanged { value in
                    guard evaluation == nil else { return }
                    dragOffset = value.translation
                    hoveredCategoryId = hitTestCategory(at: value.location)
                }
                .onEnded { value in
                    guard evaluation == nil else { return }
                    let droppedOnId = hitTestCategory(at: value.location)
                    if let droppedOnId,
                       let cat = payload.categories.first(where: { $0.id == droppedOnId }) {
                        commitDragSelection(cat)
                    } else if isTwoCategoryDeck && (value.translation.width < -swipeCommitThreshold || value.predictedEndTranslation.width < -150) {
                        commitDragSelection(payload.categories[0])
                    } else if isTwoCategoryDeck && (value.translation.width > swipeCommitThreshold || value.predictedEndTranslation.width > 150) {
                        commitDragSelection(payload.categories[1])
                    } else {
                        withAnimation(AppTheme.Motion.spring) {
                            dragOffset = .zero
                            hoveredCategoryId = nil
                        }
                    }
                }
        )
    }

    private func categoryDropBucket(_ cat: CategorizePayload.Category, directionHint: String?) -> some View {
        let isHovered = (hoveredCategoryId == cat.id) || (activeSwipeTarget?.id == cat.id && evaluation == nil)
        let accentPalette: DomainPalette = (isTwoCategoryDeck && cat.id == payload.categories[1].id) ? .violet : .blue

        return Button {
            guard evaluation == nil else { return }
            selectCategory(cat)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let directionHint {
                        Text(directionHint)
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(isHovered ? accentPalette.text : AppTheme.textSubtle)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(isHovered ? accentPalette.softBg : AppTheme.subtleBg)
                            )
                    }

                    Spacer()

                    if evaluation != nil && cat.id == currentItem.categoryId {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(DomainPalette.emerald.solid)
                    } else if evaluation != nil && cat.id == selectedCategoryId {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(DomainPalette.rose.solid)
                    }
                }

                Text(cat.titleFr)
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(categoryTitleColor(cat.id, isHovered: isHovered, hoverPalette: accentPalette))
                    .multilineTextAlignment(.leading)

                Text(cat.subtitleVi)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: isTwoCategoryDeck ? 96 : 64, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(categoryBg(cat.id, isHovered: isHovered, hoverPalette: accentPalette))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(
                        categoryBorder(cat.id, isHovered: isHovered, hoverPalette: accentPalette),
                        lineWidth: (isHovered || (evaluation != nil && (cat.id == currentItem.categoryId || cat.id == selectedCategoryId))) ? 2 : 1
                    )
            )
            .scaleEffect(isHovered ? 1.02 : 1.0)
            .animation(AppTheme.Motion.quick, value: isHovered)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: CategoryDropFramePreferenceKey.self,
                        value: [cat.id: geo.frame(in: .named(stageCoordinateSpace))]
                    )
                }
            )
        }
        .buttonStyle(.plain)
        .disabled(evaluation != nil)
    }

    private func hitTestCategory(at point: CGPoint) -> String? {
        // Also check shifted card center so dragging either pointer or card over a bucket works intuitively
        let shiftedCenter = CGPoint(
            x: cardCenterInStage.x + dragOffset.width,
            y: cardCenterInStage.y + dragOffset.height
        )
        for (catId, frame) in categoryFrames {
            let expanded = frame.insetBy(dx: -8, dy: -8)
            if expanded.contains(point) || expanded.contains(shiftedCenter) {
                return catId
            }
        }
        return nil
    }

    private func commitDragSelection(_ cat: CategorizePayload.Category) {
        withAnimation(AppTheme.Motion.spring) {
            dragOffset = .zero
            hoveredCategoryId = nil
        }
        selectCategory(cat)
    }

    private func categoryBg(_ id: String, isHovered: Bool, hoverPalette: DomainPalette) -> Color {
        if evaluation == nil {
            return isHovered ? hoverPalette.softBg : AppTheme.cardBg
        }
        if id == currentItem.categoryId { return DomainPalette.emerald.softBg }
        if id == selectedCategoryId { return DomainPalette.rose.softBg }
        return AppTheme.nestedBg
    }

    private func categoryBorder(_ id: String, isHovered: Bool, hoverPalette: DomainPalette) -> Color {
        if evaluation == nil {
            return isHovered ? hoverPalette.solid : AppTheme.inputBorder
        }
        if id == currentItem.categoryId { return DomainPalette.emerald.solid }
        if id == selectedCategoryId { return DomainPalette.rose.solid }
        return AppTheme.border
    }

    private func categoryTitleColor(_ id: String, isHovered: Bool, hoverPalette: DomainPalette) -> Color {
        if evaluation == nil {
            return isHovered ? hoverPalette.text : AppTheme.textPrimary
        }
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
            dragOffset = .zero
            hoveredCategoryId = nil
        }
    }

    private func advance() {
        speech.stop()
        if index + 1 < payload.items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                selectedCategoryId = nil
                evaluation = nil
                hasAttemptedCurrentItem = false
                dragOffset = .zero
                hoveredCategoryId = nil
            }
        } else {
            onFinished(correctCount, payload.items.count)
        }
    }
}
