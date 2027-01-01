import SwiftUI
import Observation
import GrammaireCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Adaptive Color Helper (100% Light + Dark Parity)

extension Color {
    static func hex(_ hex: UInt32, alpha: Double = 1.0) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    static func adaptive(
        light: UInt32,
        lightAlpha: Double = 1.0,
        dark: UInt32,
        darkAlpha: Double = 1.0
    ) -> Color {
        #if os(iOS)
        return Color(UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? dark : light
            let alpha = isDark ? darkAlpha : lightAlpha
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: CGFloat(alpha)
            )
        })
        #elseif os(macOS)
        return Color(NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            let isDark = match == .darkAqua
            let hex = isDark ? dark : light
            let alpha = isDark ? darkAlpha : lightAlpha
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: CGFloat(alpha)
            )
        })
        #else
        return Color.hex(light, alpha: lightAlpha)
        #endif
    }
}

// MARK: - Semantic Domain Palette (Centralized — Section 2.4)

struct DomainPalette: Sendable {
    let softBg: Color
    let text: Color
    let border: Color
    let solid: Color
    let dot: Color

    static let blue = DomainPalette(
        softBg: .adaptive(light: 0xEFF6FF, dark: 0x172554, darkAlpha: 0.55),
        text: .adaptive(light: 0x1E40AF, dark: 0xBFDBFE),
        border: .adaptive(light: 0xBFDBFE, lightAlpha: 0.85, dark: 0x1E40AF, darkAlpha: 0.75),
        solid: .adaptive(light: 0x2563EB, dark: 0x3B82F6),
        dot: .adaptive(light: 0x3B82F6, dark: 0x60A5FA)
    )

    static let violet = DomainPalette(
        softBg: .adaptive(light: 0xF5F3FF, dark: 0x2E1065, darkAlpha: 0.55),
        text: .adaptive(light: 0x5B21B6, dark: 0xDDD6FE),
        border: .adaptive(light: 0xDDD6FE, lightAlpha: 0.85, dark: 0x5B21B6, darkAlpha: 0.75),
        solid: .adaptive(light: 0x7C3AED, dark: 0x8B5CF6),
        dot: .adaptive(light: 0x8B5CF6, dark: 0xA78BFA)
    )

    static let orange = DomainPalette(
        softBg: .adaptive(light: 0xFFF7ED, dark: 0x431407, darkAlpha: 0.55),
        text: .adaptive(light: 0x9A3412, dark: 0xFED7AA),
        border: .adaptive(light: 0xFED7AA, lightAlpha: 0.85, dark: 0x9A3412, darkAlpha: 0.75),
        solid: .adaptive(light: 0xEA580C, dark: 0xF97316),
        dot: .adaptive(light: 0xF97316, dark: 0xFB923C)
    )

    static let teal = DomainPalette(
        softBg: .adaptive(light: 0xF0FDFA, dark: 0x042F2E, darkAlpha: 0.55),
        text: .adaptive(light: 0x115E59, dark: 0x99F6E4),
        border: .adaptive(light: 0x99F6E4, lightAlpha: 0.85, dark: 0x115E59, darkAlpha: 0.75),
        solid: .adaptive(light: 0x0D9488, dark: 0x14B8A6),
        dot: .adaptive(light: 0x14B8A6, dark: 0x2DD4BF)
    )

    static let indigo = DomainPalette(
        softBg: .adaptive(light: 0xEEF2FF, dark: 0x1E1B4B, darkAlpha: 0.55),
        text: .adaptive(light: 0x3730A3, dark: 0xC7D2FE),
        border: .adaptive(light: 0xC7D2FE, lightAlpha: 0.85, dark: 0x3730A3, darkAlpha: 0.75),
        solid: .adaptive(light: 0x4F46E5, dark: 0x6366F1),
        dot: .adaptive(light: 0x6366F1, dark: 0x818CF8)
    )

    static let emerald = DomainPalette(
        softBg: .adaptive(light: 0xECFDF5, dark: 0x022C22, darkAlpha: 0.6),
        text: .adaptive(light: 0x047857, dark: 0x6EE7B7),
        border: .adaptive(light: 0xA7F3D0, dark: 0x065F46),
        solid: .adaptive(light: 0x059669, dark: 0x10B981),
        dot: .adaptive(light: 0x10B981, dark: 0x34D399)
    )

    static let amber = DomainPalette(
        softBg: .adaptive(light: 0xFFFBEB, dark: 0x451A03, darkAlpha: 0.45),
        text: .adaptive(light: 0x92400E, dark: 0xFDE68A),
        border: .adaptive(light: 0xFDE68A, dark: 0x92400E),
        solid: .adaptive(light: 0xD97706, dark: 0xF59E0B),
        dot: .adaptive(light: 0xF59E0B, dark: 0xFBBF24)
    )

