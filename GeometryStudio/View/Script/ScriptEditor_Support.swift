// AppKit support views behind the script editor: scroll sizing, Control-Space
// triggering and window tracking.

import AppKit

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
                .foregroundColor: NSColor.tertiaryLabelColor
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
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: location)
            let line = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex,
                                                      effectiveRange: nil)
            let glyph = layoutManager.location(forGlyphAt: glyphIndex)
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
