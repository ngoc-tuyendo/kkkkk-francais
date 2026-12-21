import SwiftUI
#if !MAC_PREVIEW
import SwiftData
#endif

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
        .accessibilityLabel("Tiến độ")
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
        .accessibilityLabel(subtitle ?? "Điểm số")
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
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items) { item in
                    let isSelected = selection == item.value
                    Button {
                        withAnimation(AppTheme.Motion.quick) {
                            selection = item.value
                        }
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
                }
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
                .accessibilityLabel(isOpen ? "Thu gọn" : "Mở rộng")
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
                .accessibilityLabel("Xóa tìm kiếm")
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
        .background(AppTheme.barBg)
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
                .accessibilityLabel("Quay lại")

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
    @Binding var selectedTab: AppTab
    let dueCount: Int
    let onOpenSettings: () -> Void

    var body: some View {
        GeometryReader { geo in
            let isDesktop = geo.size.width >= 580
            VStack(spacing: 0) {
                Rectangle()
                    .fill(AppTheme.border)
                    .frame(height: 1)

                if isDesktop {
                    desktopDock
                } else {
                    mobileBar
                }
            }
            .background(AppTheme.barBg)
        }
        .frame(height: 54)
    }

    private var mobileBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isActive = selectedTab == tab
                Button {
                    withAnimation(AppTheme.Motion.quick) {
                        selectedTab = tab
                    }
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
            .accessibilityLabel("Cài đặt")
            .help("Cài đặt")
        }
        .padding(.horizontal, 6)
    }

    private var desktopDock: some View {
        HStack(spacing: 8) {
            ForEach(AppTab.allCases) { tab in
                let isActive = selectedTab == tab
                Button {
                    withAnimation(AppTheme.Motion.quick) {
                        selectedTab = tab
                    }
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
                    Text("Cài đặt")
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
                Text("Thử lại")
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

    #if MAC_PREVIEW
    @Environment(LocalProgressStore.self) private var modelContext
    private var progressCount: Int { modelContext.progressRecords.count }
    private var srsCount: Int { modelContext.srsCards.count }
    private var evalCount: Int { modelContext.evalRecords.count }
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
                    IconActionButton(systemName: "chevron.left", label: "Quay lại", size: 32) {
                        withAnimation(AppTheme.Motion.flip) {
                            confirmingReset = false
                            page = .main
                        }
                    }
                }

                Text(page == .main ? "Cài đặt" : "Dữ liệu học tập")
                    .font(AppTheme.FontStyle.cardTitle)
                    .foregroundStyle(AppTheme.textPrimary)

                Spacer()

                IconActionButton(systemName: "xmark", label: "Đóng", size: 32) {
                    dismiss()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            Rectangle()
                .fill(AppTheme.divider)
                .frame(height: 1)

            // Body
            ScrollView {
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
                    Text("Xong")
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
    }

    private func mainSettingsContent(settings: Bindable<AppSettingsStore>) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            // Theme Selector
            VStack(alignment: .leading, spacing: 8) {
                Text("GIAO DIỆN")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)
                SegmentedPillControl(
                    selection: settings.theme,
                    options: ThemePreference.allCases.map {
                        SegmentedPillOption(value: $0, title: $0.label)
                    }
                )
            }

            // Speech Rate
            VStack(alignment: .leading, spacing: 8) {
                Text("PHÁT ÂM (FR-FR)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tốc độ đọc chậm mặc định")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text(settings.wrappedValue.slowSpeechDefault ? "0.75x · Dễ nghe từng âm tiết" : "1.0x · Tốc độ tự nhiên")
                            .font(AppTheme.FontStyle.caption)
                            .foregroundStyle(AppTheme.textMuted)
                            .monospacedDigit()
                    }
                    Spacer()
                    Toggle("", isOn: settings.slowSpeechDefault)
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

                OutlineButton(title: "Nghe thử giọng Pháp", icon: "speaker.wave.2", compact: true, fullWidth: true) {
                    speech.speakFrench("Bonjour ! Bienvenue dans Grammaire Active.", slow: settings.wrappedValue.slowSpeechDefault)
                }
            }

            // Floating Quick Dictionary (Hybrid Offline + Gemini AI)
            VStack(alignment: .leading, spacing: 8) {
                Text("TỪ ĐIỂN NHANH (OFFLINE + GEMINI AI)")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nút từ điển nổi (Fr·Vi)")
                            .font(AppTheme.FontStyle.sectionTitle)
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("Kéo thả tự do mọi màn hình để tra từ nhanh")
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
                        Text("Gemini API Key (dịch câu & ngữ cảnh)")
                            .font(AppTheme.FontStyle.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(AppTheme.textBody)
                        Spacer()
                        if !settings.wrappedValue.geminiApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("ĐÃ LƯU")
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(DomainPalette.emerald.text)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(DomainPalette.emerald.softBg))
                        }
                    }

                    SecureField("Dán GEMINI_API_KEY cho iPhone...", text: settings.geminiApiKey)
                        .font(AppTheme.FontStyle.body)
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
                Text("DỮ LIỆU")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(AppTheme.textMuted)

                Button {
                    withAnimation(AppTheme.Motion.flip) {
                        page = .data
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tiến độ & Thẻ SRS")
                                .font(AppTheme.FontStyle.sectionTitle)
                                .foregroundStyle(AppTheme.textPrimary)
                            Text("\(progressCount) bài học · \(srsCount) thẻ SRS · \(evalCount) đánh giá")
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

    private var dataManagementSubView: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                miniStatTile(label: "UNITÉS", value: "\(progressCount)")
                miniStatTile(label: "THẺ SRS", value: "\(srsCount)")
                miniStatTile(label: "CEFR", value: "\(evalCount)")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("ĐẶT LẠI TIẾN ĐỘ")
                    .font(AppTheme.FontStyle.microHeader)
                    .foregroundStyle(DomainPalette.rose.text)

                if confirmingReset {
                    // Inline Confirmation (Section 5.5 — never window.confirm / alert)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Xóa toàn bộ XP, tiến độ bài tập và thẻ SRS?")
                            .font(AppTheme.FontStyle.bodyMedium)
                            .foregroundStyle(AppTheme.textPrimary)

                        HStack(spacing: 8) {
                            OutlineButton(title: "Hủy", compact: true, fullWidth: true) {
                                withAnimation(AppTheme.Motion.quick) {
                                    confirmingReset = false
                                }
                            }

                            Button {
                                performReset()
                            } label: {
                                Text("Xác nhận")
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
                            Text("Xóa dữ liệu học tập")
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

    private func performReset() {
        #if MAC_PREVIEW
        let backup = modelContext.captureBackup()
        modelContext.resetAll()
        confirmingReset = false
        dismiss()
        toast.show("Đã đặt lại dữ liệu", undoLabel: "Hoàn tác") {
            modelContext.restoreBackup(backup)
        }
        #else
        for r in progressRecords { modelContext.delete(r) }
        for c in srsCards { modelContext.delete(c) }
        for e in evalRecords { modelContext.delete(e) }
        try? modelContext.save()
        confirmingReset = false
        dismiss()
        toast.show("Đã đặt lại dữ liệu")
        #endif
    }
}
