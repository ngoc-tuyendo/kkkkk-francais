import SwiftUI
import AVFoundation
import Observation
import GrammaireCore

// MARK: - Inline Audio CD Track 43 Player Controller (Les sons du français)

@MainActor
@Observable
final class IPATrackPlayerController: NSObject, AVAudioPlayerDelegate {
    var isPlaying: Bool = false
    var currentTime: Double = 0
    var duration: Double = 166.38
    var isSlow: Bool = false
    var isLoaded: Bool = false

    private var player: AVAudioPlayer?
    private var pollTimer: Timer?

    func loadIfNeeded(url: URL?) {
        guard player == nil, let url else { return }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.enableRate = true
            p.prepareToPlay()
            self.player = p
            self.duration = max(1, p.duration)
            self.isLoaded = true
        } catch {
            self.isLoaded = false
        }
    }

    func togglePlayPause(url: URL?, onWillPlay: () -> Void) {
        if isPlaying {
            pause()
            return
        }
        loadIfNeeded(url: url)
        guard let player else { return }
        onWillPlay()
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        #endif
        player.rate = isSlow ? 0.75 : 1.0
        player.play()
        isPlaying = true
        startPolling()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        stopPolling()
    }

    func stop() {
        player?.stop()
        player?.currentTime = 0
        currentTime = 0
        isPlaying = false
        stopPolling()
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        let clamped = max(0, min(seconds, duration))
        player.currentTime = clamped
        currentTime = clamped
    }

    func skip(by delta: Double) {
        seek(to: currentTime + delta)
    }

    func toggleSpeed() {
        isSlow.toggle()
        if let player, isPlaying {
            player.rate = isSlow ? 0.75 : 1.0
        }
    }

    private func startPolling() {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let player = self.player else { return }
                self.currentTime = player.currentTime
                self.isPlaying = player.isPlaying
            }
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.currentTime = 0
            self.stopPolling()
        }
    }
}

// MARK: - Inline Track 43 CD Card inside Toolbox -> IPA

struct IPATrack43PlayerCard: View {
    let audioFile: String
    let trackNumber: Int

    @Environment(SpeechService.self) private var speech
    @Environment(BookAudioPlayerService.self) private var bookAudio

    @State private var controller = IPATrackPlayerController()

    private var trackURL: URL? {
        speech.audioURL(for: audioFile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    controller.togglePlayPause(url: trackURL) {
                        speech.stop()
                        bookAudio.pause()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(controller.isPlaying ? DomainPalette.rose.solid : DomainPalette.blue.solid)
                            .frame(width: 40, height: 40)
                        Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .offset(x: controller.isPlaying ? 0 : 1)
                    }
                }
                .buttonStyle(.plain)
                .disabled(trackURL == nil)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("CD TRACK \(trackNumber)")
                            .font(.system(size: 10, weight: .heavy).monospacedDigit())
                            .foregroundStyle(DomainPalette.blue.text)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(DomainPalette.blue.softBg))
                        Text("Page 89 · Native Audio")
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    Text("Les sons du français (Full IPA Audio)")
                        .font(AppTheme.FontStyle.sectionTitle)
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    controller.toggleSpeed()
                } label: {
                    Text(controller.isSlow ? "0.75×" : "1.0×")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(controller.isSlow ? DomainPalette.amber.text : AppTheme.textBody)
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .background(
                            Capsule().fill(controller.isSlow ? DomainPalette.amber.softBg : AppTheme.subtleBg)
                        )
                        .overlay(
                            Capsule().stroke(controller.isSlow ? DomainPalette.amber.border : AppTheme.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }

            // Interactive Scrubber + Skip Buttons
            HStack(spacing: 8) {
                Button {
                    controller.skip(by: -10)
                } label: {
                    Image(systemName: "gobackward.10")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppTheme.textBody)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                Slider(
                    value: Binding(
                        get: { controller.currentTime },
                        set: { controller.seek(to: $0) }
                    ),
                    in: 0...max(1, controller.duration)
                )
                .tint(DomainPalette.blue.solid)

                Button {
                    controller.skip(by: 10)
                } label: {
                    Image(systemName: "goforward.10")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppTheme.textBody)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                Text("\(AudioChunkCard.formatClock(controller.currentTime)) / \(AudioChunkCard.formatClock(controller.duration))")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(minWidth: 74, alignment: .trailing)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(controller.isPlaying ? DomainPalette.blue.solid : AppTheme.border, lineWidth: controller.isPlaying ? 1.5 : 1)
        )
        .onAppear {
            controller.loadIfNeeded(url: trackURL)
        }
        .onDisappear {
            controller.stop()
        }
    }
}

