import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif

struct RootTabView: View {
    @Environment(AppSettingsStore.self) private var settings
    @Environment(BookAudioPlayerService.self) private var bookAudio
    @Environment(DictionaryService.self) private var dictionary
    @Environment(VocabularyStore.self) private var vocab
    @Environment(ToastCenter.self) private var toast

    @State private var lastRoadmapTapAt: Date? = nil

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var progressStore
    private var srsCards: [SRSCardRecord] { progressStore.srsCards }
    #else
    @Query private var srsCards: [SRSCardRecord]
    #endif

    private var dueCount: Int {
        let now = Date()
        let grammarDue = srsCards.filter {
            $0.exerciseId != "dictionary_quick" && $0.nextReviewDate <= now
        }.count
        return vocab.dueCount + grammarDue
    }

    private var shouldShowMiniAudioBar: Bool {
        let isOnAudioTab = (settings.selectedTab == .toolbox && settings.selectedToolboxTab == .audio)
        return !isOnAudioTab && bookAudio.hasActiveSession && bookAudio.currentCard != nil
    }

    var body: some View {
        @Bindable var settings = settings
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Active View Container (app-view-enter on module switch)
                Group {
                    switch settings.selectedTab {
                    case .roadmap:
                        RoadmapView()
                    case .review:
                        SRSReviewView()
                    case .toolbox:
                        ToolboxView()
                    case .profile:
                        SelfEvaluationView()
                    }
                }
                .id(settings.selectedTab)
                .transition(.opacity.combined(with: .offset(y: 6)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Persistent Commute Mini-Player when listening away from Tools -> Audio
                if shouldShowMiniAudioBar, let card = bookAudio.currentCard {
                    BookAudioMiniPlayerBar(card: card) {
                        withAnimation(AppTheme.Motion.quick) {
                            settings.selectedAudioLevel = card.cefr
                            settings.selectedToolboxTab = .audio
                            settings.selectedTab = .toolbox
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Unified Responsive Bottom Bar (Section 3.2)
                UnifiedBottomBar(
                    selectedTab: settings.selectedTab,
                    dueCount: dueCount,
                    onSelectTab: handleTabSelection,
                    onOpenSettings: {
                        settings.showSettingsSheet = true
                    }
                )
            }
            .background(AppBackgroundView())

            // Draggable Floating Quick Dictionary Bubble (Hybrid Offline + Gemini AI)
            FloatingDictionaryOverlay()
                .zIndex(45)

            // Global Floating Toast above Bottom Nav (Section 5.9)
            ToastOverlay()
                .padding(.bottom, 66)
                .zIndex(50)
        }
        .onAppear {
            vocab.seedFromExistingHistoryIfNeeded(
                cachedAIEntries: dictionary.cachedAIEntries,
                legacyDictionarySRSCards: srsCards
            )
        }
        .sheet(isPresented: $settings.showSettingsSheet) {
            SettingsSheetView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
                #if os(macOS)
                .frame(minWidth: 380, idealWidth: 420, minHeight: 460, idealHeight: 520)
                #endif
        }
    }

    private func handleTabSelection(_ tab: AppTab) {
        if tab == .roadmap {
            let now = Date()
            let isDoubleTap = lastRoadmapTapAt.map { now.timeIntervalSince($0) <= 0.45 } ?? false

            if settings.selectedTab != .roadmap {
                // 1st press from another tab: return to preserved sub-screen in Roadmap
                withAnimation(AppTheme.Motion.quick) {
                    settings.selectedTab = .roadmap
                }
                lastRoadmapTapAt = now
            } else if isDoubleTap {
                // 2nd consecutive press: pop all the way back to Roadmap start screen
                lastRoadmapTapAt = nil
                withAnimation(AppTheme.Motion.spring) {
                    settings.resetRoadmapToRoot()
                }
            } else {
                // 1st press while already on Roadmap: wait for a possible 2nd consecutive press
                lastRoadmapTapAt = now
            }
        } else {
            lastRoadmapTapAt = nil
            withAnimation(AppTheme.Motion.quick) {
                settings.selectedTab = tab
            }
        }
    }
}

// MARK: - Persistent Commute Mini-Player Bar

private struct BookAudioMiniPlayerBar: View {
    @Environment(BookAudioPlayerService.self) private var audio
    let card: AudioChunkCard
    let onOpenDeck: () -> Void

    var body: some View {
        let palette = DomainPalette.forModuleOrder(card.moduleOrder)
        let isActive = audio.isPlaying || audio.isWaitingGap

        VStack(spacing: 0) {
            Rectangle()
                .fill(AppTheme.border)
                .frame(height: 1)

            FlatProgressBar(value: audio.chunkProgress, color: palette.solid, height: 2.5)

            HStack(spacing: 10) {
                Button(action: onOpenDeck) {
                    HStack(spacing: 9) {
                        Image(systemName: isActive ? "waveform" : "headphones")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(palette.solid)
                            )

                        VStack(alignment: .leading, spacing: 1) {
                            Text(card.linesFr.first ?? card.textFr)
                                .font(AppTheme.FontStyle.control)
                                .foregroundStyle(AppTheme.textPrimary)
                                .lineLimit(1)
                            Text("\(card.shortBadge) · \(card.chunkBadge)")
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(AppTheme.textMuted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    audio.togglePlayPause()
                } label: {
                    Image(systemName: isActive ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(AppTheme.subtleBg))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isActive ? "Pause audio" : "Resume audio")

                Button {
                    audio.nextCard(autoPlayIfIdle: true)
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppTheme.textBody)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(AppTheme.subtleBg))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next audio card")

                Button {
                    withAnimation(AppTheme.Motion.quick) {
                        audio.stop()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppTheme.textMuted)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop and dismiss mini-player")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(AppTheme.barBg)
        }
    }
}