    static let rose = DomainPalette(
        softBg: .adaptive(light: 0xFFF1F2, dark: 0x4C0519, darkAlpha: 0.5),
        text: .adaptive(light: 0x9F1239, dark: 0xFECDD3),
        border: .adaptive(light: 0xFECDD3, dark: 0x9F1239, darkAlpha: 0.8),
        solid: .adaptive(light: 0xE11D48, dark: 0xF43F5E),
        dot: .adaptive(light: 0xF43F5E, dark: 0xFB7185)
    )

    static func forCEFR(_ level: CEFRLevel) -> DomainPalette {
        switch level {
        case .a1: return .blue
        case .a2: return .teal
        case .b1: return .amber
        case .b2: return .rose
        }
    }

    static func forModuleOrder(_ order: Int) -> DomainPalette {
        switch (order - 1) % 5 {
        case 0: return .blue
        case 1: return .violet
        case 2: return .orange
        case 3: return .teal
        default: return .indigo
        }
    }

    static func forScore(_ percent: Double) -> DomainPalette {
        switch percent {
        case 80...: return .emerald
        case 65..<80: return .blue
        case 45..<65: return .amber
        default: return .rose
        }
    }
}

// MARK: - Universal Design System Tokens (UI_UX_GUIDE.md)

enum AppTheme {
    // 2.1 Neutral Surfaces (subtle translucency so the AppBackground photo shines through cleanly)
    static let pageBg = Color.adaptive(light: 0xF8FAFC, dark: 0x020617)           // slate-50 / slate-950 (opaque for sheets)
    static let cardBg = Color.adaptive(light: 0xFFFFFF, lightAlpha: 0.84, dark: 0x0F172A, darkAlpha: 0.80)
    static let barBg = Color.adaptive(light: 0xFFFFFF, lightAlpha: 0.86, dark: 0x0F172A, darkAlpha: 0.84)
    static let subtleBg = Color.adaptive(light: 0xF1F5F9, lightAlpha: 0.84, dark: 0x1E293B, darkAlpha: 0.78)
    static let nestedBg = Color.adaptive(light: 0xF8FAFC, lightAlpha: 0.76, dark: 0x1E293B, darkAlpha: 0.52)
    static let inputBg = Color.adaptive(light: 0xFFFFFF, lightAlpha: 0.90, dark: 0x020617, darkAlpha: 0.84)
    static let backdrop = Color.hex(0x020617, alpha: 0.50)                        // slate-950/50

    // 2.1 Borders & Dividers
    static let border = Color.adaptive(light: 0xE2E8F0, dark: 0x1E293B)           // slate-200 / slate-800
    static let inputBorder = Color.adaptive(light: 0xE2E8F0, dark: 0x334155)      // slate-200 / slate-700
    static let divider = Color.adaptive(light: 0xF1F5F9, dark: 0x1E293B)          // slate-100 / slate-800
    static let activeBorder = Color.adaptive(light: 0xCBD5E1, dark: 0x334155)     // slate-300 / slate-700

    // 2.1 Text Hierarchy (Levels 1–4)
    static let textPrimary = Color.adaptive(light: 0x0F172A, dark: 0xF8FAFC)      // slate-900 / slate-50
    static let textBody = Color.adaptive(light: 0x334155, dark: 0xE2E8F0)         // slate-700 / slate-200
    static let textMuted = Color.adaptive(light: 0x64748B, dark: 0x94A3B8)        // slate-500 / slate-400
    static let textSubtle = Color.adaptive(light: 0x94A3B8, dark: 0x64748B)       // slate-400 / slate-500

    // 2.2 Action & Status Tokens
    static let primaryCtaBg = Color.adaptive(light: 0x0F172A, dark: 0x2563EB)     // slate-900 / blue-600
    static let primaryCtaText = Color.white
    static let disabledBg = Color.adaptive(light: 0xE2E8F0, dark: 0x334155)       // slate-200 / slate-700
    static let disabledText = Color.adaptive(light: 0x94A3B8, dark: 0x64748B)     // slate-400 / slate-500

    static let activePillBg = Color.adaptive(light: 0x0F172A, dark: 0xF1F5F9)     // slate-900 / slate-100
    static let activePillText = Color.adaptive(light: 0xFFFFFF, dark: 0x0F172A)   // white / slate-900

    static let accent = Color.adaptive(light: 0x2563EB, dark: 0x60A5FA)           // blue-600 / blue-400
    static let selectedBg = Color.adaptive(light: 0xEFF6FF, lightAlpha: 0.7, dark: 0x172554, darkAlpha: 0.45)
    static let selectedBorder = Color.adaptive(light: 0x60A5FA, dark: 0x3B82F6)   // blue-400 / blue-500