// MARK: - Interactive Minimal Pairs Trainer Sheet

struct IPAMinimalPairsView: View {
    let groups: [IPAMinimalPairGroup]
    var initialGroupId: String? = nil

    private enum TrainerMode: String, Hashable {
        case quiz
        case compare
    }

    private struct QuizQuestion: Identifiable {
        let id: String
        let group: IPAMinimalPairGroup
        let item: IPAMinimalPairItem
        let targetOption: IPAMinimalPairOption
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    @State private var selectedGroupId: String = "all"
    @State private var mode: TrainerMode = .quiz

    // Quiz State
    @State private var questions: [QuizQuestion] = []
    @State private var currentIndex: Int = 0
    @State private var selectedOptionId: String? = nil
    @State private var correctCount: Int = 0
    @State private var streak: Int = 0
    @State private var bestStreak: Int = 0
    @State private var isFinished: Bool = false

    private let bestAccuracyKey = "ipa_minimal_pairs_best_accuracy"
    private let bestStreakKey = "ipa_minimal_pairs_best_streak"

    private var filteredGroups: [IPAMinimalPairGroup] {
        if selectedGroupId == "all" { return groups }
        return groups.filter { $0.id == selectedGroupId }
    }

    private var currentQuestion: QuizQuestion? {
        guard currentIndex < questions.count else { return nil }
        return questions[currentIndex]
    }

    var body: some View {
        VStack(spacing: 0) {
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        IconActionButton(systemName: "xmark", label: "Close", size: 32) {
                            speech.stop()
                            dismiss()
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text("Minimal Pairs Trainer")
                                .font(AppTheme.FontStyle.cardTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text("Phân biệt cặp âm khó tiếng Pháp")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if mode == .quiz && !isFinished && streak >= 2 {
                            HStack(spacing: 3) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 11, weight: .bold))
                                Text("\(streak)")
                                    .font(.system(size: 11.5, weight: .heavy).monospacedDigit())
                            }
                            .foregroundStyle(DomainPalette.orange.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(DomainPalette.orange.softBg))
                        }
                    }

                    SegmentedPillControl(
                        selection: $mode,
                        options: [
                            SegmentedPillOption(value: .quiz, title: "Listen & Quiz"),
                            SegmentedPillOption(value: .compare, title: "Compare Pairs")
                        ]
                    )

