import SwiftUI
import GrammaireCore

struct LabelDiagramView: View {
    let exercise: Exercise
    let payload: LabelDiagramPayload
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    var body: some View {
        switch payload.diagramKind {
        case .clock:
            InteractiveClockExerciseView(
                exercise: exercise,
                items: payload.clockItems ?? [],
                onItemEvaluated: onItemEvaluated,
                onFinished: onFinished
            )
        case .postcard:
            InteractivePostcardExerciseView(
                exercise: exercise,
                slots: payload.postcardSlots ?? [],
                onItemEvaluated: onItemEvaluated,
                onFinished: onFinished
            )
        }
    }
}

// MARK: - 1. Interactive Analog Clock (U16 Dire l'heure)

private struct InteractiveClockExerciseView: View {
    let exercise: Exercise
    let items: [LabelDiagramPayload.ClockItem]
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    private enum ActiveHand: String, CaseIterable {
        case hour = "Hour"
        case minute = "Minute"
    }

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var index: Int = 0
    @State private var selectedHour12: Int = 12   // 1...12
    @State private var selectedMinute: Int = 0    // 0...55 step 5
    @State private var activeHand: ActiveHand = .hour
    @State private var evaluation: EvaluationResult?
    @State private var correctCount: Int = 0
    @State private var hasAttemptedCurrentItem: Bool = false

    private var currentItem: LabelDiagramPayload.ClockItem? {
        guard index < items.count else { return nil }
        return items[index]
    }

    private var formattedSelectedDial: String {
        let h = selectedHour12 == 0 ? 12 : selectedHour12
        return String(format: "%d:%02d", h, selectedMinute)
    }

    var body: some View {
        ResettableScrollView(trigger: index) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(index + (evaluation != nil ? 1 : 0)) / Double(max(1, items.count)),
                    counterText: "\(min(index + 1, max(1, items.count)))/\(max(1, items.count))"
                )