    static let success = Color.adaptive(light: 0x059669, dark: 0x10B981)          // emerald-600 / emerald-500
    static let warning = Color.adaptive(light: 0xD97706, dark: 0xF59E0B)          // amber-600 / amber-500
    static let danger = Color.adaptive(light: 0xE11D48, dark: 0xF43F5E)           // rose-600 / rose-500

    static let toastBg = Color.adaptive(light: 0x0F172A, dark: 0x1E293B)          // slate-900 / slate-800
    static let toastErrorBg = Color.hex(0xBE123C)                                 // rose-700
    static let toastBorder = Color.hex(0x334155, alpha: 0.65)
    static let toastUndo = Color.hex(0xFCD34D)                                    // amber-300

    // 2.5 Radius Scale
    enum Radius {
        static let xs: CGFloat = 6   // rounded-md (chips, inline badge)
        static let sm: CGFloat = 8   // rounded-lg (buttons, icon buttons, segmented tab)
        static let md: CGFloat = 12  // rounded-xl (inputs, segmented track, toast)
        static let lg: CGFloat = 16  // rounded-2xl (main cards, accordions, empty box)
        static let sheet: CGFloat = 24 // rounded-t-3xl (mobile bottom sheet)
    }

    // 6.1 Motion Curves
    enum Motion {
        static let spring = Animation.spring(response: 0.30, dampingFraction: 0.86)
        static let sheet = Animation.spring(response: 0.34, dampingFraction: 0.88)
        static let quick = Animation.easeOut(duration: 0.20)
        static let flip = Animation.spring(response: 0.26, dampingFraction: 0.84)
    }

    // 2.5 Typography Helpers (Plus Jakarta Sans fallback to clean rounded/sans system font)
    enum FontStyle {
        static let hero = Font.system(size: 22, weight: .heavy, design: .default)
        static let pageTitle = Font.system(size: 18, weight: .heavy, design: .default)
        static let cardTitle = Font.system(size: 15, weight: .bold, design: .default)
        static let sectionTitle = Font.system(size: 14, weight: .bold, design: .default)
        static let body = Font.system(size: 13.5, weight: .regular, design: .default)
        static let bodyMedium = Font.system(size: 13.5, weight: .medium, design: .default)
        static let control = Font.system(size: 12, weight: .semibold, design: .default)
        static let caption = Font.system(size: 12, weight: .regular, design: .default)
        static let micro = Font.system(size: 11, weight: .semibold, design: .default)
        static let microHeader = Font.system(size: 11, weight: .bold, design: .default)
    }
}

// MARK: - App Navigation Tabs

enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case roadmap
    case review
    case toolbox
    case profile

    var id: String { rawValue }

    var label: String {
        switch self {
        case .roadmap: return "Roadmap"
        case .review: return "Review"
        case .toolbox: return "Tools"
        case .profile: return "Profile"
        }
    }

    var icon: String {
        switch self {
        case .roadmap: return "map"
        case .review: return "rectangle.stack"
        case .toolbox: return "book.closed"
        case .profile: return "checkmark.seal"
        }
    }

    var activeIcon: String {
        switch self {
        case .roadmap: return "map.fill"
        case .review: return "rectangle.stack.fill"
        case .toolbox: return "book.closed.fill"
        case .profile: return "checkmark.seal.fill"
        }
    }
}

enum ToolboxTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case audio
    case ipa
    case conjugaison

    var id: String { rawValue }
}

enum ReviewTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case vocab
    case grammar

    var id: String { rawValue }
}

enum RoadmapBrowseMode: String, Hashable, Sendable {
    case byLevel
    case bySpiral
}

enum UnitDetailSegment: String, Hashable, Sendable {
    case theory
    case exercises
}

// MARK: - Theme & App Preferences Manager

enum ThemePreference: String, CaseIterable, Identifiable {
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum SpeechSpeedPreset: Double, CaseIterable, Identifiable, Hashable {
    case slow = 0.75
    case relaxed = 0.90
    case normal = 1.00
    case fast = 1.15

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .slow: return "0.75x"
        case .relaxed: return "0.9x"
        case .normal: return "1.0x"
        case .fast: return "1.15x"
        }
    }
}

enum SpeechEngineMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case gemini = "gemini"
    case offline = "offline"
    case apple = "apple"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gemini: return "Gemini"
        case .offline: return "Cache+Apple"
        case .apple: return "Apple"
        }
    }

    var descriptionText: String {
        switch self {
        case .gemini:
            return "Gemini 3.8 TTS + offline cache. Auto-falls back to Apple if offline or quota exceeded."
        case .offline:
            return "Plays cached Gemini audio first, Apple voice for new phrases (0 API calls)."
        case .apple:
            return "Always uses Apple built-in voice (100% offline, 0 API calls)."
        }
    }
}

