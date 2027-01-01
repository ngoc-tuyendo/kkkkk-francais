import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif
#if os(macOS)
import AppKit

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
#endif

@main
struct GrammaireActiveApp: App {
    #if MAC_PREVIEW
    // Run before @State stores initialize so settings/high scores from bare `GrammairePreview` carry over to `.app`.
    private let _legacyDefaultsMigrated: Void = GrammaireActiveApp.migrateLegacyPreviewDefaultsIfNeeded()
    #endif
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif
    @State private var store = CurriculumStore()
    @State private var speech = SpeechService()
    @State private var bookAudio = BookAudioPlayerService()
    @State private var dictionary = DictionaryService()
    @State private var vocab = VocabularyStore()
    @State private var settings = AppSettingsStore()
    @State private var toast = ToastCenter()
    #if MAC_PREVIEW
    @State private var progressStore = LocalProgressStore()
    #endif

    init() {
        #if os(macOS)
        NSApplication.shared.setActivationPolicy(.regular)
        // Only synthesize runtime Dock icon when running as a bare SwiftPM executable (not a .app bundle with AppIcon.icns).
        if Bundle.main.url(forResource: "AppIcon", withExtension: "icns") == nil {
            let iconURL = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("Assets.xcassets/AppIcon.appiconset/AppIcon.png")
            if let rawIcon = NSImage(contentsOf: iconURL) {
                let canvas = NSSize(width: 512, height: 512)
                let rounded = NSImage(size: canvas, flipped: false) { rect in
                    let inset = rect.insetBy(dx: 42, dy: 42)
                    let path = NSBezierPath(roundedRect: inset, xRadius: 96, yRadius: 96)
                    NSGraphicsContext.saveGraphicsState()
                    let shadow = NSShadow()
                    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
                    shadow.shadowOffset = NSSize(width: 0, height: -8)
                    shadow.shadowBlurRadius = 18
                    shadow.set()
                    NSColor.white.setFill()
                    path.fill()
                    NSGraphicsContext.restoreGraphicsState()
                    path.addClip()
                    rawIcon.draw(in: inset)
                    return true
                }
                NSApplication.shared.applicationIconImage = rounded
            }
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        #endif
    }

    #if MAC_PREVIEW
    private static func migrateLegacyPreviewDefaultsIfNeeded() {
        let defaults = UserDefaults.standard
        let migrationKey = "did_migrate_legacy_grammaire_preview_defaults_v1"
        guard !defaults.bool(forKey: migrationKey) else { return }
        guard let bundleID = Bundle.main.bundleIdentifier,
              !bundleID.isEmpty,
              bundleID != "GrammairePreview" else {
            return
        }
        if let legacy = defaults.persistentDomain(forName: "GrammairePreview"), !legacy.isEmpty {
            for (key, value) in legacy {
                if key.hasPrefix("NS") || key.hasPrefix("Apple") || key.hasPrefix("com.apple") {
                    continue
                }
                if defaults.object(forKey: key) == nil {
                    defaults.set(value, forKey: key)
                }
            }
        }
        defaults.set(true, forKey: migrationKey)
    }
    #endif

    var body: some Scene {
        WindowGroup("Grammaire Active") {
            #if MAC_PREVIEW
            RootTabView()
                .environment(store)
                .environment(speech)
                .environment(bookAudio)
                .environment(dictionary)
                .environment(vocab)
                .environment(settings)
                .environment(toast)
                .environment(progressStore)
                .tint(AppTheme.accent)
                .preferredColorScheme(settings.theme.colorScheme)
                .frame(minWidth: 390, minHeight: 720)
                .onAppear { wireAudioExclusivity() }
            #else
            RootTabView()
                .environment(store)
                .environment(speech)
                .environment(bookAudio)
                .environment(dictionary)
                .environment(vocab)
                .environment(settings)
                .environment(toast)
                .tint(AppTheme.accent)
                .preferredColorScheme(settings.theme.colorScheme)
                .onAppear { wireAudioExclusivity() }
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

    private func wireAudioExclusivity() {
        let speechService = speech
        let deckService = bookAudio
        deckService.onWillStartPlayback = { [weak speechService] in
            speechService?.stop()
        }
        speechService.onWillStartPlayback = { [weak deckService] in
            deckService?.pause()
        }
    }
}
