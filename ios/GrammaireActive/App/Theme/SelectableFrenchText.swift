import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Native selectable text component supporting:
/// - Double-tap / double-click any word -> selects word & shows "Speak" option
/// - Drag-highlight any multi-word phrase -> shows "Speak" & "0.75x" options
/// - Optional single-tap callback (fired only when user performs a clean tap with no selection)
struct SelectableFrenchText: View {
    let text: String
    var fontSize: CGFloat = 13.5
    var weight: Font.Weight = .regular
    var italic: Bool = false
    var color: Color = AppTheme.textPrimary
    var alignment: TextAlignment = .leading
    var onSingleTap: (() -> Void)? = nil

    @Environment(SpeechService.self) private var speech
    @Environment(AppSettingsStore.self) private var settings
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        #if os(iOS)
        IOSSelectableFrenchTextView(
            text: text,
            fontSize: fontSize,
            weight: weight,
            italic: italic,
            color: color,
            alignment: alignment,
            colorScheme: colorScheme,
            onSpeak: { selected, slow in
                speech.speakFrench(selected, slow: slow)
            },
            defaultSlow: settings.slowSpeechDefault,
            onSingleTap: onSingleTap
        )
        #elseif os(macOS)
        MacSelectableFrenchTextView(
            text: text,
            fontSize: fontSize,
            weight: weight,
            italic: italic,
            color: color,
            alignment: alignment,
            colorScheme: colorScheme,
            onSpeak: { selected, slow in
                speech.speakFrench(selected, slow: slow)
            },
            defaultSlow: settings.slowSpeechDefault,
            onSingleTap: onSingleTap
        )
        #else
        Text(text)
            .font(.system(size: fontSize, weight: weight))
            .foregroundStyle(color)
            .multilineTextAlignment(alignment)
            .textSelection(.enabled)
        #endif
    }
}

// MARK: - iOS Implementation (UITextView + Native Floating Edit Menu "Speak" & "Slow")

#if os(iOS)
private struct IOSSelectableFrenchTextView: UIViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let weight: Font.Weight
    let italic: Bool
    let color: Color
    let alignment: TextAlignment
    let colorScheme: ColorScheme
    let onSpeak: (String, Bool) -> Void
    let defaultSlow: Bool
    let onSingleTap: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.textContainer.lineBreakMode = .byWordWrapping
        tv.dataDetectorTypes = []
        tv.delegate = context.coordinator
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.setContentHuggingPriority(.required, for: .vertical)

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.cancelsTouchesInView = false
        singleTap.delegate = context.coordinator
        tv.addGestureRecognizer(singleTap)

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        singleTap.require(toFail: doubleTap)
        tv.addGestureRecognizer(doubleTap)

        tv.text = text
        applyStyling(to: tv)
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        if uiView.text != text {
            uiView.selectedRange = NSRange(location: 0, length: 0)
            uiView.text = text
        }
        applyStyling(to: uiView)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        if let proposedWidth = proposal.width {
            if proposedWidth <= 0 {
                return CGSize(width: 1, height: ceil(fontSize + 4))
            }
            if proposedWidth.isFinite {
                let fitted = uiView.sizeThatFits(CGSize(width: proposedWidth, height: .greatestFiniteMagnitude))
                return CGSize(width: proposedWidth, height: ceil(max(fitted.height, fontSize + 4)))
            }
        }
        let unconstrained = uiView.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        return CGSize(
            width: ceil(max(16, unconstrained.width + 2)),
            height: ceil(max(unconstrained.height, fontSize + 4))
        )
    }

    private func applyStyling(to tv: UITextView) {
        tv.text = text
        tv.font = resolvedUIFont()
        tv.textColor = UIColor(color)
        tv.textAlignment = resolvedNSTextAlignment()
        tv.tintColor = UIColor(AppTheme.accent)
    }

    private func resolvedUIFont() -> UIFont {
        let uiWeight: UIFont.Weight = {
            switch weight {
            case .ultraLight: return .ultraLight
            case .thin: return .thin
            case .light: return .light
            case .regular: return .regular
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            case .heavy: return .heavy
            case .black: return .black
            default: return .regular
            }
        }()
        let base = UIFont.systemFont(ofSize: fontSize, weight: uiWeight)
        if italic, let desc = base.fontDescriptor.withSymbolicTraits(.traitItalic) {
            return UIFont(descriptor: desc, size: fontSize)
        }
        return base
    }

    private func resolvedNSTextAlignment() -> NSTextAlignment {
        switch alignment {
        case .leading: return .left
        case .center: return .center
        case .trailing: return .right
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: IOSSelectableFrenchTextView

        init(parent: IOSSelectableFrenchTextView) {
            self.parent = parent
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            guard let tv = recognizer.view as? UITextView else { return }
            if tv.selectedRange.length > 0 {
                tv.selectedRange = NSRange(location: 0, length: 0)
                return
            }
            parent.onSingleTap?()
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let tv = recognizer.view as? UITextView else { return }
            let point = recognizer.location(in: tv)
            guard let pos = tv.closestPosition(to: point),
                  let wordRange = tv.tokenizer.rangeEnclosingPosition(
                      pos,
                      with: .word,
                      inDirection: UITextDirection.layout(.left)
                  ) ?? tv.tokenizer.rangeEnclosingPosition(
                      pos,
                      with: .word,
                      inDirection: UITextDirection.layout(.right)
                  ) else { return }

            tv.becomeFirstResponder()
            tv.selectedTextRange = wordRange
        }

        func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            guard range.length > 0,
                  let full = textView.text as NSString?,
                  range.location + range.length <= full.length else {
                return UIMenu(children: suggestedActions)
            }
            let selected = full.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !selected.isEmpty else { return UIMenu(children: suggestedActions) }

            let speakAction = UIAction(
                title: "Speak",
                image: UIImage(systemName: "speaker.wave.2.fill")
            ) { [weak self] _ in
                guard let self else { return }
                self.parent.onSpeak(selected, self.parent.defaultSlow)
            }

            let slowAction = UIAction(
                title: "0.75×",
                image: UIImage(systemName: "tortoise.fill")
            ) { [weak self] _ in
                self?.parent.onSpeak(selected, true)
            }

            return UIMenu(children: [speakAction, slowAction] + suggestedActions)
        }
    }
}
#endif