struct GeminiVoicePreset: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let tone: String

    var displayLabel: String { "\(label) (\(tone))" }

    static let curatedFrench: [GeminiVoicePreset] = [
        GeminiVoicePreset(id: "Kore", label: "Kore", tone: "Female · Clear"),
        GeminiVoicePreset(id: "Aoede", label: "Aoede", tone: "Female · Natural"),
        GeminiVoicePreset(id: "Leda", label: "Leda", tone: "Female · Youthful"),
        GeminiVoicePreset(id: "Sulafat", label: "Sulafat", tone: "Female · Warm"),
        GeminiVoicePreset(id: "Zephyr", label: "Zephyr", tone: "Female · Bright"),
        GeminiVoicePreset(id: "Puck", label: "Puck", tone: "Male · Friendly"),
        GeminiVoicePreset(id: "Charon", label: "Charon", tone: "Male · Clear"),
        GeminiVoicePreset(id: "Orus", label: "Orus", tone: "Male · Firm"),
        GeminiVoicePreset(id: "Achird", label: "Achird", tone: "Male · Warm")
    ]
}

@MainActor
@Observable
final class AppSettingsStore {
    var theme: ThemePreference {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "app_theme_pref") }
    }
    var speechSpeed: SpeechSpeedPreset {
        didSet {
            UserDefaults.standard.set(speechSpeed.rawValue, forKey: "app_speech_speed")
            UserDefaults.standard.set(speechSpeed == .slow, forKey: "app_slow_speech")
        }
    }
    var speechEngine: SpeechEngineMode {
        didSet { UserDefaults.standard.set(speechEngine.rawValue, forKey: "app_speech_engine") }
    }
    var geminiVoiceName: String {
        didSet { UserDefaults.standard.set(geminiVoiceName, forKey: "app_gemini_voice") }
    }
    var preferredVoiceId: String {
        didSet { UserDefaults.standard.set(preferredVoiceId, forKey: "app_voice_id") }
    }
    var slowSpeechDefault: Bool {
        get { speechSpeed == .slow }
        set { speechSpeed = newValue ? .slow : .normal }
    }
    var showFloatingDictionary: Bool {
        didSet { UserDefaults.standard.set(showFloatingDictionary, forKey: "app_show_floating_dict") }
    }
    var geminiApiKey: String {
        didSet { UserDefaults.standard.set(geminiApiKey, forKey: "app_gemini_api_key") }
    }
    var userName: String {
        didSet { UserDefaults.standard.set(userName, forKey: "app_user_name") }
    }
    var avatarImageData: Data?
    var selectedTab: AppTab = .roadmap
    var selectedToolboxTab: ToolboxTab = .audio
    var selectedReviewTab: ReviewTab = .vocab
    var activeStudyUnitCode: String? = nil
    var selectedAudioLevel: CEFRLevel {
        didSet { UserDefaults.standard.set(selectedAudioLevel.rawValue, forKey: "app_selected_audio_level") }
    }
    var showSettingsSheet: Bool = false

    // Preserved Roadmap sub-navigation state across tab switches
    var roadmapNavigationPath: [String] = []
    var roadmapBrowseMode: RoadmapBrowseMode = .byLevel
    var roadmapShowSearch: Bool = false
    var roadmapSearchQuery: String = ""
    var roadmapOpenModuleId: String? = nil
    var roadmapSelectedConceptId: String = "concept_verbs_aux"
    var roadmapUnitSegments: [String: UnitDetailSegment] = [:]
    var roadmapResetToken: Int = 0

    func resetRoadmapToRoot() {
        roadmapNavigationPath.removeAll()
        roadmapShowSearch = false
        roadmapSearchQuery = ""
        roadmapBrowseMode = .byLevel
        roadmapUnitSegments.removeAll()
        roadmapResetToken += 1
    }

    var displayName: String {
        let trimmed = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Profile" : trimmed
    }

    var userInitials: String? {
        let parts = userName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
        guard !parts.isEmpty else { return nil }
        if parts.count == 1 {
            return String(parts[0].prefix(1)).uppercased()
        }
        let first = String(parts.first!.prefix(1))
        let last = String(parts.last!.prefix(1))
        return (first + last).uppercased()
    }

    private static var avatarFileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("GrammaireActive", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("profile_avatar.jpg")
    }

    init() {
        if let raw = UserDefaults.standard.string(forKey: "app_theme_pref"),
           let pref = ThemePreference(rawValue: raw) {
            self.theme = pref
        } else {
            self.theme = .light
        }
        let savedSpeed = UserDefaults.standard.double(forKey: "app_speech_speed")
        if let preset = SpeechSpeedPreset(rawValue: savedSpeed) {
            self.speechSpeed = preset
        } else if UserDefaults.standard.bool(forKey: "app_slow_speech") {
            self.speechSpeed = .slow
        } else {
            self.speechSpeed = .normal
        }
        self.preferredVoiceId = UserDefaults.standard.string(forKey: "app_voice_id") ?? ""
        if let rawEngine = UserDefaults.standard.string(forKey: "app_speech_engine"),
           let mode = SpeechEngineMode(rawValue: rawEngine) {
            self.speechEngine = mode
        } else {
            self.speechEngine = .gemini
        }
        let savedGeminiVoice = UserDefaults.standard.string(forKey: "app_gemini_voice") ?? ""
        self.geminiVoiceName = savedGeminiVoice.isEmpty ? "Kore" : savedGeminiVoice
        if UserDefaults.standard.object(forKey: "app_show_floating_dict") == nil {
            self.showFloatingDictionary = true
        } else {
            self.showFloatingDictionary = UserDefaults.standard.bool(forKey: "app_show_floating_dict")
        }
        self.geminiApiKey = UserDefaults.standard.string(forKey: "app_gemini_api_key") ?? ""
        self.userName = UserDefaults.standard.string(forKey: "app_user_name") ?? ""
        if let rawAudioLevel = UserDefaults.standard.string(forKey: "app_selected_audio_level"),
           let lvl = CEFRLevel(rawValue: rawAudioLevel) {
            self.selectedAudioLevel = lvl
        } else {
            self.selectedAudioLevel = .a1
        }
        if let url = Self.avatarFileURL, let data = try? Data(contentsOf: url) {
            self.avatarImageData = data
        } else {
            self.avatarImageData = nil
        }
    }

    func setAvatarImageData(_ rawData: Data) {
        let processed = Self.compressedAvatarJPEG(from: rawData, maxDimension: 400) ?? rawData
        self.avatarImageData = processed
        if let url = Self.avatarFileURL {
            try? processed.write(to: url, options: .atomic)
        }
    }

    func removeAvatar() {
        self.avatarImageData = nil
        if let url = Self.avatarFileURL {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private static func compressedAvatarJPEG(from rawData: Data, maxDimension: CGFloat) -> Data? {
        #if canImport(UIKit)
        guard let image = UIImage(data: rawData) else { return nil }
        let size = image.size
        let maxSide = max(size.width, size.height)
        let scale = maxSide > maxDimension ? (maxDimension / maxSide) : 1.0
        let targetSize = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.82)
        #elseif canImport(AppKit)
        guard let image = NSImage(data: rawData) else { return nil }
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let maxSide = max(size.width, size.height)
        let scale = maxSide > maxDimension ? (maxDimension / maxSide) : 1.0
        let targetSize = NSSize(width: max(1, round(size.width * scale)), height: max(1, round(size.height * scale)))
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: size),
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82])
        #else
        return rawData
        #endif
    }
}