                if let item = currentItem {
                    VStack(spacing: 14) {
                        // Prompt / Audio Bar
                        if exercise.hasAudio == true && (exercise.audioFile != nil || item.audioTranscriptFr != nil) {
                            HStack(spacing: 8) {
                                PrimaryCTAButton(
                                    title: exercise.audioFile != nil ? "Play CD" : "Listen",
                                    icon: exercise.audioFile != nil ? "headphones" : "speaker.wave.2.fill",
                                    compact: true
                                ) {
                                    playAudio(for: item, slow: false)
                                }
                                OutlineButton(title: "Slow 0.75×", icon: "tortoise.fill", compact: true) {
                                    playAudio(for: item, slow: true)
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            SelectableFrenchText(
                                text: item.promptFr,
                                fontSize: 17,
                                weight: .bold,
                                color: AppTheme.textPrimary,
                                alignment: .center
                            )
                            .frame(maxWidth: .infinity)

                            if exercise.hasAudio != true {
                                IconActionButton(systemName: "speaker.wave.2", label: "Listen", size: 30) {
                                    speech.speakFrench(item.audioTranscriptFr ?? item.promptFr, slow: settings.slowSpeechDefault)
                                }
                            }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .fill(AppTheme.nestedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                                .stroke(AppTheme.border, lineWidth: 1)
                        )

                        // Interactive Analog Clock Face
                        analogClockFace(item: item)
                            .frame(width: 228, height: 228)
                            .padding(.vertical, 4)

                        // Active Hand Selector & Live Dial Readout
                        HStack(spacing: 10) {
                            HStack(spacing: 4) {
                                ForEach(ActiveHand.allCases, id: \.self) { hand in
                                    let isSelected = activeHand == hand
                                    Button {
                                        activeHand = hand
                                    } label: {
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(hand == .hour ? AppTheme.textPrimary : DomainPalette.blue.solid)
                                                .frame(width: 7, height: 7)
                                            Text(hand.rawValue)
                                                .font(.system(size: 12, weight: .bold))
                                        }
                                        .foregroundStyle(isSelected ? AppTheme.activePillText : AppTheme.textMuted)
                                        .padding(.horizontal, 12)
                                        .frame(height: 30)
                                        .background(Capsule().fill(isSelected ? AppTheme.activePillBg : Color.clear))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(evaluation != nil)
                                }
                            }
                            .padding(3)
                            .background(Capsule().fill(AppTheme.subtleBg))

                            Spacer()

                            Text(formattedSelectedDial)
                                .font(.system(size: 16, weight: .heavy).monospacedDigit())
                                .foregroundStyle(DomainPalette.blue.text)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                        .fill(DomainPalette.blue.softBg)
                                )
                        }

                        // Fine-tuning Stepper Pills (great on both small iPhone screens & macOS)
                        if evaluation == nil {
                            HStack(spacing: 8) {
                                clockStepPill("-1h") { adjustHour(by: -1) }
                                clockStepPill("+1h") { adjustHour(by: 1) }
                                Spacer(minLength: 4)
                                clockStepPill("-5m") { adjustMinute(by: -5) }
                                clockStepPill("+5m") { adjustMinute(by: 5) }
                            }

                            PrimaryCTAButton(title: "Check Clock", icon: "checkmark") {
                                checkClock(item)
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
                            audioTranscript: item.audioTranscriptFr ?? item.promptFr,
                            audioFile: exercise.audioFile,
                            audioStartSec: item.audioStartSec,
                            audioEndSec: item.audioEndSec,
                            onNext: advance,
                            nextLabel: index + 1 < items.count ? "Next" : "Results",
                            onRetry: retryCurrentItem
                        )
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            resetForCurrentItem(autoPlay: true)
        }
    }

    private func analogClockFace(item: LabelDiagramPayload.ClockItem) -> some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2.0
            let center = CGPoint(x: size / 2.0, y: size / 2.0)

            let minuteDegrees = Double(selectedMinute) * 6.0
            let hourDegrees = (Double(selectedHour12 % 12) + Double(selectedMinute) / 60.0) * 30.0

            let targetMinuteDegrees = Double(item.targetMinute) * 6.0
            let targetHourDegrees = (Double(item.targetHour24 % 12) + Double(item.targetMinute) / 60.0) * 30.0

            ZStack {
                // Dial Face
                Circle()
                    .fill(AppTheme.inputBg)
                    .overlay(
                        Circle()
                            .stroke(
                                evaluation == nil
                                    ? AppTheme.activeBorder
                                    : (evaluation?.status == .correct ? DomainPalette.emerald.solid : DomainPalette.rose.solid),
                                lineWidth: evaluation == nil ? 2 : 3
                            )
                    )
                    .shadow(color: .black.opacity(0.06), radius: 8, y: 3)

                // 60 Minute & Hour Ticks
                ForEach(0..<60, id: \.self) { tick in
                    let isHourTick = tick % 5 == 0
                    Rectangle()
                        .fill(isHourTick ? AppTheme.textPrimary : AppTheme.textSubtle.opacity(0.5))
                        .frame(width: isHourTick ? 2.2 : 1, height: isHourTick ? 9 : 4.5)
                        .offset(y: -(radius - (isHourTick ? 11 : 9)))
                        .rotationEffect(.degrees(Double(tick) * 6.0))
                }

                // Hour Numbers 1...12
                ForEach(1...12, id: \.self) { hour in
                    let angle = (Double(hour) * 30.0 - 90.0) * .pi / 180.0
                    let numRadius = radius - 28
                    Text("\(hour)")
                        .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(AppTheme.textPrimary)
                        .position(
                            x: center.x + CGFloat(cos(angle)) * numRadius,
                            y: center.y + CGFloat(sin(angle)) * numRadius
                        )
                }

                // Ghost target hands if user got it wrong (clear visual correction!)
                if let evaluation, evaluation.status != .correct {
                    clockHand(length: radius * 0.50, width: 5, color: DomainPalette.emerald.solid.opacity(0.55), angleDegrees: targetHourDegrees, showKnob: false)
                    clockHand(length: radius * 0.74, width: 3.5, color: DomainPalette.emerald.solid.opacity(0.65), angleDegrees: targetMinuteDegrees, showKnob: false)
                }

                // User Hour Hand
                clockHand(
                    length: radius * 0.48,
                    width: activeHand == .hour && evaluation == nil ? 6 : 5,
                    color: activeHand == .hour && evaluation == nil ? AppTheme.textPrimary : AppTheme.textBody,
                    angleDegrees: hourDegrees,
                    showKnob: activeHand == .hour && evaluation == nil
                )

                // User Minute Hand
                clockHand(
                    length: radius * 0.72,
                    width: activeHand == .minute && evaluation == nil ? 4.5 : 3.5,
                    color: DomainPalette.blue.solid,
                    angleDegrees: minuteDegrees,
                    showKnob: activeHand == .minute && evaluation == nil
                )

                // Center Pivot Cap
                Circle()
                    .fill(AppTheme.textPrimary)
                    .frame(width: 11, height: 11)
                    .overlay(Circle().stroke(AppTheme.cardBg, lineWidth: 2))
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard evaluation == nil else { return }
                        let dx = value.location.x - center.x
                        let dy = value.location.y - center.y
                        let dist = hypot(dx, dy)
                        guard dist > 12 else { return }

                        // Angle clockwise from 12 o'clock (0...360)
                        var deg = atan2(dy, dx) * 180.0 / .pi + 90.0
                        if deg < 0 { deg += 360.0 }

                        if activeHand == .hour {
                            let snappedHour = Int((deg / 30.0).rounded()) % 12
                            selectedHour12 = snappedHour == 0 ? 12 : snappedHour
                        } else {
                            let snappedMin = (Int((deg / 30.0 * 5.0).rounded()) % 60 + 60) % 60
                            // Snap to 5-minute ticks for effortless touch precision
                            let step5 = ((snappedMin + 2) / 5 * 5) % 60
                            selectedMinute = step5
                        }
                    }
            )
        }
    }