                    FilterPillStrip(
                        selection: $selectedGroupId,
                        items: [FilterPillItem(value: "all", label: "All")] +
                            groups.map { FilterPillItem(value: $0.id, label: $0.label) }
                    )
                }
            }

            ResettableScrollView(trigger: "\(mode.rawValue)|\(selectedGroupId)|\(currentIndex)|\(isFinished)") {
                VStack(spacing: 14) {
                    if mode == .quiz {
                        if isFinished {
                            quizSummaryCard
                        } else if let q = currentQuestion {
                            quizCard(q)
                        }
                    } else {
                        comparePairsList
                    }
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
        }
        .background(AppBackgroundView())
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            speech.stop()
            dismiss()
        }
        .onAppear {
            if let initial = initialGroupId, groups.contains(where: { $0.id == initial }) {
                selectedGroupId = initial
            }
            startNewQuizSession(autoPlay: true)
        }
        .onChange(of: selectedGroupId) { _, _ in
            if mode == .quiz {
                startNewQuizSession(autoPlay: true)
            }
        }
        .onChange(of: mode) { _, newMode in
            speech.stop()
            if newMode == .quiz {
                startNewQuizSession(autoPlay: true)
            }
        }
        .onDisappear {
            speech.stop()
        }
    }

    // MARK: - Quiz Mode

    private func quizCard(_ q: QuizQuestion) -> some View {
        let isAnswered = selectedOptionId != nil
        let isCorrect = selectedOptionId == q.targetOption.id

        return VStack(spacing: 14) {
            // Progress Row
            HStack(spacing: 10) {
                FlatProgressBar(
                    value: Double(currentIndex + (isAnswered ? 1 : 0)) / Double(max(1, questions.count)),
                    color: DomainPalette.violet.solid,
                    height: 6
                )
                Text("\(currentIndex + 1)/\(questions.count)")
                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(AppTheme.textMuted)
            }

            // Audio Prompt Card
            VStack(spacing: 14) {
                HStack {
                    Text(q.group.label)
                        .font(.system(size: 12, weight: .heavy).monospaced())
                        .foregroundStyle(DomainPalette.violet.text)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(DomainPalette.violet.softBg))

                    Text(q.group.titleVi)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .lineLimit(1)

                    Spacer()
                }

                VStack(spacing: 8) {
                    Button {
                        speech.speakFrench(q.targetOption.word, slow: false)
                    } label: {
                        ZStack {
                            Circle()
                                .fill(DomainPalette.violet.softBg)
                                .frame(width: 72, height: 72)
                                .overlay(
                                    Circle().stroke(DomainPalette.violet.solid, lineWidth: 2)
                                )
                            Image(systemName: speech.isSpeaking ? "waveform" : "speaker.wave.2.fill")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(DomainPalette.violet.solid)
                        }
                    }
                    .buttonStyle(.plain)

                    Text("Tap to hear the French word, then pick the matching sound")
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 8) {
                        OutlineButton(title: "Replay 1.0×", icon: "arrow.clockwise", compact: true) {
                            speech.speakFrench(q.targetOption.word, slow: false)
                        }
                        OutlineButton(title: "Slow 0.75×", icon: "tortoise.fill", compact: true) {
                            speech.speakFrench(q.targetOption.word, slow: true)
                        }
                    }
                }
                .padding(.vertical, 6)

                // Contrasting Sound Options (2 or 3 choices)
                VStack(spacing: 10) {
                    ForEach(q.item.options) { opt in
                        optionButton(opt, in: q, isAnswered: isAnswered)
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

            // Post-answer Articulation Tip + Next
            if isAnswered {
                let palette: DomainPalette = isCorrect ? .emerald : .rose
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(palette.solid)
                        Text(isCorrect
                             ? "Chính xác! « \(q.targetOption.word) » \(q.targetOption.ipa)"
                             : "Từ vừa đọc là « \(q.targetOption.word) » \(q.targetOption.ipa) (\(q.targetOption.meaningVi))")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(palette.text)
                    }

                    Text(q.group.tipVi)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textBody)

                    Text("Mẹo: Chạm vào từng từ phía trên để nghe so sánh trực tiếp trước khi sang câu tiếp.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppTheme.textMuted)

                    PrimaryCTAButton(
                        title: currentIndex + 1 < questions.count ? "Next Pair" : "See Results",
                        icon: "arrow.right",
                        tint: palette.solid
                    ) {
                        advanceQuiz()
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .fill(palette.softBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
            }
        }
    }

    private func optionButton(_ opt: IPAMinimalPairOption, in q: QuizQuestion, isAnswered: Bool) -> some View {
        let isTarget = opt.id == q.targetOption.id
        let isChosen = opt.id == selectedOptionId

        let bg: Color
        let border: Color
        let titleColor: Color

        if !isAnswered {
            bg = AppTheme.nestedBg
            border = AppTheme.inputBorder
            titleColor = AppTheme.textPrimary
        } else if isTarget {
            bg = DomainPalette.emerald.softBg
            border = DomainPalette.emerald.solid
            titleColor = DomainPalette.emerald.text
        } else if isChosen {
            bg = DomainPalette.rose.softBg
            border = DomainPalette.rose.solid
            titleColor = DomainPalette.rose.text
        } else {
            bg = AppTheme.nestedBg
            border = AppTheme.border
            titleColor = AppTheme.textMuted
        }

        return Button {
            if isAnswered {
                // After answering, tapping any option lets you compare their sounds side by side!
                speech.speakFrench(opt.word, slow: settings.slowSpeechDefault)
            } else {
                selectAnswer(opt, for: q)
            }
        } label: {
            HStack(spacing: 12) {
                Text(opt.targetSound)
                    .font(.system(size: 14, weight: .heavy).monospaced())
                    .foregroundStyle(isAnswered && isTarget ? DomainPalette.emerald.text : DomainPalette.violet.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.xs, style: .continuous)
                            .fill(isAnswered && isTarget ? DomainPalette.emerald.softBg : DomainPalette.violet.softBg)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(opt.word)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(titleColor)
                        Text(opt.ipa)
                            .font(.system(size: 13, weight: .medium).monospaced())
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    if isAnswered {
                        Text(opt.meaningVi)
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                }

                Spacer()

                if isAnswered {
                    Image(systemName: isTarget ? "checkmark.circle.fill" : (isChosen ? "xmark.circle.fill" : "speaker.wave.1"))
                        .foregroundStyle(isTarget ? DomainPalette.emerald.solid : (isChosen ? DomainPalette.rose.solid : AppTheme.textSubtle))
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(border, lineWidth: isAnswered && (isTarget || isChosen) ? 1.75 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var quizSummaryCard: some View {
        let total = max(1, questions.count)
        let pct = Double(correctCount) / Double(total) * 100.0
        let palette = DomainPalette.forScore(pct)

        return VStack(spacing: 16) {
            CircularScoreGauge(percent: pct, size: 92, lineWidth: 8, subtitle: "EAR SCORE")

            VStack(spacing: 4) {
                Text("Minimal Pairs Complete!")
                    .font(AppTheme.FontStyle.hero)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("Đúng \(correctCount)/\(total) cặp âm · Chuỗi dài nhất: \(bestStreak)")
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }

            HStack(spacing: 10) {
                OutlineButton(title: "Drill Again", icon: "arrow.counterclockwise", fullWidth: true) {
                    startNewQuizSession(autoPlay: true)
                }
                PrimaryCTAButton(title: "Done", icon: "checkmark", tint: palette.solid) {
                    dismiss()
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Compare Side-by-Side Mode

    private var comparePairsList: some View {
        VStack(spacing: 14) {
            ForEach(filteredGroups) { group in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(group.label)
                            .font(.system(size: 13, weight: .heavy).monospaced())
                            .foregroundStyle(DomainPalette.violet.text)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(DomainPalette.violet.softBg))
                        Text(group.titleVi)
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                    }

                    Text(group.tipVi)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)

                    VStack(spacing: 8) {
                        ForEach(group.items) { item in
                            HStack(spacing: 8) {
                                ForEach(item.options) { opt in
                                    Button {
                                        speech.speakFrench(opt.word, slow: settings.slowSpeechDefault)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 4) {
                                                Text(opt.word)
                                                    .font(.system(size: 15, weight: .bold))
                                                    .foregroundStyle(AppTheme.textPrimary)
                                                Spacer()
                                                Image(systemName: "speaker.wave.1")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(DomainPalette.violet.solid)
                                            }
                                            Text(opt.ipa)
                                                .font(.system(size: 12, weight: .semibold).monospaced())
                                                .foregroundStyle(DomainPalette.violet.text)
                                            Text(opt.meaningVi)
                                                .font(.system(size: 11))
                                                .foregroundStyle(AppTheme.textMuted)
                                                .lineLimit(2)
                                        }
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                        .background(
                                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                                .fill(AppTheme.nestedBg)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                                .stroke(AppTheme.border, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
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
            }
        }
    }

    // MARK: - Quiz Logic

    private func startNewQuizSession(autoPlay: Bool) {
        speech.stop()
        var generated: [QuizQuestion] = []
        for group in filteredGroups {
            for item in group.items {
                if let target = item.options.randomElement() {
                    generated.append(
                        QuizQuestion(
                            id: "\(item.id)_\(UUID().uuidString.prefix(6))",
                            group: group,
                            item: item,
                            targetOption: target
                        )
                    )
                }
            }
        }
        generated.shuffle()
        let capped = Array(generated.prefix(12))
        questions = capped
        currentIndex = 0
        selectedOptionId = nil
        correctCount = 0
        streak = 0
        bestStreak = 0
        isFinished = capped.isEmpty

        if autoPlay, let first = capped.first {
            speech.speakFrench(first.targetOption.word, slow: settings.slowSpeechDefault)
        }
    }

    private func selectAnswer(_ option: IPAMinimalPairOption, for question: QuizQuestion) {
        selectedOptionId = option.id
        if option.id == question.targetOption.id {
            correctCount += 1
            streak += 1
            bestStreak = max(bestStreak, streak)
        } else {
            streak = 0
        }
    }

    private func advanceQuiz() {
        speech.stop()
        if currentIndex + 1 < questions.count {
            withAnimation(AppTheme.Motion.quick) {
                currentIndex += 1
                selectedOptionId = nil
            }
            if let next = currentQuestion {
                speech.speakFrench(next.targetOption.word, slow: settings.slowSpeechDefault)
            }
        } else {
            let pct = Int((Double(correctCount) / Double(max(1, questions.count)) * 100.0).rounded())
            let prevBest = UserDefaults.standard.integer(forKey: bestAccuracyKey)
            if pct > prevBest { UserDefaults.standard.set(pct, forKey: bestAccuracyKey) }
            let prevStreak = UserDefaults.standard.integer(forKey: bestStreakKey)
            if bestStreak > prevStreak { UserDefaults.standard.set(bestStreak, forKey: bestStreakKey) }
            withAnimation(AppTheme.Motion.spring) {
                isFinished = true
            }
        }
    }
}