// MARK: - Global Toast Center (Section 5.9)

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
    let undoLabel: String?

    static func == (lhs: ToastMessage, rhs: ToastMessage) -> Bool {
        lhs.id == rhs.id
    }
}

@MainActor
@Observable
final class ToastCenter {
    var current: ToastMessage?
    private var undoAction: (() -> Void)?
    private var dismissTask: Task<Void, Never>?

    func show(_ text: String, isError: Bool = false, undoLabel: String? = nil, onUndo: (() -> Void)? = nil) {
        dismissTask?.cancel()
        undoAction = onUndo
        withAnimation(AppTheme.Motion.spring) {
            current = ToastMessage(text: text, isError: isError, undoLabel: undoLabel)
        }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.dismiss()
            }
        }
    }

    func triggerUndo() {
        let action = undoAction
        dismiss()
        action?()
    }

    func dismiss() {
        dismissTask?.cancel()
        undoAction = nil
        withAnimation(AppTheme.Motion.quick) {
            current = nil
        }
    }
}

// MARK: - Cross-Platform View Helpers

extension String {
    /// Diacritic- and case-insensitive search (Section 5.6: NFD strip + đ -> d)
    func normalizedForSearch() -> String {
        let folded = self
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        return folded
    }

    func matchesQuery(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return true }
        return self.normalizedForSearch().contains(q.normalizedForSearch())
    }
}