    private func clockHand(length: CGFloat, width: CGFloat, color: Color, angleDegrees: Double, showKnob: Bool) -> some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(color)
                .frame(width: width, height: length)
                .offset(y: -length / 2.0)

            if showKnob {
                Circle()
                    .fill(color)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                    .offset(y: -length)
            }
        }
        .rotationEffect(.degrees(angleDegrees))
    }

    private func clockStepPill(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(AppTheme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .fill(AppTheme.subtleBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .stroke(AppTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func adjustHour(by delta: Int) {
        let zeroBased = (selectedHour12 % 12 + delta + 12) % 12
        selectedHour12 = zeroBased == 0 ? 12 : zeroBased
        activeHand = .hour
    }

    private func adjustMinute(by delta: Int) {
        selectedMinute = (selectedMinute + delta + 60) % 60
        activeHand = .minute
    }

    private func playAudio(for item: LabelDiagramPayload.ClockItem, slow: Bool) {
        speech.playExerciseAudio(
            audioFile: exercise.audioFile,
            startSec: item.audioStartSec,
            endSec: item.audioEndSec,
            fallbackText: item.audioTranscriptFr ?? item.promptFr,
            slow: slow
        )
    }

    private func resetForCurrentItem(autoPlay: Bool) {
        speech.stop()
        selectedHour12 = 12
        selectedMinute = 0
        activeHand = .hour
        evaluation = nil
        hasAttemptedCurrentItem = false
        if autoPlay, exercise.hasAudio == true, let item = currentItem {
            playAudio(for: item, slow: settings.slowSpeechDefault)
        }
    }

    private func checkClock(_ item: LabelDiagramPayload.ClockItem) {
        let result = AnswerEvaluator.evaluateAnalogClock(
            selectedHour12: selectedHour12,
            selectedMinute: selectedMinute,
            item: item
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = result
        }
        if !hasAttemptedCurrentItem {
            hasAttemptedCurrentItem = true
            if result.status == .correct {
                correctCount += 1
            }
            onItemEvaluated(item.id, item.promptFr, formattedSelectedDial, result)
        }
    }

    private func retryCurrentItem() {
        withAnimation(AppTheme.Motion.quick) {
            evaluation = nil
        }
    }

    private func advance() {
        speech.stop()
        if index + 1 < items.count {
            withAnimation(AppTheme.Motion.quick) {
                index += 1
                resetForCurrentItem(autoPlay: true)
            }
        } else {
            onFinished(correctCount, items.count)
        }
    }
}

// MARK: - 2. Interactive French Postcard Drag-and-Drop (U21 Carte postale)

private struct PostcardSlotFramePreferenceKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct InteractivePostcardExerciseView: View {
    let exercise: Exercise
    let slots: [LabelDiagramPayload.PostcardSlot]
    let onItemEvaluated: (String, String, String, EvaluationResult) -> Void
    let onFinished: (Int, Int) -> Void

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var placedBySlotId: [String: String] = [:]  // slotId -> chipText
    @State private var selectedChipText: String? = nil
    @State private var draggingChipText: String? = nil
    @State private var dragLocation: CGPoint = .zero
    @State private var hoveredSlotId: String? = nil
    @State private var slotFrames: [String: CGRect] = [:]
    @State private var checkedResults: [String: Bool] = [:]
    @State private var evaluation: EvaluationResult?
    @State private var hasAttempted: Bool = false

    private let postcardStageSpace = "postcardStage"

    private var allChips: [String] {
        // Deterministic shuffle per exercise ID so chips stay stable during drag
        slots.map(\.expectedChipText).sorted { a, b in
            stableHash("\(a)|\(exercise.id)") < stableHash("\(b)|\(exercise.id)")
        }
    }

    private var placedValuesSet: Set<String> {
        Set(placedBySlotId.values)
    }

    private var unplacedChips: [String] {
        allChips.filter { !placedValuesSet.contains($0) }
    }

    private func slots(in zone: LabelDiagramPayload.PostcardZone) -> [LabelDiagramPayload.PostcardSlot] {
        slots.filter { $0.zone == zone }
    }

    private var hasPlaceDateSlots: Bool { !slots(in: .placeDate).isEmpty }
    private var hasStampSlot: Bool { !slots(in: .stamp).isEmpty }

    var body: some View {
        ResettableScrollView(trigger: exercise.id) {
            VStack(spacing: 14) {
                ExerciseHeaderBanner(
                    exercise: exercise,
                    progress: Double(placedBySlotId.count) / Double(max(1, slots.count)),
                    counterText: "\(placedBySlotId.count)/\(slots.count) placed"
                )

                ZStack(alignment: .topLeading) {
                    VStack(spacing: 14) {
                        // Visual French Carte Postale Canvas
                        postcardDiagramCard

                        // Draggable / Tappable Label Chip Bank
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("LABELS — DRAG TO POSTCARD OR TAP TO PLACE")
                                    .font(AppTheme.FontStyle.microHeader)
                                    .foregroundStyle(AppTheme.textMuted)
                                Spacer()
                                if !placedBySlotId.isEmpty && evaluation == nil {
                                    Button("Reset") {
                                        withAnimation(AppTheme.Motion.quick) {
                                            placedBySlotId.removeAll()
                                            selectedChipText = nil
                                        }
                                    }
                                    .font(AppTheme.FontStyle.micro)
                                    .foregroundStyle(AppTheme.danger)
                                    .buttonStyle(.plain)
                                }
                            }

                            if unplacedChips.isEmpty && evaluation == nil {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(DomainPalette.emerald.solid)
                                    Text("All labels placed! Tap any slot on the postcard to move it, or tap Check.")
                                        .font(AppTheme.FontStyle.caption)
                                        .foregroundStyle(AppTheme.textMuted)
                                }
                                .padding(.vertical, 6)
                            } else {
                                FlowChipLayout(spacing: 8) {
                                    ForEach(unplacedChips, id: \.self) { chip in
                                        draggableChipView(chip)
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
                                .stroke(AppTheme.border, lineWidth: 1)
                        )

                        if evaluation == nil {
                            PrimaryCTAButton(
                                title: "Check Postcard",
                                icon: "checkmark",
                                isDisabled: placedBySlotId.count < slots.count
                            ) {
                                checkPostcard()
                            }
                        }
                    }

                    // Live Floating Chip Following Pointer/Finger During Drag
                    if let draggingChipText {
                        Text(draggingChipText)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AppTheme.activePillText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(AppTheme.activePillBg)
                            )
                            .shadow(color: .black.opacity(0.22), radius: 10, y: 5)
                            .position(x: dragLocation.x, y: dragLocation.y - 26)
                            .allowsHitTesting(false)
                            .zIndex(50)
                    }
                }
                .coordinateSpace(name: postcardStageSpace)
                .onPreferenceChange(PostcardSlotFramePreferenceKey.self) { frames in
                    slotFrames = frames
                }

                if let evaluation {
                    FeedbackCardView(
                        result: evaluation,
                        audioTranscript: slots.map(\.expectedChipText).joined(separator: ", "),
                        onNext: {
                            let rightCount = checkedResults.values.filter { $0 }.count
                            onFinished(rightCount, slots.count)
                        },
                        nextLabel: "Results",
                        onRetry: retryWrongSlots
                    )
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
    }

    private var postcardDiagramCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("CARTE POSTALE", systemImage: "envelope.open.fill")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(DomainPalette.orange.text)
                Spacer()
                Text("France · A1")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(AppTheme.textSubtle)
            }

            // Classic French Postcard Split Layout (Left = Message, Divider, Right = Stamp + Address)
            HStack(alignment: .top, spacing: 12) {
                // LEFT SIDE: Place/Date + Message + Signature
                VStack(alignment: .leading, spacing: 10) {
                    if hasPlaceDateSlots {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("LIEU & DATE")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(AppTheme.textSubtle)
                            HStack(spacing: 6) {
                                ForEach(slots(in: .placeDate)) { slot in
                                    postcardDropZone(slot, compact: true)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("MESSAGE")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(AppTheme.textSubtle)
                        ForEach(slots(in: .messageBody)) { slot in
                            postcardDropZone(slot, compact: slots.count > 4)
                        }
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("SIGNATURE")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(AppTheme.textSubtle)
                        ForEach(slots(in: .signature)) { slot in
                            postcardDropZone(slot, compact: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                // CENTER VERTICAL DIVIDER
                Rectangle()
                    .fill(AppTheme.border)
                    .frame(width: 1)
                    .padding(.vertical, 4)

                // RIGHT SIDE: Stamp Box (Top-Right) + Recipient Address Lines
                VStack(alignment: .trailing, spacing: 12) {
                    if hasStampSlot {
                        ForEach(slots(in: .stamp)) { slot in
                            postcardDropZone(slot, isStamp: true)
                                .frame(width: 104, height: 74)
                        }
                    } else {
                        // Decorative postage stamp for U21 Ex 2
                        VStack(spacing: 3) {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(DomainPalette.orange.solid)
                            Text("TIMBRE")
                                .font(.system(size: 8.5, weight: .heavy))
                                .foregroundStyle(DomainPalette.orange.text)
                        }
                        .frame(width: 64, height: 54)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                .fill(DomainPalette.orange.softBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                                .foregroundStyle(DomainPalette.orange.solid)
                        )
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("DESTINATAIRE")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(AppTheme.textSubtle)
                        ForEach(slots(in: .addressBlock)) { slot in
                            postcardDropZone(slot, compact: slots.count > 4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .topTrailing)
            }
            .frame(minHeight: 220)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(DomainPalette.orange.border, lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }

    private func postcardDropZone(
        _ slot: LabelDiagramPayload.PostcardSlot,
        compact: Bool = false,
        isStamp: Bool = false
    ) -> some View {
        let placed = placedBySlotId[slot.id]
        let isHovered = hoveredSlotId == slot.id && evaluation == nil
        let isChecked = evaluation != nil
        let isCorrect = checkedResults[slot.id] == true

        let bg: Color
        let border: Color
        let textColor: Color

        if isChecked {
            bg = isCorrect ? DomainPalette.emerald.softBg : DomainPalette.rose.softBg
            border = isCorrect ? DomainPalette.emerald.solid : DomainPalette.rose.solid
            textColor = isCorrect ? DomainPalette.emerald.text : DomainPalette.rose.text
        } else if isHovered {
            bg = DomainPalette.blue.softBg
            border = DomainPalette.blue.solid
            textColor = DomainPalette.blue.text
        } else if placed != nil {
            bg = DomainPalette.indigo.softBg
            border = DomainPalette.indigo.border
            textColor = DomainPalette.indigo.text
        } else if selectedChipText != nil {
            bg = DomainPalette.blue.softBg.opacity(0.45)
            border = DomainPalette.blue.border
            textColor = DomainPalette.blue.text
        } else {
            bg = AppTheme.nestedBg
            border = AppTheme.inputBorder
            textColor = AppTheme.textSubtle
        }

        return Button {
            guard evaluation == nil else { return }
            withAnimation(AppTheme.Motion.quick) {
                if let chip = selectedChipText {
                    placedBySlotId[slot.id] = chip
                    selectedChipText = nil
                } else if placed != nil {
                    placedBySlotId.removeValue(forKey: slot.id)
                }
            }
        } label: {
            VStack(spacing: 3) {
                if let placed {
                    HStack(spacing: 4) {
                        Text(placed)
                            .font(.system(size: compact ? 11.5 : 12.5, weight: .bold))
                            .foregroundStyle(textColor)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        if isChecked {
                            Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(isCorrect ? DomainPalette.emerald.solid : DomainPalette.rose.solid)
                        }
                    }
                    if isChecked && !isCorrect {
                        Text("→ \(slot.expectedChipText)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(DomainPalette.emerald.text)
                            .lineLimit(2)
                    }
                } else {
                    if isStamp {
                        Image(systemName: "stamp")
                            .font(.system(size: 14))
                            .foregroundStyle(textColor)
                    }
                    Text(slot.slotLabelVi)
                        .font(.system(size: compact ? 10 : 10.5, weight: .medium))
                        .foregroundStyle(textColor)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, compact ? 7 : 10)
            .frame(maxWidth: .infinity, minHeight: isStamp ? 68 : (compact ? 36 : 48))
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .fill(bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .strokeBorder(
                        style: StrokeStyle(lineWidth: isHovered ? 2 : 1.2, dash: (placed == nil && !isChecked) ? [4, 3] : [])
                    )
                    .foregroundStyle(border)
            )
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: PostcardSlotFramePreferenceKey.self,
                        value: [slot.id: geo.frame(in: .named(postcardStageSpace))]
                    )
                }
            )
        }
        .buttonStyle(.plain)
        .disabled(evaluation != nil)
    }

    private func draggableChipView(_ chip: String) -> some View {
        let isSelected = selectedChipText == chip
        let isDragging = draggingChipText == chip

        return Text(chip)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isSelected ? AppTheme.activePillText : AppTheme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .fill(isSelected ? AppTheme.activePillBg : AppTheme.subtleBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .stroke(isSelected ? AppTheme.activePillBg : AppTheme.inputBorder, lineWidth: 1)
            )
            .opacity(isDragging ? 0.35 : 1.0)
            .onTapGesture {
                guard evaluation == nil else { return }
                withAnimation(AppTheme.Motion.quick) {
                    selectedChipText = (selectedChipText == chip) ? nil : chip
                }
            }
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named(postcardStageSpace))
                    .onChanged { value in
                        guard evaluation == nil else { return }
                        draggingChipText = chip
                        selectedChipText = nil
                        dragLocation = value.location
                        hoveredSlotId = hitTestSlot(at: value.location)
                    }
                    .onEnded { value in
                        guard evaluation == nil else { return }
                        let targetId = hitTestSlot(at: value.location)
                        withAnimation(AppTheme.Motion.spring) {
                            if let targetId {
                                placedBySlotId[targetId] = chip
                            }
                            draggingChipText = nil
                            hoveredSlotId = nil
                        }
                    }
            )
    }

    private func hitTestSlot(at point: CGPoint) -> String? {
        for (slotId, frame) in slotFrames {
            if frame.insetBy(dx: -8, dy: -8).contains(point) {
                return slotId
            }
        }
        return nil
    }

    private func checkPostcard() {
        var results: [String: Bool] = [:]
        var right = 0
        for slot in slots {
            let placed = placedBySlotId[slot.id] ?? ""
            let ok = AnswerEvaluator.normalize(placed) == AnswerEvaluator.normalize(slot.expectedChipText)
            results[slot.id] = ok
            if ok { right += 1 }

            if !hasAttempted {
                let itemEval = EvaluationResult(
                    status: ok ? .correct : .incorrect,
                    canonicalAnswer: slot.expectedChipText,
                    feedbackVi: ok
                        ? slot.explanationVi
                        : "Vị trí « \(slot.slotLabelVi) » cần đặt « \(slot.expectedChipText) ». \(slot.explanationVi)"
                )
                onItemEvaluated(slot.id, "Carte postale · \(slot.slotLabelVi)", placed, itemEval)
            }
        }
        hasAttempted = true
        checkedResults = results

        let allGood = right == slots.count
        let summary = EvaluationResult(
            status: allGood ? .correct : .incorrect,
            canonicalAnswer: slots.map(\.expectedChipText).joined(separator: " · "),
            feedbackVi: allGood
                ? "Xuất sắc! Bạn đã sắp xếp đúng toàn bộ \(slots.count)/\(slots.count) thành phần trên bưu thiếp kiểu Pháp."
                : "Đúng \(right)/\(slots.count) vị trí. Hãy xem gợi ý màu xanh trên bưu thiếp hoặc bấm Retry để đặt lại các ô sai!"
        )
        withAnimation(AppTheme.Motion.flip) {
            evaluation = summary
        }
    }

    private func retryWrongSlots() {
        withAnimation(AppTheme.Motion.quick) {
            for (slotId, isCorrect) in checkedResults where !isCorrect {
                placedBySlotId.removeValue(forKey: slotId)
            }
            checkedResults.removeAll()
            evaluation = nil
            selectedChipText = nil
        }
    }

    private func stableHash(_ s: String) -> UInt64 {
        var h: UInt64 = 5381
        for b in s.utf8 {
            h = ((h << 5) &+ h) &+ UInt64(b)
        }
        return h
    }
}
