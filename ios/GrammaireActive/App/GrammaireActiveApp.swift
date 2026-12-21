import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
#if os(macOS)
import AppKit
#endif

@main
struct GrammaireActiveApp: App {
    @State private var store = CurriculumStore()
    @State private var speech = SpeechService()
    @State private var dictionary = DictionaryService()
    @State private var settings = AppSettingsStore()
    @State private var toast = ToastCenter()
    #if MAC_PREVIEW
    @State private var progressStore = LocalProgressStore()
    #endif

    init() {
        #if os(macOS)
        NSApplication.shared.setActivationPolicy(.regular)
        DispatchQueue.main.async {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup("Grammaire Active A1–B2") {
            #if MAC_PREVIEW
            RootTabView()
                .environment(store)
                .environment(speech)
                .environment(dictionary)
                .environment(settings)
                .environment(toast)
                .environment(progressStore)
                .tint(AppTheme.accent)
                .preferredColorScheme(settings.theme.colorScheme)
                .frame(minWidth: 390, minHeight: 720)
            #else
            RootTabView()
                .environment(store)
                .environment(speech)
                .environment(dictionary)
                .environment(settings)
                .environment(toast)
                .tint(AppTheme.accent)
                .preferredColorScheme(settings.theme.colorScheme)
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 430, height: 860)
        #endif
        #if !MAC_PREVIEW
        .modelContainer(for: [
            UnitProgressRecord.self,
            ExerciseAttemptRecord.self,
            SRSCardRecord.self,
            AutoEvaluationRecord.self
        ])
        #endif
    }
}