extension View {
    @ViewBuilder
    func disableAutocapitalization() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder
    func presentExercise<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        #if os(iOS)
        self.fullScreenCover(item: item, content: content)
        #else
        self.sheet(item: item) { value in
            content(value)
                .frame(minWidth: 420, idealWidth: 440, minHeight: 700, idealHeight: 800)
        }
        #endif
    }

    @ViewBuilder
    func hideNavigationChrome() -> some View {
        #if os(iOS)
        self
            .toolbar(.hidden, for: .navigationBar)
            .navigationBarBackButtonHidden(true)
        #else
        self
            .navigationBarBackButtonHidden(true)
        #endif
    }

    /// Re-enables UIKit's native left-edge interactive pop gesture on iOS even when
    /// the system navigation bar is hidden in favor of a custom header bar.
    @ViewBuilder
    func enableNativeSwipeBack() -> some View {
        #if os(iOS)
        self.background(NativeInteractivePopEnabler())
        #else
        self
        #endif
    }

    /// Adds a smooth left-edge swipe-right gesture (standard iOS back direction)
    /// for fullScreenCover/sheet views and macOS Preview where UIKit's pop gesture isn't present.
    func edgeSwipeBack(enabled: Bool = true, onBack: @escaping () -> Void) -> some View {
        self.modifier(InteractiveEdgeSwipeBackModifier(enabled: enabled, onBack: onBack))
    }
}

#if os(iOS)
import UIKit

private final class InteractivePopEnablerViewController: UIViewController {
    weak var coordinator: NativeInteractivePopEnabler.Coordinator?

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        enableInteractivePop()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        enableInteractivePop()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        enableInteractivePop()
    }

    func enableInteractivePop() {
        guard let nav = navigationController, let coordinator else { return }
        coordinator.navigationController = nav
        nav.interactivePopGestureRecognizer?.isEnabled = true
        nav.interactivePopGestureRecognizer?.delegate = coordinator
    }
}

private struct NativeInteractivePopEnabler: UIViewControllerRepresentable {
    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var navigationController: UINavigationController?

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            gestureRecognizer === navigationController?.interactivePopGestureRecognizer
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> InteractivePopEnablerViewController {
        let vc = InteractivePopEnablerViewController()
        vc.view.backgroundColor = .clear
        vc.view.isUserInteractionEnabled = false
        vc.coordinator = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: InteractivePopEnablerViewController, context: Context) {
        uiViewController.coordinator = context.coordinator
        uiViewController.enableInteractivePop()
    }
}
#endif

#if os(macOS)
import AppKit

@MainActor
private final class MacSwipeBackTarget {
    let id = UUID()
    weak var hostWindow: NSWindow?
    var isEnabled: Bool
    var onProgress: (CGFloat) -> Void
    var onCommit: () -> Void
    var onCancel: () -> Void

    init(
        isEnabled: Bool,
        onProgress: @escaping (CGFloat) -> Void,
        onCommit: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.isEnabled = isEnabled
        self.onProgress = onProgress
        self.onCommit = onCommit
        self.onCancel = onCancel
    }
}

@MainActor
private final class MacSwipeBackCenter {
    static let shared = MacSwipeBackCenter()

    private enum GestureLock {
        case undecided
        case passthrough
        case backSwipe
    }

    private var targets: [MacSwipeBackTarget] = []
    private var monitor: Any?

    private var lock: GestureLock = .undecided
    private var activeTarget: MacSwipeBackTarget?
    private var accX: CGFloat = 0
    private var accY: CGFloat = 0
    private var lastDeltaX: CGFloat = 0
    private var pointerScrollView: NSScrollView?
    private var lastCommittedAt: Date = .distantPast

    func register(_ target: MacSwipeBackTarget) {
        targets.removeAll { $0.id == target.id }
        targets.append(target)
        installMonitorIfNeeded()
    }

