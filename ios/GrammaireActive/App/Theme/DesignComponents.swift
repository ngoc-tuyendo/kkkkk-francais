import SwiftUI
import GrammaireCore
#if !MAC_PREVIEW
import SwiftData
#endif
#if os(iOS)
import PhotosUI
import UIKit
import UniformTypeIdentifiers
#elseif os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

// MARK: - Backup JSON FileDocument (for iOS Files / iCloud Drive Export)

struct BackupJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - App Brand Icon View (iOS Assets.xcassets + macOS Preview)

struct AppBrandIconView: View {
    var size: CGFloat = 32

    var body: some View {
        brandImage
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .stroke(AppTheme.border, lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
    }

    private var brandImage: Image {
        #if MAC_PREVIEW
        if let bundledURL = Bundle.main.url(forResource: "BrandIcon", withExtension: "png"),
           let ns = NSImage(contentsOf: bundledURL) {
            return Image(nsImage: ns)
        }
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Theme
            .deletingLastPathComponent() // App
            .appendingPathComponent("Assets.xcassets/BrandIcon.imageset/BrandIcon.png")
        if let ns = NSImage(contentsOf: url) {
            return Image(nsImage: ns)
        }
        return Image(systemName: "book.closed.fill")
        #else
        return Image("BrandIcon")
        #endif
    }
}

// MARK: - App Photo Background View (iOS Assets.xcassets + macOS Preview)

struct AppBackgroundView: View {
    @Environment(\.colorScheme) private var colorScheme

    #if MAC_PREVIEW
    private static let cachedMacImage: NSImage? = {
        if let bundledURL = Bundle.main.url(forResource: "AppBackground", withExtension: "jpg"),
           let ns = NSImage(contentsOf: bundledURL) {
            return ns
        }
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Theme
            .deletingLastPathComponent() // App
            .appendingPathComponent("Assets.xcassets/AppBackground.imageset/AppBackground.jpg")
        return NSImage(contentsOf: url)
    }()
    #endif

    var body: some View {
        GeometryReader { geo in
            ZStack {
                photoLayer
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                // Soft adaptive veil for crisp readability in both Light & Dark modes
                (colorScheme == .dark
                    ? Color.hex(0x020617, alpha: 0.56)
                    : Color.hex(0xF8FAFC, alpha: 0.36))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var photoLayer: Image {
        #if MAC_PREVIEW
        if let ns = Self.cachedMacImage {
            return Image(nsImage: ns)
        }
        return Image(systemName: "photo")
        #else
        return Image("AppBackground")
        #endif
    }
}

// MARK: - Profile Avatar View

struct ProfileAvatarView: View {
    let imageData: Data?
    let initials: String?
    var size: CGFloat = 42
    var palette: DomainPalette = .blue

    var body: some View {
        ZStack {
            if let avatarImage = decodedImage {
                avatarImage
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(palette.softBg)
                    .frame(width: size, height: size)
                if let initials, !initials.isEmpty {
                    Text(initials)
                        .font(.system(size: size * 0.38, weight: .heavy))
                        .foregroundStyle(palette.text)
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: size * 0.52, weight: .semibold))
                        .foregroundStyle(palette.solid)
                }
            }
        }
        .overlay(
            Circle()
                .stroke(palette.border.opacity(0.8), lineWidth: 1)
        )
    }

    private var decodedImage: Image? {
        guard let imageData else { return nil }
        #if canImport(UIKit)
        if let ui = UIImage(data: imageData) {
            return Image(uiImage: ui)
        }
        #elseif canImport(AppKit)
        if let ns = NSImage(data: imageData) {
            return Image(nsImage: ns)
        }
        #endif
        return nil
    }
}

// MARK: - Subtle Press-Feedback Pill Button Style

private struct SubtlePressPillButtonStyle: ButtonStyle {
    enum PressTone { case neutral, danger }
    var tone: PressTone = .neutral

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let bg: Color = {
            guard pressed else { return AppTheme.cardBg }
            return tone == .danger ? DomainPalette.rose.softBg : AppTheme.subtleBg
        }()
        let border: Color = {
            guard pressed else { return AppTheme.border }
            return tone == .danger ? DomainPalette.rose.border : AppTheme.activeBorder
        }()
        let fg: Color = {
            guard pressed else { return tone == .danger ? AppTheme.textMuted : AppTheme.textBody }
            return tone == .danger ? AppTheme.danger : AppTheme.textPrimary
        }()

