import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
import GrammaireCore

struct SRSReviewView: View {
    @Environment(CurriculumStore.self) private var store
    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var allCards: [SRSCardRecord] {
        modelContext.srsCards.sorted { $0.nextReviewDate < $1.nextReviewDate }
    }
    #else
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SRSCardRecord.nextReviewDate) private var allCards: [SRSCardRecord]
    #endif

    @State private var selectedLevelFilter: String = "all"
    @State private var showAnswer: Bool = false
    @State private var inspectTheoryUnit: GrammarUnit?

    private var dueCards: [SRSCardRecord] {
        let now = Date()
        return allCards.filter { card in
            guard card.nextReviewDate <= now else { return false }
            if selectedLevelFilter == "all" { return true }
            return card.levelId.lowercased() == selectedLevelFilter
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            FrostedHeaderBar {
                VStack(spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Révision (SRS)")
                                .font(AppTheme.FontStyle.pageTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text("Ôn tập ngắt quãng SM-2 xuyên A1–B2")
                                .font(AppTheme.FontStyle.micro)
                                .foregroundStyle(AppTheme.textMuted)
                        }
                        Spacer()
                        Text("\(dueCards.count) đến hạn")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(dueCards.isEmpty ? DomainPalette.emerald.text : DomainPalette.rose.text)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(dueCards.isEmpty ? DomainPalette.emerald.softBg : DomainPalette.rose.softBg))
                    }

                    FilterPillStrip(
                        selection: $selectedLevelFilter,
                        items: [
                            FilterPillItem(value: "all", label: "Tất cả", count: countDue(for: nil)),
                            FilterPillItem(value: "a1", label: "A1", count: countDue(for: "a1")),
                            FilterPillItem(value: "a2", label: "A2", count: countDue(for: "a2")),
                            FilterPillItem(value: "b1", label: "B1", count: countDue(for: "b1")),
                            FilterPillItem(value: "b2", label: "B2", count: countDue(for: "b2"))
                        ]
                    )
                }
            }

            ScrollView {
                Group {
                    if let card = dueCards.first {
                        reviewDeckView(card: card)
                    } else {
                        EmptyDashedState(
                            icon: "sparkles",
                            title: "Không có thẻ đến hạn!",
                            subtitle: "Khi bạn làm sai hoặc thiếu dấu trong bất kỳ bài A1–B2 nào, hệ thống SM-2 sẽ tự động xếp lịch ôn tại đây.\nTổng thẻ đang theo dõi: \(allCards.count)"
                        )
                    }
                }
                .padding(16)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(AppTheme.pageBg)
        }
        .sheet(item: $inspectTheoryUnit) { unit in
            UnitDetailView(unit: unit, onBack: { inspectTheoryUnit = nil })
                .edgeSwipeBack { inspectTheoryUnit = nil }
                #if os(macOS)
                .frame(minWidth: 420, idealWidth: 460, minHeight: 680, idealHeight: 760)
                #endif
        }
    }

    private func countDue(for levelId: String?) -> Int {
        let now = Date()
        return allCards.filter { card in
            card.nextReviewDate <= now && (levelId == nil || card.levelId.lowercased() == levelId)
        }.count
    }

    private func reviewDeckView(card: SRSCardRecord) -> some View {
        let cefr = CEFRLevel(levelId: card.levelId) ?? .a1
        let palette = DomainPalette.forCEFR(cefr)

        return VStack(spacing: 14) {
            HStack {
                Text("\(cefr.rawValue) · \(card.grammarTag)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.softBg))
                Spacer()
                Text("Lapses: \(card.lapses)")
                    .font(AppTheme.FontStyle.micro)
                    .foregroundStyle(AppTheme.textMuted)
            }

            VStack(spacing: 14) {
                Text("CÂU CẦN GHI NHỚ")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                Text(card.promptFr)
                    .font(AppTheme.FontStyle.hero)
                    .foregroundStyle(AppTheme.textPrimary)
                    .multilineTextAlignment(.center)

                if showAnswer {
                    Rectangle().fill(AppTheme.divider).frame(height: 1)

                    VStack(spacing: 10) {
                        Text(card.expectedAnswer)
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundStyle(AppTheme.success)

                        Text(card.explanationVi)
                            .font(AppTheme.FontStyle.body)
                            .foregroundStyle(AppTheme.textMuted)
                            .multilineTextAlignment(.center)

                        HStack(spacing: 8) {
                            OutlineButton(title: "Nghe phát âm", icon: "speaker.wave.2", compact: true) {
                                speech.speakFrench(card.expectedAnswer, slow: settings.slowSpeechDefault)
                            }
                            if let sourceUnit = store.unit(for: card.unitId) {
                                OutlineButton(title: "Xem lại lý thuyết", icon: "book", compact: true) {
                                    inspectTheoryUnit = sourceUnit
                                }
                            }
                        }
                    }
                } else {
                    PrimaryCTAButton(title: "Hiện đáp án & giải thích", icon: "eye") {
                        withAnimation(AppTheme.Motion.spring) {
                            showAnswer = true
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 1)
            )

            if showAnswer {
                VStack(spacing: 8) {
                    Text("Bạn nhớ câu này ở mức nào?")
                        .font(AppTheme.FontStyle.microHeader)
                        .foregroundStyle(AppTheme.textMuted)

                    HStack(spacing: 8) {
                        qualityButton(title: "Quên", subtitle: "1 ngày", palette: .rose) {
                            grade(card, quality: .again)
                        }
                        qualityButton(title: "Khó", subtitle: "Ôn sớm", palette: .amber) {
                            grade(card, quality: .hard)
                        }
                        qualityButton(title: "Nhớ tốt", subtitle: "SM-2", palette: .emerald) {
                            grade(card, quality: .good)
                        }
                    }
                }
            }
        }
    }

    private func qualityButton(title: String, subtitle: String, palette: DomainPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(AppTheme.FontStyle.control)
                Text(subtitle)
                    .font(.system(size: 10, weight: .semibold))
                    .opacity(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(palette.softBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .foregroundStyle(palette.text)
        }
        .buttonStyle(.plain)
    }

    private func grade(_ card: SRSCardRecord, quality: SRSReviewQuality) {
        card.applyReview(quality: quality)
        try? modelContext.save()
        withAnimation(AppTheme.Motion.spring) {
            showAnswer = false
        }
    }
}