    func unregister(_ target: MacSwipeBackTarget) {
        if activeTarget?.id == target.id {
            activeTarget = nil
            lock = .undecided
        }
        targets.removeAll { $0.id == target.id }
        if targets.isEmpty, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func installMonitorIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .swipe, .keyDown]) { event in
            nonisolated(unsafe) let capturedEvent = event
            let shouldConsume: Bool = MainActor.assumeIsolated {
                MacSwipeBackCenter.shared.handle(capturedEvent) == nil
            }
            return shouldConsume ? nil : event
        }
    }

    private func topTarget(for window: NSWindow) -> MacSwipeBackTarget? {
        // Never trigger underlying window navigation while a modal sheet is presented on top
        guard window.attachedSheet == nil else { return nil }
        return targets.last { $0.isEnabled && $0.hostWindow === window }
    }

    private func enclosingHorizontalScrollView(at locationInWindow: NSPoint, in window: NSWindow) -> NSScrollView? {
        guard let contentView = window.contentView else { return nil }
        let localPoint = contentView.convert(locationInWindow, from: nil)
        var current: NSView? = contentView.hitTest(localPoint)
        while let view = current {
            if let sv = view as? NSScrollView,
               let docView = sv.documentView,
               docView.bounds.width > sv.contentView.bounds.width + 2 {
                return sv
            }
            current = view.superview
        }
        return nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let window = event.window else { return event }

        switch event.type {
        case .scrollWheel:
            return handleScrollWheel(event, in: window)
        case .swipe:
            return handleThreeFingerSwipe(event, in: window)
        case .keyDown:
            return handleKeyDown(event, in: window)
        default:
            return event
        }
    }

    private func handleScrollWheel(_ event: NSEvent, in window: NSWindow) -> NSEvent? {
        guard event.hasPreciseScrollingDeltas else { return event }

        // Suppress leftover horizontal momentum right after a committed swipe-back
        if !event.momentumPhase.isEmpty {
            if Date().timeIntervalSince(lastCommittedAt) < 0.35 &&
                abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
                return nil
            }
            return event
        }

        if event.phase == .mayBegin || event.phase == .began {
            activeTarget?.onCancel()
            activeTarget = topTarget(for: window)
            lock = .undecided
            accX = 0
            accY = 0
            lastDeltaX = 0
            pointerScrollView = enclosingHorizontalScrollView(at: event.locationInWindow, in: window)
        }

        guard let target = activeTarget else { return event }

        if event.phase == .began || event.phase == .changed {
            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY
            accX += dx
            accY += dy

            if lock == .undecided {
                let distance = hypot(accX, accY)
                if distance >= 6 {
                    // macOS `scrollingDeltaX > 0` already respects Natural Scrolling for standard Back
                    let isHorizontalBack = accX > 0 && accX > abs(accY) * 1.45
                    if isHorizontalBack {
                        // Yield if cursor is over a horizontal ScrollView that still has content to scroll left
                        if let sv = pointerScrollView, sv.contentView.bounds.origin.x > 1 {
                            lock = .passthrough
                        } else {
                            lock = .backSwipe
                        }
                    } else {
                        lock = .passthrough
                    }
                }
            }

            if lock == .backSwipe {
                lastDeltaX = dx
                let offset = max(0, min(320, accX * 1.25))
                target.onProgress(offset)
                return nil
            }
            return event
        }

        if event.phase == .ended {
            defer {
                lock = .undecided
                activeTarget = nil
                pointerScrollView = nil
            }
            if lock == .backSwipe {
                let shouldCommit = accX >= 65 || (accX >= 32 && lastDeltaX >= 10)
                if shouldCommit {
                    lastCommittedAt = Date()
                    target.onCommit()
                } else {
                    target.onCancel()
                }
                return nil
            }
            return event
        }

        if event.phase == .cancelled {
            if lock == .backSwipe {
                target.onCancel()
                lock = .undecided
                activeTarget = nil
                pointerScrollView = nil
                return nil
            }
            lock = .undecided
            activeTarget = nil
            pointerScrollView = nil
        }

        return event
    }

    private func handleThreeFingerSwipe(_ event: NSEvent, in window: NSWindow) -> NSEvent? {
        guard let target = topTarget(for: window) else { return event }
        // In NSEvent.EventType.swipe: deltaX == -1 is physical swipe right, +1 is physical swipe left.
        let isBack = event.isDirectionInvertedFromDevice ? (event.deltaX < 0) : (event.deltaX > 0)
        guard isBack else { return event }
        lastCommittedAt = Date()
        target.onCommit()
        return nil
    }

    private func handleKeyDown(_ event: NSEvent, in window: NSWindow) -> NSEvent? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags == .command else { return event }
        guard let target = topTarget(for: window) else { return event }

        // Cmd + [ (standard macOS Back shortcut)
        if event.charactersIgnoringModifiers == "[" {
            target.onCommit()
            return nil
        }

        // Cmd + Left Arrow (only when not editing text so cursor jump to line start keeps working)
        if event.keyCode == 123 {
            let isEditingText = (window.firstResponder is NSTextView) || (window.firstResponder is NSTextField)
            if !isEditingText {
                target.onCommit()
                return nil
            }
        }
        return event
    }
}

private final class SwipeBackAnchorNSView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}

private struct MacSwipeBackWindowAnchor: NSViewRepresentable {
    let isEnabled: Bool
    let onProgress: (CGFloat) -> Void
    let onCommit: () -> Void
    let onCancel: () -> Void

    final class Coordinator {
        let target: MacSwipeBackTarget

        @MainActor
        init(
            isEnabled: Bool,
            onProgress: @escaping (CGFloat) -> Void,
            onCommit: @escaping () -> Void,
            onCancel: @escaping () -> Void
        ) {
            self.target = MacSwipeBackTarget(
                isEnabled: isEnabled,
                onProgress: onProgress,
                onCommit: onCommit,
                onCancel: onCancel
            )
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(isEnabled: isEnabled, onProgress: onProgress, onCommit: onCommit, onCancel: onCancel)
    }