        configuration.label
            .foregroundStyle(fg)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .fill(bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous))
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

// MARK: - Buttons (Section 2.2 & 5.1)

struct PrimaryCTAButton: View {
    let title: String
    var icon: String? = nil
    var tint: Color = AppTheme.primaryCtaBg
    var isDisabled: Bool = false
    var compact: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: compact ? 12 : 13, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: compact ? 12 : 13, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isDisabled ? AppTheme.disabledText : AppTheme.primaryCtaText)
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 36 : 40)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .fill(isDisabled ? AppTheme.disabledBg : tint)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

struct OutlineButton: View {
    let title: String
    var icon: String? = nil
    var compact: Bool = false
    var fullWidth: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(AppTheme.textBody)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: compact ? 34 : 40)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .fill(AppTheme.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                    .stroke(AppTheme.inputBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct IconActionButton: View {
    let systemName: String
    let label: String
    var isActive: Bool = false
    var isDestructive: Bool = false
    var size: CGFloat = 34
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(
                    isDestructive ? AppTheme.danger :
                    isActive ? AppTheme.accent : AppTheme.textMuted
                )
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .fill(
                            isDestructive ? DomainPalette.rose.softBg :
                            isActive ? AppTheme.selectedBg : AppTheme.subtleBg
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                        .stroke(
                            isActive ? AppTheme.selectedBorder.opacity(0.6) : AppTheme.border.opacity(0.7),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

// MARK: - Progress & Circular Score Gauge (Section 2.3 & 5.8)

struct FlatProgressBar: View {
    let value: Double // 0.0 ... 1.0
    var color: Color = AppTheme.success
    var height: CGFloat = 6

    private var clamped: Double { min(1, max(0, value)) }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AppTheme.border)
                Capsule()
                    .fill(color)
                    .frame(width: max(clamped > 0 ? height : 0, geo.size.width * clamped))
                    .animation(AppTheme.Motion.spring, value: clamped)
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((clamped * 100).rounded()))%")
    }
}

struct MultiSegmentProgressBar: View {
    let primaryFraction: Double   // emerald (Mastered)
    let secondaryFraction: Double // amber (Familiar)
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            let p1 = min(1, max(0, primaryFraction))
            let p2 = min(1 - p1, max(0, secondaryFraction))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AppTheme.border)
                HStack(spacing: 1) {
                    if p1 > 0 {
                        Rectangle()
                            .fill(AppTheme.success)
                            .frame(width: geo.size.width * p1)
                    }
                    if p2 > 0 {
                        Rectangle()
                            .fill(AppTheme.warning)
                            .frame(width: geo.size.width * p2)
                    }
                }
                .clipShape(Capsule())
                .animation(AppTheme.Motion.spring, value: p1)
                .animation(AppTheme.Motion.spring, value: p2)
            }
        }
        .frame(height: height)
    }
}

struct CircularScoreGauge: View {
    let percent: Double // 0 ... 100
    var size: CGFloat = 78
    var lineWidth: CGFloat = 7
    var subtitle: String? = nil

    private var clamped: Double { min(100, max(0, percent)) }
    private var palette: DomainPalette { DomainPalette.forScore(clamped) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(AppTheme.border, lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: clamped / 100.0)
                .stroke(
                    palette.solid,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(AppTheme.Motion.spring, value: clamped)

            VStack(spacing: 1) {
                Text("\(Int(clamped.rounded()))%")
                    .font(.system(size: size * 0.24, weight: .heavy).monospacedDigit())
                    .foregroundStyle(AppTheme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(AppTheme.textMuted)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(subtitle ?? "Score")
        .accessibilityValue("\(Int(clamped.rounded()))%")
    }
}

// MARK: - Segmented Control with Sliding Indicator (Section 5.2)

struct SegmentedPillOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var badge: String? = nil
    var id: Value { value }
}

struct SegmentedPillControl<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [SegmentedPillOption<Value>]
    @Namespace private var pillNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let isSelected = selection == option.value
                Button {
                    if reduceMotion {
                        selection = option.value
                    } else {
                        withAnimation(AppTheme.Motion.spring) {
                            selection = option.value
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(option.title)
                            .font(AppTheme.FontStyle.control)
                            .lineLimit(1)
                        if let badge = option.badge {
                            Text(badge)
                                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? AppTheme.subtleBg : AppTheme.cardBg.opacity(0.6))
                                )
                                .foregroundStyle(isSelected ? AppTheme.textPrimary : AppTheme.textMuted)
                        }
                    }
                    .foregroundStyle(isSelected ? AppTheme.textPrimary : AppTheme.textMuted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(AppTheme.cardBg)
                                .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "active_segment_pill", in: pillNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(AppTheme.subtleBg)
        )
    }
}

// MARK: - Horizontal Filter Pill Strip (Section 5.2)

struct FilterPillItem<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    var count: Int? = nil
    var id: Value { value }
}

struct FilterPillStrip<Value: Hashable>: View {
    @Binding var selection: Value
    let items: [FilterPillItem<Value>]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items) { item in
                        let isSelected = selection == item.value
                        Button {
                            withAnimation(AppTheme.Motion.spring) {
                                selection = item.value
                            }
                            scrollToCenter(proxy: proxy, target: item.value)
                        } label: {
                            HStack(spacing: 5) {
                                Text(item.label)
                                    .font(AppTheme.FontStyle.control)
                                    .lineLimit(1)
                                if let count = item.count {
                                    Text("\(count)")
                                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                        .opacity(isSelected ? 0.85 : 0.7)
                                }
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(isSelected ? AppTheme.activePillBg : AppTheme.cardBg)
                            )
                            .foregroundStyle(isSelected ? AppTheme.activePillText : AppTheme.textMuted)
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .stroke(isSelected ? Color.clear : AppTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .id(item.value)
                    }
                }
                .padding(.horizontal, 2)
            }
            .onChange(of: selection) { _, newValue in
                scrollToCenter(proxy: proxy, target: newValue)
            }
            .onAppear {
                scrollToCenter(proxy: proxy, target: selection, animated: false)
            }
        }
    }

    private func scrollToCenter(proxy: ScrollViewProxy, target: Value, animated: Bool = true) {
        Task { @MainActor in
            if animated {
                withAnimation(AppTheme.Motion.spring) {
                    proxy.scrollTo(target, anchor: .center)
                }
            } else {
                proxy.scrollTo(target, anchor: .center)
            }
        }
    }
}

// MARK: - Single-Focus Accordion Card (Section 5.3)