// MARK: - macOS Implementation (NSTextView + Anchored Floating "Speak" Popover + Context Menu)

#if os(macOS)
private struct MacSelectableFrenchTextView: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let weight: Font.Weight
    let italic: Bool
    let color: Color
    let alignment: TextAlignment
    let colorScheme: ColorScheme
    let onSpeak: (String, Bool) -> Void
    let defaultSlow: Bool
    let onSingleTap: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> SpeakSelectableNSTextView {
        let tv = SpeakSelectableNSTextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.isRichText = false
        tv.importsGraphics = false
        tv.usesFindBar = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.lineBreakMode = .byWordWrapping
        tv.textContainer?.widthTracksTextView = false
        tv.textContainer?.heightTracksTextView = false
        tv.isHorizontallyResizable = false
        tv.isVerticallyResizable = false
        tv.delegate = context.coordinator
        tv.coordinatorRef = context.coordinator
        tv.string = text
        applyStyling(to: tv)
        return tv
    }

    func updateNSView(_ nsView: SpeakSelectableNSTextView, context: Context) {
        context.coordinator.parent = self
        nsView.coordinatorRef = context.coordinator
        if nsView.string != text {
            context.coordinator.cancelPendingSingleTap()
            context.coordinator.dismissPopover()
            nsView.string = text
            nsView.setSelectedRange(NSRange(location: 0, length: 0))
        }
        applyStyling(to: nsView)
        if nsView.bounds.width > 1, let tc = nsView.textContainer {
            tc.containerSize = NSSize(width: nsView.bounds.width, height: .greatestFiniteMagnitude)
            nsView.layoutManager?.ensureLayout(for: tc)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SpeakSelectableNSTextView, context: Context) -> CGSize? {
        guard let container = nsView.textContainer, let layoutManager = nsView.layoutManager else {
            return CGSize(width: proposal.width ?? 100, height: ceil(fontSize + 6))
        }

        // Preserve live container size so SwiftUI layout probes never corrupt actual text wrapping
        let liveWidth = nsView.bounds.width > 1 ? nsView.bounds.width : container.containerSize.width
        defer {
            if liveWidth > 1 {
                container.containerSize = NSSize(width: liveWidth, height: .greatestFiniteMagnitude)
                layoutManager.ensureLayout(for: container)
            }
        }

        if let proposedWidth = proposal.width {
            if proposedWidth <= 0 {
                return CGSize(width: 1, height: ceil(fontSize + 4))
            }
            if proposedWidth.isFinite {
                container.containerSize = NSSize(width: proposedWidth, height: .greatestFiniteMagnitude)
                layoutManager.ensureLayout(for: container)
                let used = layoutManager.usedRect(for: container)
                return CGSize(width: proposedWidth, height: ceil(max(used.height + 2, fontSize + 4)))
            }
        }

        // Ideal / unconstrained width probe (e.g. inside HStack)
        container.containerSize = NSSize(width: CGFloat(10_000), height: CGFloat.greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container)
        return CGSize(
            width: ceil(max(16, used.width + 2)),
            height: ceil(max(used.height + 2, fontSize + 4))
        )
    }

    private func applyStyling(to tv: NSTextView) {
        let font = resolvedNSFont()
        let nsColor = NSColor(color)
        let paragraph = NSMutableParagraphStyle()
        switch alignment {
        case .leading: paragraph.alignment = .left
        case .center: paragraph.alignment = .center
        case .trailing: paragraph.alignment = .right
        }
        paragraph.lineBreakMode = .byWordWrapping

        tv.font = font
        tv.textColor = nsColor
        tv.alignment = paragraph.alignment

        let fullRange = NSRange(location: 0, length: (tv.string as NSString).length)
        if fullRange.length > 0, let storage = tv.textStorage {
            storage.beginEditing()
            storage.setAttributes([
                .font: font,
                .foregroundColor: nsColor,
                .paragraphStyle: paragraph
            ], range: fullRange)
            storage.endEditing()
        }
    }

    private func resolvedNSFont() -> NSFont {
        let nsWeight: NSFont.Weight = {
            switch weight {
            case .ultraLight: return .ultraLight
            case .thin: return .thin
            case .light: return .light
            case .regular: return .regular
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            case .heavy: return .heavy
            case .black: return .black
            default: return .regular
            }
        }()
        let base = NSFont.systemFont(ofSize: fontSize, weight: nsWeight)
        if italic {
            return NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        }
        return base
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MacSelectableFrenchTextView
        private var popover: NSPopover?
        private var pendingShowTask: Task<Void, Never>?
        private var pendingSingleTapTask: Task<Void, Never>?
        private var lastMouseDownPoint: NSPoint = .zero
        private var lastMouseDownClickCount: Int = 0
        private var hadSelectionOnMouseDown: Bool = false

        init(parent: MacSelectableFrenchTextView) {
            self.parent = parent
        }

        func handleMouseDown(event: NSEvent, in textView: NSTextView) {
            pendingSingleTapTask?.cancel()
            pendingSingleTapTask = nil
            lastMouseDownPoint = event.locationInWindow
            lastMouseDownClickCount = event.clickCount
            hadSelectionOnMouseDown = textView.selectedRange().length > 0
            if event.clickCount == 1 {
                dismissPopover()
            }
        }

        func handleMouseUp(event: NSEvent, in textView: NSTextView) {
            let range = textView.selectedRange()
            let dx = abs(event.locationInWindow.x - lastMouseDownPoint.x)
            let dy = abs(event.locationInWindow.y - lastMouseDownPoint.y)

            if range.length > 0 {
                pendingSingleTapTask?.cancel()
                pendingSingleTapTask = nil
                scheduleSpeakPopover(for: range, in: textView, delayMs: 40)
            } else {
                dismissPopover()
                if lastMouseDownClickCount == 1 && !hadSelectionOnMouseDown && dx < 5 && dy < 5,
                   parent.onSingleTap != nil {
                    pendingSingleTapTask?.cancel()
                    pendingSingleTapTask = Task { @MainActor [weak self, weak textView] in
                        try? await Task.sleep(for: .milliseconds(220))
                        guard let self, let tv = textView, !Task.isCancelled else { return }
                        guard tv.selectedRange().length == 0 else { return }
                        self.parent.onSingleTap?()
                    }
                }
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let range = tv.selectedRange()
            if range.length == 0 {
                dismissPopover()
                return
            }
            // Wait until mouse button is released so popover doesn't flicker mid-drag
            if NSEvent.pressedMouseButtons == 0 {
                scheduleSpeakPopover(for: range, in: tv, delayMs: 70)
            }
        }

        func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
            let range = view.selectedRange()
            guard range.length > 0,
                  let selected = extractText(range: range, from: view) else {
                return menu
            }

            let speakItem = NSMenuItem(
                title: "Speak French",
                action: #selector(contextSpeakNormal(_:)),
                keyEquivalent: ""
            )
            speakItem.target = self
            speakItem.representedObject = selected

            let slowItem = NSMenuItem(
                title: "Speak Slowly (0.75×)",
                action: #selector(contextSpeakSlow(_:)),
                keyEquivalent: ""
            )
            slowItem.target = self
            slowItem.representedObject = selected

            menu.insertItem(NSMenuItem.separator(), at: 0)
            menu.insertItem(slowItem, at: 0)
            menu.insertItem(speakItem, at: 0)
            return menu
        }

        @objc private func contextSpeakNormal(_ sender: NSMenuItem) {
            guard let text = sender.representedObject as? String else { return }
            parent.onSpeak(text, parent.defaultSlow)
        }

        @objc private func contextSpeakSlow(_ sender: NSMenuItem) {
            guard let text = sender.representedObject as? String else { return }
            parent.onSpeak(text, true)
        }

        private func extractText(range: NSRange, from tv: NSTextView) -> String? {
            let ns = tv.string as NSString
            guard range.location >= 0, range.location + range.length <= ns.length else { return nil }
            let cleaned = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : cleaned
        }

        private func scheduleSpeakPopover(for range: NSRange, in tv: NSTextView, delayMs: Int) {
            pendingShowTask?.cancel()
            pendingShowTask = Task { @MainActor [weak self, weak tv] in
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard let self, let tv, !Task.isCancelled else { return }
                guard tv.window != nil else { return }
                let liveRange = tv.selectedRange()
                guard liveRange.length > 0,
                      let selected = self.extractText(range: liveRange, from: tv) else {
                    self.dismissPopover()
                    return
                }
                self.showSpeakPopover(for: selected, range: liveRange, in: tv)
            }
        }

        private func showSpeakPopover(for selectedText: String, range: NSRange, in tv: NSTextView) {
            guard let lm = tv.layoutManager, let tc = tv.textContainer else { return }
            let glyphRange = lm.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var rect = lm.boundingRect(forGlyphRange: glyphRange, in: tc)
            rect.origin.x += tv.textContainerOrigin.x
            rect.origin.y += tv.textContainerOrigin.y
            if rect.isEmpty {
                rect = tv.bounds
            }

            dismissPopover()

            let pop = NSPopover()
            pop.behavior = .transient
            pop.animates = true

            let pillView = MacSelectionSpeakBar(
                onSpeak: { [weak self] in
                    guard let self else { return }
                    self.parent.onSpeak(selectedText, self.parent.defaultSlow)
                },
                onSpeakSlow: { [weak self] in
                    self?.parent.onSpeak(selectedText, true)
                },
                onCopy: { [weak self] in
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(selectedText, forType: .string)
                    self?.dismissPopover()
                }
            )
            let hosting = NSHostingController(rootView: pillView)
            hosting.view.setFrameSize(hosting.sizeThatFits(in: CGSize(width: 240, height: 42)))
            pop.contentViewController = hosting
            pop.show(relativeTo: rect, of: tv, preferredEdge: .minY)
            self.popover = pop
        }

        func cancelPendingSingleTap() {
            pendingSingleTapTask?.cancel()
            pendingSingleTapTask = nil
        }

        func dismissPopover() {
            pendingShowTask?.cancel()
            pendingShowTask = nil
            if let pop = popover, pop.isShown {
                pop.performClose(nil)
            }
            popover = nil
        }
    }
}