    func makeNSView(context: Context) -> SwipeBackAnchorNSView {
        let view = SwipeBackAnchorNSView(frame: .zero)
        let target = context.coordinator.target
        view.onWindowChange = { window in
            target.hostWindow = window
            if window != nil {
                MacSwipeBackCenter.shared.register(target)
            } else {
                MacSwipeBackCenter.shared.unregister(target)
            }
        }
        return view
    }

    func updateNSView(_ nsView: SwipeBackAnchorNSView, context: Context) {
        let target = context.coordinator.target
        target.isEnabled = isEnabled
        target.onProgress = onProgress
        target.onCommit = onCommit
        target.onCancel = onCancel
        if let window = nsView.window, target.hostWindow !== window {
            target.hostWindow = window
            MacSwipeBackCenter.shared.register(target)
        }
    }

    static func dismantleNSView(_ nsView: SwipeBackAnchorNSView, coordinator: Coordinator) {
        nsView.onWindowChange = nil
        MacSwipeBackCenter.shared.unregister(coordinator.target)
    }
}
#endif

private struct InteractiveEdgeSwipeBackModifier: ViewModifier {
    let enabled: Bool
    let onBack: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var isEdgeTracking: Bool = false
    @State private var isCommitting: Bool = false
    @State private var didPassThresholdHaptic: Bool = false

    private let edgeWidth: CGFloat = 44
    private let dismissThreshold: CGFloat = 84
    private let predictedThreshold: CGFloat = 150

    private var indicatorProgress: CGFloat {
        min(1, max(0, dragOffset / dismissThreshold))
    }

    func body(content: Content) -> some View {
        content
            .offset(x: dragOffset)
            .shadow(
                color: Color.black.opacity(dragOffset > 0 ? 0.14 : 0),
                radius: 12,
                x: -4,
                y: 0
            )
            .overlay(alignment: .leading) {
                if dragOffset > 6 {
                    backEdgeIndicator
                        .padding(.leading, 10)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            #if os(macOS)
            .background(
                MacSwipeBackWindowAnchor(
                    isEnabled: enabled && !isCommitting,
                    onProgress: { offset in
                        guard !isCommitting else { return }
                        dragOffset = offset
                    },
                    onCommit: {
                        commitBackDismissal()
                    },
                    onCancel: {
                        guard !isCommitting else { return }
                        withAnimation(AppTheme.Motion.spring) {
                            dragOffset = 0
                        }
                    }
                )
            )
            #endif
            .simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .local)
                    .onChanged { value in
                        guard enabled && !isCommitting else { return }
                        if !isEdgeTracking {
                            let startedAtLeftEdge = value.startLocation.x <= edgeWidth
                            let isHorizontalRight = value.translation.width > 0 &&
                                value.translation.width > abs(value.translation.height) * 1.2
                            if startedAtLeftEdge && isHorizontalRight {
                                isEdgeTracking = true
                                didPassThresholdHaptic = false
                            } else {
                                return
                            }
                        }
                        let nextOffset = max(0, value.translation.width)
                        dragOffset = nextOffset
                        #if os(iOS)
                        if nextOffset >= dismissThreshold && !didPassThresholdHaptic {
                            didPassThresholdHaptic = true
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } else if nextOffset < dismissThreshold {
                            didPassThresholdHaptic = false
                        }
                        #endif
                    }
                    .onEnded { value in
                        guard isEdgeTracking else { return }
                        isEdgeTracking = false
                        didPassThresholdHaptic = false
                        let shouldDismiss = value.translation.width > dismissThreshold ||
                            value.predictedEndTranslation.width > predictedThreshold
                        if shouldDismiss {
                            commitBackDismissal()
                        } else {
                            withAnimation(AppTheme.Motion.spring) {
                                dragOffset = 0
                            }
                        }
                    }
            )
    }

    private var backEdgeIndicator: some View {
        let ready = indicatorProgress >= 1
        return Image(systemName: "chevron.left")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(ready ? Color.white : AppTheme.textPrimary)
            .frame(width: 34, height: 34)
            .background(
                Circle()
                    .fill(ready ? AppTheme.accent : AppTheme.cardBg.opacity(0.95))
                    .shadow(color: Color.black.opacity(0.16), radius: 6, y: 2)
            )
            .overlay(
                Circle()
                    .stroke(ready ? AppTheme.accent : AppTheme.border, lineWidth: 1)
            )
            .scaleEffect(0.75 + indicatorProgress * 0.25)
            .opacity(Double(min(1, indicatorProgress * 1.35)))
    }

    private func commitBackDismissal() {
        guard !isCommitting else { return }
        isCommitting = true
        withAnimation(AppTheme.Motion.quick) {
            dragOffset = 420
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(130))
            dragOffset = 0
            isCommitting = false
            onBack()
        }
    }
}
