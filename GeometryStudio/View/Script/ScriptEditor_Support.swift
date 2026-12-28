// AppKit support views behind the script editor: scroll sizing, line-number
// gutter, syntax colours, ghost suggestions and window tracking.

import AppKit

/// Returns the line fragment rect and glyph location for the character at
/// `location`, the caret geometry shared by the completion anchor, the line
/// number gutter and the inline ghost text.
@MainActor
func caretLineGeometry(at location: Int,
                       in layoutManager: NSLayoutManager) -> (line: NSRect, glyph: NSPoint) {
    let glyphIndex = layoutManager.glyphIndexForCharacter(at: location)
    let line = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
    let glyph = layoutManager.location(forGlyphAt: glyphIndex)
    return (line, glyph)
}

@MainActor
extension ScriptSyntaxKind {
    /// Resolves the token's tuned light or dark ink for the current appearance.
    var color: NSColor {
        let values = ink
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return RGBA(hex: isDark ? values.dark : values.light).nsColor
        }
    }
}

/// The vertical ruler that draws line numbers beside the script editor and
/// highlights the line containing the caret.
@MainActor
final class ScriptLineNumberRulerView: NSRulerView {
    /// The smallest gutter keeps room for three digits; wider line counts and
    /// larger fonts grow it through `thickness(forLineCount:)`.
    static let minimumDigits = 3
    static let horizontalPadding: CGFloat = 16

    private weak var textView: NSTextView?

    /// Returns the gutter thickness that fits a line count in the ruler font.
    static func thickness(forLineCount lineCount: Int) -> CGFloat {
        let lines = max(1, lineCount)
        let digits = max(minimumDigits, String(lines).count)
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize,
                                                    weight: .regular)
        let sample = String(repeating: "8", count: digits) as NSString
        let width = sample.size(withAttributes: [.font: font]).width
        return ceil(width + horizontalPadding)
    }

    /// Creates a ruler attached to a scroll view and text view.
    init(scrollView: NSScrollView, textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = Self.thickness(forLineCount: 1)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipViewDidScroll),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override var isFlipped: Bool {
        true
    }

    /// Claims clicks on the gutter directly, bypassing the ruler's private
    /// content view, so line-number clicks always reach `mouseDown(with:)`.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return bounds.contains(local) ? self : nil
    }

    /// Recomputes the gutter width for the line count and repaints it.
    func refresh() {
        guard let textView else {
            return
        }
        let lines = max(1, ScriptSyntax.lineStarts(in: textView.string).count)
        let thickness = Self.thickness(forLineCount: lines)
        if abs(ruleThickness - thickness) > 0.5 {
            ruleThickness = thickness
            scrollView?.tile()
        }
        needsDisplay = true
    }

    @objc private func clipViewDidScroll() {
        needsDisplay = true
    }

    /// Moves the editor caret to the start of the clicked line, including the
    /// trailing empty line, and focuses the text view.
    override func mouseDown(with event: NSEvent) {
        guard let textView else {
            return
        }
        let point = textView.convert(event.locationInWindow, from: nil)
        let probe = NSPoint(x: textView.textContainerOrigin.x + 1, y: point.y)
        let character = textView.characterIndexForInsertion(at: probe)
        let starts = ScriptSyntax.lineStarts(in: textView.string)
        let lineStart = starts.last { $0 <= character } ?? 0
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: lineStart, length: 0))
        refresh()
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setStroke()
        let separator = NSBezierPath()
        separator.move(to: NSPoint(x: bounds.maxX - 0.5, y: bounds.minY))
        separator.line(to: NSPoint(x: bounds.maxX - 0.5, y: bounds.maxY))
        separator.lineWidth = 1
        separator.stroke()

        guard let textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else {
            return
        }
        layoutManager.ensureLayout(for: textContainer)
        let text = textView.string
        let starts = ScriptSyntax.lineStarts(in: text)
        let length = (text as NSString).length
        let relativePoint = convert(NSPoint.zero, from: textView)
        let regularFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize,
                                                           weight: .regular)
        let activeFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize,
                                                          weight: .semibold)
        let selection = textView.selectedRange().location
        var activeLine = 1
        for (index, start) in starts.enumerated() {
            if start <= selection {
                activeLine = index + 1
            } else {
                break
            }
        }
        let lineHeight = layoutManager.defaultLineHeight(for: textView.font ?? regularFont)
        for (index, offset) in starts.enumerated() {
            let lineNumber = index + 1
            let y: CGFloat
            if offset < length {
                let (line, _) = caretLineGeometry(at: offset, in: layoutManager)
                y = relativePoint.y + line.minY + textView.textContainerOrigin.y
            } else {
                let extra = layoutManager.extraLineFragmentRect
                if !extra.isEmpty {
                    y = relativePoint.y + extra.minY + textView.textContainerOrigin.y
                } else if length == 0 {
                    y = relativePoint.y + textView.textContainerOrigin.y
                } else {
                    let glyphIndex = max(0, layoutManager.numberOfGlyphs - 1)
                    let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex,
                                                                  effectiveRange: nil)
                    y = relativePoint.y + fragment.maxY + textView.textContainerOrigin.y
                }
            }
            let row = NSRect(x: 0, y: y, width: bounds.width, height: lineHeight)
            guard row.maxY >= bounds.minY, row.minY <= bounds.maxY else {
                continue
            }
            if lineNumber == activeLine {
                NSColor.controlAccentColor.withAlphaComponent(0.10).setFill()
                NSBezierPath(roundedRect: row.insetBy(dx: 2, dy: 1),
                             xRadius: 3, yRadius: 3).fill()
            }
            let label = "\(lineNumber)" as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: lineNumber == activeLine ? activeFont : regularFont,
                .foregroundColor: lineNumber == activeLine
                    ? NSColor.labelColor
                    : NSColor.secondaryLabelColor
            ]
            let size = label.size(withAttributes: attributes)
            let point = NSPoint(x: bounds.maxX - 8 - size.width,
                                y: y + (lineHeight - size.height) / 2)
            label.draw(at: point, withAttributes: attributes)
        }
    }
}