struct AccordionCard<Header: View, Trailing: View, Content: View>: View {
    let isOpen: Bool
    let onToggle: () -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    if reduceMotion {
                        onToggle()
                    } else {
                        withAnimation(AppTheme.Motion.spring) {
                            onToggle()
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        header()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                trailing()

                Button {
                    if reduceMotion {
                        onToggle()
                    } else {
                        withAnimation(AppTheme.Motion.spring) {
                            onToggle()
                        }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppTheme.textMuted)
                        .rotationEffect(.degrees(isOpen ? 0 : -90))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isOpen ? "Collapse" : "Expand")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if isOpen {
                Rectangle()
                    .fill(AppTheme.divider)
                    .frame(height: 1)

                content()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(isOpen ? AppTheme.activeBorder : AppTheme.border, lineWidth: 1)
        )
        .shadow(color: isOpen ? .black.opacity(0.04) : .clear, radius: 6, y: 2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous))
    }
}

// MARK: - Expandable Search Bar (Section 5.3 & 5.7)

struct ExpandableSearchBar: View {
    @Binding var text: String
    let placeholder: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppTheme.textSubtle)

            TextField(placeholder, text: $text)
                .font(AppTheme.FontStyle.body)
                .foregroundStyle(AppTheme.textPrimary)
                .disableAutocapitalization()
                .autocorrectionDisabled()
                .textFieldStyle(.plain)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(AppTheme.textSubtle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(AppTheme.inputBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(AppTheme.inputBorder, lineWidth: 1)
        )
    }
}

// MARK: - Sticky Frosted Header & Sub-Page Header (Section 3.2 & 4)

struct FrostedHeaderBar<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            Rectangle()
                .fill(AppTheme.border)
                .frame(height: 1)
        }
        .background(AppTheme.barBg.ignoresSafeArea(edges: .top))
    }
}

struct SubPageHeaderBar<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    let onBack: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        FrostedHeaderBar {
            HStack(spacing: 10) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(AppTheme.textBody)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(AppTheme.subtleBg)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")

                Rectangle()
                    .fill(AppTheme.border)
                    .frame(width: 1, height: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(AppTheme.FontStyle.cardTitle)
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(AppTheme.FontStyle.micro)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing()
            }
        }
    }
}

// MARK: - Unified Responsive Bottom Bar (Section 3.2)

struct UnifiedBottomBar: View {
    let selectedTab: AppTab
    let dueCount: Int
    let onSelectTab: (AppTab) -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        GeometryReader { geo in
            let isDesktop = geo.size.width >= 580
            VStack(spacing: 0) {
                Rectangle()
                    .fill(AppTheme.border)
                    .frame(height: 1)

                Group {
                    if isDesktop {
                        desktopDock
                    } else {
                        mobileBar
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 54)
        .background(AppTheme.barBg.ignoresSafeArea(edges: .bottom))
    }

    private var mobileBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isActive = selectedTab == tab
                Button {
                    onSelectTab(tab)
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: isActive ? tab.activeIcon : tab.icon)
                            .font(.system(size: 19, weight: isActive ? .semibold : .regular))
                            .scaleEffect(isActive ? 1.06 : 1.0)
                            .foregroundStyle(isActive ? AppTheme.accent : AppTheme.textMuted)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .contentShape(Rectangle())

                        if tab == .review && dueCount > 0 {
                            Text(dueCount > 99 ? "99+" : "\(dueCount)")
                                .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(AppTheme.danger))
                                .offset(x: -14, y: 6)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.label)
                .help(tab.label)
            }

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
            .help("Settings")
        }
        .padding(.horizontal, 6)
    }

    private var desktopDock: some View {
        HStack(spacing: 8) {
            ForEach(AppTab.allCases) { tab in
                let isActive = selectedTab == tab
                Button {
                    onSelectTab(tab)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isActive ? tab.activeIcon : tab.icon)
                            .font(.system(size: 13, weight: .semibold))
                        Text(tab.label)
                            .font(.system(size: 13, weight: .semibold))
                        if tab == .review && dueCount > 0 {
                            Text("\(dueCount)")
                                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(AppTheme.danger))
                                .foregroundStyle(.white)
                        }
                    }
                    .foregroundStyle(isActive ? AppTheme.activePillText : AppTheme.textMuted)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(isActive ? AppTheme.activePillBg : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Button(action: onOpenSettings) {
                HStack(spacing: 6) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Settings")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(AppTheme.textBody)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(AppTheme.subtleBg)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: 1120)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Auto-Scroll-to-Top ScrollView Wrapper

struct ResettableScrollView<Trigger: Equatable, Content: View>: View {
    let trigger: Trigger
    var showsIndicators: Bool = true
    @ViewBuilder let content: () -> Content

    private let topAnchorId = "resettable_scroll_top_anchor"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: showsIndicators) {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 1)
                        .id(topAnchorId)
                    content()
                }
                .padding(.top, -1)
            }
            .onAppear {
                Task { @MainActor in
                    proxy.scrollTo(topAnchorId, anchor: .top)
                }
            }
            .onChange(of: trigger) { _, _ in
                withAnimation(AppTheme.Motion.quick) {
                    proxy.scrollTo(topAnchorId, anchor: .top)
                }
            }
        }
    }
}

// MARK: - Pixel-Aligned Proportional Table Row Layout

struct ProportionalTableRowLayout: Layout {
    let weights: [CGFloat]

