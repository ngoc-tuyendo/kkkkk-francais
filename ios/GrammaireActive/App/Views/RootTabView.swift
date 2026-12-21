import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif

struct RootTabView: View {
    @Environment(AppSettingsStore.self) private var settings
    @Environment(ToastCenter.self) private var toast

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var progressStore
    private var srsCards: [SRSCardRecord] { progressStore.srsCards }
    #else
    @Query private var srsCards: [SRSCardRecord]
    #endif

    private var dueCount: Int {
        let now = Date()
        return srsCards.filter { $0.nextReviewDate <= now }.count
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

                // Unified Responsive Bottom Bar (Section 3.2)
                UnifiedBottomBar(
                    selectedTab: $settings.selectedTab,
                    dueCount: dueCount,
                    onOpenSettings: {
                        settings.showSettingsSheet = true
                    }
                )
            }
            .background(AppTheme.pageBg.ignoresSafeArea())

            // Draggable Floating Quick Dictionary Bubble (Hybrid Offline + Gemini AI)
            FloatingDictionaryOverlay()
                .zIndex(45)

            // Global Floating Toast above Bottom Nav (Section 5.9)
            ToastOverlay()
                .padding(.bottom, 66)
                .zIndex(50)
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
}