private final class SpeakSelectableNSTextView: NSTextView {
    weak var coordinatorRef: MacSelectableFrenchTextView.Coordinator?

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        syncTextContainerWidth(newSize.width)
    }

    override func layout() {
        super.layout()
        syncTextContainerWidth(bounds.width)
    }

    private func syncTextContainerWidth(_ width: CGFloat) {
        guard width > 1, let tc = textContainer else { return }
        if abs(tc.containerSize.width - width) > 0.5 {
            tc.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
            layoutManager?.ensureLayout(for: tc)
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        coordinatorRef?.handleMouseDown(event: event, in: self)
        super.mouseDown(with: event)
        // On macOS, super.mouseDown runs the entire click/drag tracking loop until mouseUp!
        let endEvent = window?.currentEvent ?? event
        coordinatorRef?.handleMouseUp(event: endEvent, in: self)
    }
}

private struct MacSelectionSpeakBar: View {
    let onSpeak: () -> Void
    let onSpeakSlow: () -> Void
    let onCopy: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onSpeak) {
                HStack(spacing: 5) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11.5, weight: .bold))
                    Text("Speak")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(AppTheme.accent)
                )
            }
            .buttonStyle(.plain)

            Button(action: onSpeakSlow) {
                HStack(spacing: 3) {
                    Image(systemName: "tortoise.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("0.75×")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                }
                .foregroundStyle(AppTheme.textPrimary)
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(AppTheme.subtleBg)
                )
            }
            .buttonStyle(.plain)

            Button(action: onCopy) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.textMuted)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(AppTheme.subtleBg)
                    )
            }
            .buttonStyle(.plain)
            .help("Copy")
        }
        .padding(6)
    }
}
#endif