    private func resolvedColumnWidths(totalWidth: CGFloat, count: Int) -> [CGFloat] {
        guard count > 0, totalWidth > 0 else { return [] }
        let safeWeights: [CGFloat] = (0..<count).map { idx in
            let w = idx < weights.count ? weights[idx] : 1.0
            return max(0.2, w)
        }
        let sum = safeWeights.reduce(0, +)
        var widths: [CGFloat] = []
        widths.reserveCapacity(count)
        var used: CGFloat = 0
        for i in 0..<count {
            if i == count - 1 {
                widths.append(max(0, totalWidth - used))
            } else {
                let w = (totalWidth * (safeWeights[i] / sum)).rounded(.down)
                widths.append(w)
                used += w
            }
        }
        return widths
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let count = subviews.count
        guard count > 0 else { return .zero }
        let totalWidth = proposal.width ?? 320
        let colWidths = resolvedColumnWidths(totalWidth: totalWidth, count: count)
        var maxHeight: CGFloat = 0
        for (idx, view) in subviews.enumerated() {
            let size = view.sizeThatFits(ProposedViewSize(width: colWidths[idx], height: nil))
            maxHeight = max(maxHeight, size.height)
        }
        return CGSize(width: totalWidth, height: maxHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = subviews.count
        guard count > 0 else { return }
        let colWidths = resolvedColumnWidths(totalWidth: bounds.width, count: count)
        var x = bounds.minX
        for (idx, view) in subviews.enumerated() {
            let w = colWidths[idx]
            view.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: w, height: bounds.height)
            )
            x += w
        }
    }
}

// MARK: - Feedback States: Empty, Error & Toast (Section 5.9)

struct EmptyDashedState: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var ctaTitle: String? = nil
    var onCTA: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(AppTheme.textSubtle)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(AppTheme.subtleBg)
                )

            Text(title)
                .font(AppTheme.FontStyle.sectionTitle)
                .foregroundStyle(AppTheme.textPrimary)
                .multilineTextAlignment(.center)

            if let subtitle {
                Text(subtitle)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .multilineTextAlignment(.center)
            }

            if let ctaTitle, let onCTA {
                Button(action: onCTA) {
                    Text(ctaTitle)
                        .font(AppTheme.FontStyle.control)
                        .foregroundStyle(AppTheme.primaryCtaText)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(AppTheme.primaryCtaBg)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .foregroundStyle(AppTheme.inputBorder)
        )
    }
}

struct ErrorRetryCard: View {
    let title: String
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 24))
                .foregroundStyle(DomainPalette.rose.solid)
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                        .fill(DomainPalette.rose.softBg)
                )

            VStack(spacing: 4) {
                Text(title)
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(AppTheme.textPrimary)
                Text(message)
                    .font(AppTheme.FontStyle.caption)
                    .foregroundStyle(AppTheme.textMuted)
                    .multilineTextAlignment(.center)
            }

            Button(action: onRetry) {
                Text("Retry")
                    .font(AppTheme.FontStyle.control)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                            .fill(AppTheme.primaryCtaBg)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .frame(maxWidth: 380)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .fill(AppTheme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.lg, style: .continuous)
                .stroke(DomainPalette.rose.border, lineWidth: 1)
        )
    }
}

struct ToastOverlay: View {
    @Environment(ToastCenter.self) private var toast