/// A scroll view that keeps the text view filling the visible width and at
/// least the visible height.
final class ScriptEditorScrollView: NSScrollView {
    override func tile() {
        super.tile()
        guard let textView = documentView as? NSTextView else {
            return
        }
        let content = contentSize
        guard content.width > 0 else {
            return
        }
        let width = max(content.width, 1)
        let height = max(content.height, textView.frame.height, 1)
        if abs(textView.frame.width - width) > 0.5
            || abs(textView.frame.height - height) > 0.5 {
            textView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        }
    }
}

/// The text view that reports Control-Space and window changes to the editor
/// coordinator and draws inline ghost suggestions after the caret.
@MainActor
final class ScriptCompletionTextView: NSTextView {
    var onTriggerCompletion: (() -> Void)?
    var onKeyEvent: ((NSEvent) -> Bool)?
    var onAutoClose: ((String, NSRange) -> Bool)?
    var onWindowChange: (() -> Void)?
    var onResignKey: (() -> Void)?
    /// The grey inline suffix drawn after the caret while a ghost suggestion is
    /// active; it is never inserted into the text storage.
    var ghostText = "" {
        didSet {
            if ghostText != oldValue {
                needsDisplay = true
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawGhost()
    }

    /// Places the caret at the end when the click lands on the empty trailing
    /// line or the blank area below the text, then lets AppKit handle all
    /// other clicks normally.
    override func mouseDown(with event: NSEvent) {
        if moveCaretToTrailingLine(for: event) {
            return
        }
        super.mouseDown(with: event)
    }

    /// Returns whether the event falls on or below the empty trailing line
    /// after a final newline, moving the caret to the document end if so.
    private func moveCaretToTrailingLine(for event: NSEvent) -> Bool {
        guard isEditable, let layoutManager, let textContainer else {
            return false
        }
        layoutManager.ensureLayout(for: textContainer)
        let text = string as NSString
        guard text.length > 0, text.character(at: text.length - 1) == 10 else {
            return false
        }
        let extra = layoutManager.extraLineFragmentRect
        guard !extra.isEmpty else {
            return false
        }
        let point = convert(event.locationInWindow, from: nil)
        let containerY = point.y - textContainerOrigin.y
        guard containerY >= extra.minY else {
            return false
        }
        window?.makeFirstResponder(self)
        setSelectedRange(NSRange(location: text.length, length: 0))
        scrollRangeToVisible(NSRange(location: text.length, length: 0))
        return true
    }

    /// Draws the grey ghost suffix at the insertion point, clipped to the
    /// visible editor area.
    private func drawGhost() {
        guard !ghostText.isEmpty,
              let window, window.firstResponder === self,
              selectedRange().length == 0,
              let layoutManager, let textContainer else {
            return
        }
        layoutManager.ensureLayout(for: textContainer)
        let font = self.font
            ?? NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        let ghost = NSAttributedString(
            string: ghostText,
            attributes: [
                .font: font,
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        let location = selectedRange().location
        let length = (string as NSString).length
        let origin: NSPoint
        if location >= length {
            let extra = layoutManager.extraLineFragmentRect
            if length == 0 {
                origin = NSPoint(x: extra.isEmpty ? textContainerOrigin.x : extra.minX + textContainerOrigin.x,
                                 y: (extra.isEmpty ? 0 : extra.minY) + textContainerOrigin.y)
            } else if !extra.isEmpty {
                origin = NSPoint(x: extra.minX + textContainerOrigin.x,
                                 y: extra.minY + textContainerOrigin.y)
            } else {
                let glyphIndex = max(0, layoutManager.numberOfGlyphs - 1)
                let line = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex,
                                                          effectiveRange: nil)
                let used = layoutManager.lineFragmentUsedRect(forGlyphAt: glyphIndex,
                                                              effectiveRange: nil)
                origin = NSPoint(x: used.maxX + textContainerOrigin.x,
                                 y: line.minY + textContainerOrigin.y)
            }
        } else {
            let (line, glyph) = caretLineGeometry(at: location, in: layoutManager)
            origin = NSPoint(x: line.minX + glyph.x + textContainerOrigin.x,
                             y: line.minY + textContainerOrigin.y)
        }
        let availableWidth = visibleRect.maxX - origin.x
        guard availableWidth > 1 else {
            return
        }
        let height = max(ghost.size().height, 1)
        let rect = NSRect(x: origin.x, y: origin.y, width: availableWidth, height: height)
        guard rect.intersects(visibleRect) else {
            return
        }
        let clip = rect.intersection(visibleRect)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: clip).addClip()
        // Mask any text following the caret so the ghost suffix stays legible.
        NSColor.textBackgroundColor.setFill()
        clip.fill()
        ghost.draw(with: rect, options: [.usesLineFragmentOrigin])
        NSGraphicsContext.restoreGraphicsState()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(
            self,
            name: NSWindow.didResignKeyNotification,
            object: nil
        )
        if let window {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowDidResignKey),
                name: NSWindow.didResignKeyNotification,
                object: window
            )
        }
        onWindowChange?()
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        let typed = (string as? String) ?? (string as? NSAttributedString)?.string
        if let typed, typed.count == 1,
           onAutoClose?(typed, replacementRange) == true {
            return
        }
        super.insertText(string, replacementRange: replacementRange)
    }

    override func keyDown(with event: NSEvent) {
        if onKeyEvent?(event) == true {
            return
        }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, onKeyEvent?(event) == true {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Routes the standard `complete:` key binding (⌥Esc) to the completion
    /// panel instead of AppKit's text completion popup.
    override func complete(_ sender: Any?) {
        onTriggerCompletion?()
    }

    @objc private func windowDidResignKey() {
        onResignKey?()
    }
}