    var body: some View {
        if let current = toast.current {
            HStack(spacing: 10) {
                Image(systemName: current.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(current.isError ? Color.white : DomainPalette.emerald.dot)

                Text(current.text)
                    .font(AppTheme.FontStyle.control)
                    .foregroundStyle(.white)
                    .lineLimit(2)

                if let undoLabel = current.undoLabel {
                    Button {
                        toast.triggerUndo()
                    } label: {
                        Text(undoLabel)
                            .font(.system(size: 12, weight: .bold))
                            .underline()
                            .foregroundStyle(AppTheme.toastUndo)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .fill(current.isError ? AppTheme.toastErrorBg : AppTheme.toastBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                    .stroke(AppTheme.toastBorder, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .onTapGesture {
                toast.dismiss()
            }
        }
    }
}

// MARK: - Settings SheetModal with In-Modal Sub-View & Inline Confirmation (Section 5.4 & 5.5)

struct SettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettingsStore.self) private var settings
    @Environment(ToastCenter.self) private var toast
    @Environment(SpeechService.self) private var speech
    @Environment(DictionaryService.self) private var dictionary
    @Environment(VocabularyStore.self) private var vocab

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var progressRecords: [UnitProgressRecord] { modelContext.progressRecords }
    private var srsCards: [SRSCardRecord] { modelContext.srsCards }
    private var evalRecords: [AutoEvaluationRecord] { modelContext.evalRecords }
    private var progressCount: Int { progressRecords.count }
    private var srsCount: Int { srsCards.count }
    private var evalCount: Int { evalRecords.count }
    #else
    @Environment(\.modelContext) private var modelContext
    @Query private var progressRecords: [UnitProgressRecord]
    @Query private var srsCards: [SRSCardRecord]
    @Query private var evalRecords: [AutoEvaluationRecord]
    private var progressCount: Int { progressRecords.count }
    private var srsCount: Int { srsCards.count }
    private var evalCount: Int { evalRecords.count }
    #endif

    private enum ModalPage { case main, data }
    @State private var page: ModalPage = .main
    @State private var confirmingReset: Bool = false
    #if os(iOS)
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isExportingBackup: Bool = false
    @State private var isImportingBackup: Bool = false
    @State private var exportDocument: BackupJSONDocument = BackupJSONDocument()
    #endif

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            // Drag Handle
            Capsule()
                .fill(AppTheme.activeBorder)
                .frame(width: 40, height: 5)
                .padding(.top, 10)
                .padding(.bottom, 6)

            // Modal Header (supports In-Modal Sub-View with < Back)
            HStack(spacing: 10) {
                if page == .data {
                    IconActionButton(systemName: "chevron.left", label: "Back", size: 32) {
                        withAnimation(AppTheme.Motion.flip) {
                            confirmingReset = false
                            page = .main
                        }
                    }
                }

                if page == .main {
                    HStack(spacing: 10) {
                        AppBrandIconView(size: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Grammaire Active")
                                .font(AppTheme.FontStyle.cardTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                                .lineLimit(1)
                            Text("Le français, simplement.")
                                .font(AppTheme.FontStyle.micro.italic())
                                .foregroundStyle(AppTheme.textMuted)
                                .lineLimit(1)
                        }
                    }
                } else {
                    Text("Learning Data")
                        .font(AppTheme.FontStyle.cardTitle)
                        .foregroundStyle(AppTheme.textPrimary)
                }

                Spacer()

                IconActionButton(systemName: "xmark", label: "Close", size: 32) {
                    dismiss()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)

            // Body
            ResettableScrollView(trigger: page) {
                Group {
                    if page == .main {
                        mainSettingsContent(settings: $settings)
                            .transition(.opacity)
                    } else {
                        dataManagementSubView
                            .transition(.opacity)
                    }
                }
                .padding(18)
            }

            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)

            // Modal Footer
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(AppTheme.FontStyle.control)
                        .foregroundStyle(AppTheme.primaryCtaText)
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(AppTheme.primaryCtaBg)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(AppTheme.cardBg)
        }
        .background(AppTheme.cardBg)
        .preferredColorScheme(settings.theme.colorScheme)
        .edgeSwipeBack {
            if page == .data {
                withAnimation(AppTheme.Motion.flip) {
                    confirmingReset = false
                    page = .main
                }
            } else {
                dismiss()
            }
        }
        #if os(iOS)
        .fileExporter(
            isPresented: $isExportingBackup,
            document: exportDocument,
            contentType: .json,
            defaultFilename: AppBackupPayload.defaultFilename()
        ) { result in
            switch result {
            case .success:
                toast.show("Backup exported")
            case .failure(let error):
                toast.show("Export failed: \(error.localizedDescription)", isError: true)
            }
        }
        .fileImporter(
            isPresented: $isImportingBackup,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let didStart = url.startAccessingSecurityScopedResource()
                defer {
                    if didStart { url.stopAccessingSecurityScopedResource() }
                }
                do {
                    let data = try Data(contentsOf: url)
                    try restoreBackup(from: data)
                    toast.show("Backup restored")
                } catch {
                    toast.show("Invalid backup file", isError: true)
                }
            case .failure(let error):
                toast.show("Import failed: \(error.localizedDescription)", isError: true)
            }
        }
        #endif
    }

    private func mainSettingsContent(settings: Bindable<AppSettingsStore>) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            // Profile (Name & Avatar Photo)
            VStack(alignment: .leading, spacing: 8) {
                Text("PROFILE")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                HStack(spacing: 12) {
                    ProfileAvatarView(
                        imageData: settings.wrappedValue.avatarImageData,
                        initials: settings.wrappedValue.userInitials,
                        size: 56,
                        palette: .blue
                    )

                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Your name...", text: settings.userName)
                            .font(AppTheme.FontStyle.bodyMedium)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 10)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .fill(AppTheme.inputBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                    .stroke(AppTheme.inputBorder, lineWidth: 1)
                            )

                        HStack(spacing: 8) {
                            #if os(iOS)
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                HStack(spacing: 5) {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(settings.wrappedValue.avatarImageData == nil ? "Upload Photo" : "Change Photo")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                            }
                            .buttonStyle(SubtlePressPillButtonStyle(tone: .neutral))
                            .onChange(of: selectedPhotoItem) { _, newItem in
                                guard let newItem else { return }
                                let appSettings = settings.wrappedValue
                                Task {
                                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                                        await MainActor.run {
                                            appSettings.setAvatarImageData(data)
                                            toast.show("Photo updated")
                                        }
                                    }
                                    await MainActor.run {
                                        selectedPhotoItem = nil
                                    }
                                }
                            }
                            #elseif os(macOS)
                            Button {
                                pickMacAvatarPhoto(settings: settings.wrappedValue)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(settings.wrappedValue.avatarImageData == nil ? "Upload Photo" : "Change Photo")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                            }
                            .buttonStyle(SubtlePressPillButtonStyle(tone: .neutral))
                            #endif

                            if settings.wrappedValue.avatarImageData != nil {
                                Button {
                                    withAnimation(AppTheme.Motion.quick) {
                                        settings.wrappedValue.removeAvatar()
                                    }
                                } label: {
                                    Text("Remove")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .buttonStyle(SubtlePressPillButtonStyle(tone: .danger))
                            }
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
            }

            // Theme Selector
            VStack(alignment: .leading, spacing: 8) {
                Text("APPEARANCE")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)
                SegmentedPillControl(
                    selection: settings.theme,
                    options: ThemePreference.allCases.map {
                        SegmentedPillOption(value: $0, title: $0.label)
                    }
                )
            }

            // Speech Voice & Speed (FR)
            VStack(alignment: .leading, spacing: 10) {
                Text("SPEECH (FR)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                // Speech Engine Mode (Gemini / Cache+Apple / Apple) — protects Gemini quota
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Speech Engine")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Spacer()
                        if settings.wrappedValue.speechEngine == .gemini {
                            let hasKey = speech.resolvedGeminiAPIKey() != nil
                            Text(hasKey ? "3.8 TTS" : "NO KEY")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(hasKey ? DomainPalette.emerald.text : DomainPalette.amber.text)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(hasKey ? DomainPalette.emerald.softBg : DomainPalette.amber.softBg))
                        }
                    }

                    SegmentedPillControl(
                        selection: settings.speechEngine,
                        options: SpeechEngineMode.allCases.map {
                            SegmentedPillOption(value: $0, title: $0.label)
                        }
                    )

                    Text(settings.wrappedValue.speechEngine.descriptionText)
                        .font(AppTheme.FontStyle.caption)
                        .foregroundStyle(AppTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)

                    if let notice = speech.lastStatusNotice, settings.wrappedValue.speechEngine == .gemini {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(DomainPalette.amber.solid)
                            Text(notice)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DomainPalette.amber.text)
                                .lineLimit(2)
                            Spacer(minLength: 4)
                            if speech.isQuotaCooldownActive {
                                Button("Retry") {
                                    speech.resetQuotaCooldown()
                                }
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppTheme.accent)
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(DomainPalette.amber.softBg)
                        )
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

                // Gemini Voice Picker + Offline Cache Stats (when engine != .apple)
                if settings.wrappedValue.speechEngine != .apple {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Gemini Voice")
                                    .font(AppTheme.FontStyle.sectionTitle)
                                    .foregroundStyle(AppTheme.textPrimary)
                                Text(selectedGeminiVoiceSummary(name: settings.wrappedValue.geminiVoiceName))
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(AppTheme.textMuted)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Picker("Gemini Voice", selection: settings.geminiVoiceName) {
                                ForEach(GeminiVoicePreset.curatedFrench) { preset in
                                    Text(preset.displayLabel).tag(preset.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .tint(AppTheme.accent)
                        }

                        if speech.cachedClipCount > 0 {
                            Rectangle()
                                .fill(AppTheme.divider)
                                .frame(height: 1)

                            HStack(spacing: 8) {
                                Image(systemName: "internaldrive")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(DomainPalette.emerald.solid)
                                Text("Offline cache: \(speech.cachedClipCount) clips (\(speech.formattedCacheSize))")
                                    .font(AppTheme.FontStyle.caption)
                                    .foregroundStyle(AppTheme.textMuted)
                                    .monospacedDigit()
                                Spacer()
                                Button("Clear") {
                                    speech.clearTTSCache()
                                    toast.show("Cleared TTS cache")
                                }
                                .buttonStyle(SubtlePressPillButtonStyle(tone: .danger))
                                .font(.system(size: 11, weight: .semibold))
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
                }

                // Apple Voice Picker (Primary when .apple, Fallback otherwise)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(settings.wrappedValue.speechEngine == .apple ? "Apple Voice" : "Apple Fallback Voice")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text(selectedVoiceSummary(id: settings.wrappedValue.preferredVoiceId))
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .lineLimit(1)
                    }

                    Spacer()

                    Picker("Voice", selection: settings.preferredVoiceId) {
                        Text("Auto (Best fr-FR)").tag("")
                        ForEach(speech.availableFrenchVoices) { voice in
                            Text(voice.displayLabel).tag(voice.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(AppTheme.accent)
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

                // Speed Selector (applies to CD audio, Gemini WAV & Apple TTS)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Speed")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Spacer()
                        Text("CD & TTS · \(settings.wrappedValue.speechSpeed.label)")
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .monospacedDigit()
                    }

                    SegmentedPillControl(
                        selection: settings.speechSpeed,
                        options: SpeechSpeedPreset.allCases.map {
                            SegmentedPillOption(value: $0, title: $0.label)
                        }
                    )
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

                OutlineButton(
                    title: speech.isFetchingGeminiTTS ? "Synthesizing..." : "Test Voice",
                    icon: speech.isFetchingGeminiTTS ? "waveform" : "speaker.wave.2",
                    compact: true,
                    fullWidth: true
                ) {
                    speech.speakFrench("Bonjour ! Le français, simplement.", slow: false)
                }
            }

            // Floating Quick Dictionary (Hybrid Offline + Gemini AI)
            VStack(alignment: .leading, spacing: 8) {
                Text("TRANSLATION (OFFLINE + GEMINI)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Floating Button (Fr·Vi)")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("Drag anywhere for quick lookup")
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                    }
                    Spacer()
                    Toggle("", isOn: settings.showFloatingDictionary)
                        .labelsHidden()
                        .tint(AppTheme.accent)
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

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Gemini API Key")
                            .font(AppTheme.FontStyle.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(AppTheme.textBody)
                        Spacer()
                        if !settings.wrappedValue.geminiApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("SAVED")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(DomainPalette.emerald.text)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(DomainPalette.emerald.softBg))
                        }
                    }

                    SecureField("Paste GEMINI_API_KEY...", text: settings.geminiApiKey)
                        .font(AppTheme.FontStyle.body)
                        .textFieldStyle(.plain)
                        .onChange(of: settings.wrappedValue.geminiApiKey) { _, _ in
                            speech.resetQuotaCooldown()
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(AppTheme.inputBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .stroke(AppTheme.inputBorder, lineWidth: 1)
                        )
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
            }

            // In-Modal Drill-Down to Data Sub-view
            VStack(alignment: .leading, spacing: 8) {
                Text("DATA")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                Button {
                    withAnimation(AppTheme.Motion.flip) {
                        page = .data
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Progress & SRS")
                                .font(AppTheme.FontStyle.sectionTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text("\(progressCount) units · \(srsCount) SRS · \(evalCount) eval")
                                .font(AppTheme.FontStyle.caption)
                                .foregroundStyle(AppTheme.textMuted)
                                .monospacedDigit()
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(AppTheme.textSubtle)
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
                }
                .buttonStyle(.plain)
            }
        }
    }

    #if os(macOS)
    private func pickMacAvatarPhoto(settings: AppSettingsStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            settings.setAvatarImageData(data)
            toast.show("Photo updated")
        }
    }
    #endif

    private func selectedVoiceSummary(id: String) -> String {
        if id.isEmpty {
            if let best = speech.availableFrenchVoices.first {
                return "Auto · \(best.displayLabel)"
            }
            return "Auto (fr-FR)"
        }
        return speech.availableFrenchVoices.first(where: { $0.id == id })?.displayLabel ?? "Custom voice"
    }

    private func selectedGeminiVoiceSummary(name: String) -> String {
        if let preset = GeminiVoicePreset.curatedFrench.first(where: { $0.id == name }) {
            return preset.displayLabel
        }
        return name.isEmpty ? "Kore (Female · Clear)" : name
    }

    private var dataManagementSubView: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                miniStatTile(label: "UNITS", value: "\(progressCount)")
                miniStatTile(label: "VOCAB", value: "\(vocab.words.count)")
                miniStatTile(label: "SRS", value: "\(srsCount)")
                miniStatTile(label: "CEFR", value: "\(evalCount)")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("BACKUP (.JSON)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                HStack(spacing: 8) {
                    OutlineButton(title: "Export", icon: "square.and.arrow.up", compact: true, fullWidth: true) {
                        triggerExportBackup()
                    }
                    OutlineButton(title: "Import", icon: "square.and.arrow.down", compact: true, fullWidth: true) {
                        triggerImportBackup()
                    }
                }

                Text("Includes progress, Vocab notebook, Grammar SRS, CEFR, profile & AI dictionary cache.")
                    .font(AppTheme.FontStyle.micro)
                    .foregroundStyle(AppTheme.textSubtle)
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

            VStack(alignment: .leading, spacing: 10) {
                Text("RESET PROGRESS")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(DomainPalette.rose.text)

                if confirmingReset {
                    // Inline Confirmation (Section 5.5 — never window.confirm / alert)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Delete all XP, exercise progress, and SRS cards?")
                            .font(AppTheme.FontStyle.bodyMedium)
                            .foregroundStyle(AppTheme.textPrimary)

                        HStack(spacing: 8) {
                            OutlineButton(title: "Cancel", compact: true, fullWidth: true) {
                                withAnimation(AppTheme.Motion.quick) {
                                    confirmingReset = false
                                }
                            }

                            Button {
                                performReset()
                            } label: {
                                Text("Confirm")
                                    .font(AppTheme.FontStyle.control)
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(
                                        RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                            .fill(AppTheme.danger)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .fill(DomainPalette.rose.softBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                            .stroke(DomainPalette.rose.border, lineWidth: 1)
                    )
                } else {
                    Button {
                        withAnimation(AppTheme.Motion.flip) {
                            confirmingReset = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Reset Learning Data")
                                .font(AppTheme.FontStyle.control)
                        }
                        .foregroundStyle(AppTheme.danger)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .fill(DomainPalette.rose.softBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.Radius.sm, style: .continuous)
                                .stroke(DomainPalette.rose.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func miniStatTile(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(AppTheme.textMuted)
            Text(value)
                .font(.system(size: 20, weight: .heavy).monospacedDigit())
                .foregroundStyle(AppTheme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .fill(AppTheme.nestedBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.md, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 1)
        )
    }

    private func buildBackupData() throws -> Data {
        let profile = AppBackupPayload.ProfileSnapshot(
            userName: settings.userName,
            avatarBase64: settings.avatarImageData?.base64EncodedString(),
            themeRaw: settings.theme.rawValue,
            speechSpeed: settings.speechSpeed.rawValue,
            preferredVoiceId: settings.preferredVoiceId,
            showFloatingDictionary: settings.showFloatingDictionary,
            speechEngineRaw: settings.speechEngine.rawValue,
            geminiVoiceName: settings.geminiVoiceName
        )

        let progressSnaps = progressRecords.map {
            AppBackupPayload.UnitProgressSnapshot(
                unitId: $0.unitId,
                levelId: $0.levelId,
                theoryCompleted: $0.theoryCompleted,
                completedExerciseIds: $0.completedExerciseIds,
                totalExercises: $0.totalExercises,
                bestAccuracy: $0.bestAccuracy,
                xpEarned: $0.xpEarned,
                lastStudiedAt: $0.lastStudiedAt
            )
        }

        let srsSnaps = srsCards.map {
            AppBackupPayload.SRSCardSnapshot(
                itemId: $0.itemId,
                levelId: $0.levelId,
                unitId: $0.unitId,
                exerciseId: $0.exerciseId,
                grammarTag: $0.grammarTag,
                promptFr: $0.promptFr,
                expectedAnswer: $0.expectedAnswer,
                explanationVi: $0.explanationVi,
                easeFactor: $0.easeFactor,
                intervalDays: $0.intervalDays,
                repetitions: $0.repetitions,
                lapses: $0.lapses,
                nextReviewDate: $0.nextReviewDate,
                lastReviewedAt: $0.lastReviewedAt
            )
        }

        let evalSnaps = evalRecords.map {
            AppBackupPayload.AutoEvalSnapshot(
                criterionId: $0.criterionId,
                levelId: $0.levelId,
                levelRaw: $0.levelRaw,
                updatedAt: $0.updatedAt
            )
        }

        let payload = AppBackupPayload(
            schemaVersion: 2,
            exportedAt: Date(),
            profile: profile,
            progressRecords: progressSnaps,
            srsCards: srsSnaps,
            evalRecords: evalSnaps,
            cachedDictionary: dictionary.cachedAIEntries,
            savedVocab: vocab.words
        )
        return try AppBackupPayload.encode(payload)
    }

    private func restoreBackup(from data: Data) throws {
        let payload = try AppBackupPayload.decode(from: data)

        // 1. Profile & Preferences
        settings.userName = payload.profile.userName
        if let b64 = payload.profile.avatarBase64, let imgData = Data(base64Encoded: b64) {
            settings.setAvatarImageData(imgData)
        } else {
            settings.removeAvatar()
        }
        if let theme = ThemePreference(rawValue: payload.profile.themeRaw) {
            settings.theme = theme
        }
        if let speed = SpeechSpeedPreset(rawValue: payload.profile.speechSpeed) {
            settings.speechSpeed = speed
        }
        settings.preferredVoiceId = payload.profile.preferredVoiceId
        settings.showFloatingDictionary = payload.profile.showFloatingDictionary
        if let rawEngine = payload.profile.speechEngineRaw,
           let mode = SpeechEngineMode(rawValue: rawEngine) {
            settings.speechEngine = mode
        }
        if let gVoice = payload.profile.geminiVoiceName, !gVoice.isEmpty {
            settings.geminiVoiceName = gVoice
        }

        // 2. Learning Records
        #if MAC_PREVIEW
        modelContext.resetAll()
        #else
        for r in progressRecords { modelContext.delete(r) }
        for c in srsCards { modelContext.delete(c) }
        for e in evalRecords { modelContext.delete(e) }
        #endif

        for snap in payload.progressRecords {
            let rec = UnitProgressRecord(
                unitId: snap.unitId,
                levelId: snap.levelId,
                theoryCompleted: snap.theoryCompleted,
                completedExerciseIds: snap.completedExerciseIds,
                totalExercises: snap.totalExercises,
                bestAccuracy: snap.bestAccuracy,
                xpEarned: snap.xpEarned,
                lastStudiedAt: snap.lastStudiedAt
            )
            modelContext.insert(rec)
        }

        for snap in payload.srsCards {
            let card = SRSCardRecord(
                itemId: snap.itemId,
                levelId: snap.levelId,
                unitId: snap.unitId,
                exerciseId: snap.exerciseId,
                grammarTag: snap.grammarTag,
                promptFr: snap.promptFr,
                expectedAnswer: snap.expectedAnswer,
                explanationVi: snap.explanationVi,
                nextReviewDate: snap.nextReviewDate
            )
            card.easeFactor = snap.easeFactor
            card.intervalDays = snap.intervalDays
            card.repetitions = snap.repetitions
            card.lapses = snap.lapses
            card.lastReviewedAt = snap.lastReviewedAt
            modelContext.insert(card)
        }

        for snap in payload.evalRecords {
            let eval = AutoEvaluationRecord(
                criterionId: snap.criterionId,
                levelId: snap.levelId,
                level: SelfEvaluationLevel(rawValue: snap.levelRaw) ?? .pasEncore,
                updatedAt: snap.updatedAt
            )
            modelContext.insert(eval)
        }
        try? modelContext.save()

        // 3. Cached Gemini AI Dictionary & Personal Vocabulary Notebook
        dictionary.replaceCachedAIEntries(payload.cachedDictionary)
        if let savedVocab = payload.savedVocab {
            vocab.replaceAll(savedVocab)
        } else {
            vocab.seedFromExistingHistoryIfNeeded(
                cachedAIEntries: payload.cachedDictionary,
                legacyDictionarySRSCards: srsCards
            )
        }
    }

    private func triggerExportBackup() {
        do {
            let data = try buildBackupData()
            #if os(iOS)
            exportDocument = BackupJSONDocument(data: data)
            isExportingBackup = true
            #elseif os(macOS)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = AppBackupPayload.defaultFilename()
            if panel.runModal() == .OK, let url = panel.url {
                try data.write(to: url, options: .atomic)
                toast.show("Backup exported")
            }
            #endif
        } catch {
            toast.show("Export failed", isError: true)
        }
    }

    private func triggerImportBackup() {
        #if os(iOS)
        isImportingBackup = true
        #elseif os(macOS)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try restoreBackup(from: data)
                toast.show("Backup restored")
            } catch {
                toast.show("Invalid backup file", isError: true)
            }
        }
        #endif
    }

    private func performReset() {
        let vocabSnapshot = vocab.words
        vocab.resetAll()

        #if MAC_PREVIEW
        let backup = modelContext.captureBackup()
        modelContext.resetAll()
        confirmingReset = false
        dismiss()
        toast.show("Data reset", undoLabel: "Undo") {
            modelContext.restoreBackup(backup)
            vocab.replaceAll(vocabSnapshot)
        }
        #else
        for r in progressRecords { modelContext.delete(r) }
        for c in srsCards { modelContext.delete(c) }
        for e in evalRecords { modelContext.delete(e) }
        try? modelContext.save()
        confirmingReset = false
        dismiss()
        toast.show("Data reset")
        #endif
    }
}
