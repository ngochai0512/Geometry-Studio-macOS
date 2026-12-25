// Script editor highlighting: syntax colours, gutter, jump-to-line and panel
// positioning.

import AppKit

extension ScriptEditorCoordinator {
    /// Applies syntax colours, placeholder tints, diagnostic underlines and
    /// matching bracket/quote highlights as layout-manager temporary
    /// attributes, leaving the text storage untouched.
    func refreshTemporaryAttributes() {
        guard let textView, let layoutManager = textView.layoutManager else {
            return
        }
        defer {
            refreshGutter()
        }
        let text = textView.string
        let full = NSRange(location: 0, length: (text as NSString).length)
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: full)
        layoutManager.removeTemporaryAttribute(.underlineStyle, forCharacterRange: full)
        layoutManager.removeTemporaryAttribute(.underlineColor, forCharacterRange: full)
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full)
        guard full.length > 0 else {
            return
        }
        for span in ScriptSyntax.spans(in: text) {
            layoutManager.addTemporaryAttribute(
                .foregroundColor,
                value: span.kind.color,
                forCharacterRange: span.range
            )
        }
        let selection = textView.selectedRange()
        for range in ScriptSnippet.placeholderRanges(in: text) {
            let nsRange = NSRange(range, in: text)
            let active = nsRange.location == selection.location && nsRange.length == selection.length
            let alpha: CGFloat = active ? 0.16 : 0.06
            layoutManager.addTemporaryAttribute(
                .backgroundColor,
                value: NSColor.controlAccentColor.withAlphaComponent(alpha),
                forCharacterRange: nsRange
            )
            layoutManager.addTemporaryAttribute(
                .foregroundColor,
                value: ScriptSyntaxKind.placeholder.color,
                forCharacterRange: nsRange
            )
        }
        for diagnostic in diagnostics where diagnostic.severity == .error {
            guard let range = range(for: diagnostic, in: text) else {
                continue
            }
            layoutManager.addTemporaryAttribute(
                .underlineStyle,
                value: NSUnderlineStyle.thick.rawValue,
                forCharacterRange: range
            )
            layoutManager.addTemporaryAttribute(
                .underlineColor,
                value: NSColor.systemRed,
                forCharacterRange: range
            )
        }
        if let pair = ScriptSyntax.matchingPair(in: text, selection: selection) {
            for range in [pair.0, pair.1] {
                layoutManager.addTemporaryAttribute(
                    .backgroundColor,
                    value: NSColor.controlAccentColor.withAlphaComponent(0.24),
                    forCharacterRange: range
                )
            }
        }
    }

    /// Refreshes the line-number gutter width, active line and drawing.
    func refreshGutter() {
        guard let scrollView = textView?.enclosingScrollView,
              let ruler = scrollView.verticalRulerView as? ScriptLineNumberRulerView else {
            return
        }
        ruler.refresh()
    }

    /// Returns the range to underline for a diagnostic: its term on the line
    /// when found, otherwise the line itself.
    func range(for diagnostic: SketchScript.Diagnostic,
                       in text: String) -> NSRange? {
        guard let info = lineInfo(for: diagnostic.line, in: text) else {
            return nil
        }
        if let term = diagnostic.term, !term.isEmpty {
            let found = (info.line as NSString).range(of: term, options: [.caseInsensitive])
            if found.location != NSNotFound {
                return NSRange(location: info.offset + found.location, length: found.length)
            }
        }
        return info.line.isEmpty ? nil : info.range
    }

    /// Returns a one-based line's UTF-16 range, offset and text.
    func lineInfo(for line: Int, in text: String) -> (range: NSRange, offset: Int, line: String)? {
        guard line > 0 else {
            return nil
        }
        let lines = text.components(separatedBy: "\n")
        guard line <= lines.count else {
            return nil
        }
        var offset = 0
        for index in 0..<(line - 1) {
            offset += (lines[index] as NSString).length + 1
        }
        let content = lines[line - 1]
        return (NSRange(location: offset, length: (content as NSString).length),
                offset, content)
    }

    /// Selects a line and focuses the editor for a footer diagnostic click.
    func selectLine(_ line: Int) {
        guard let textView,
              let info = lineInfo(for: line, in: textView.string) else {
            return
        }
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(info.range)
        textView.scrollRangeToVisible(info.range)
        refreshTemporaryAttributes()
        reportCaretPosition()
    }

    /// Hides the completion list when the mouse goes down outside its panel.
    func installMouseMonitor() {
        guard mouseMonitor == nil else {
            return
        }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self else {
                return event
            }
            if self.panel.isVisible {
                if !self.panel.containsWindow(event.window) {
                    self.hidePanel()
                }
            } else if self.ghostSuggestion != nil {
                self.hidePanel()
            }
            return event
        }
    }

    /// Hides the panel when the editor scrolls under it.
    func installScrollObserver(for textView: NSTextView) {
        guard observedClipView == nil,
              let clipView = textView.enclosingScrollView?.contentView else {
            return
        }
        observedClipView = clipView
        clipView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clipViewDidScroll),
            name: NSView.boundsDidChangeNotification,
            object: clipView
        )
    }

    /// Watches the editor window for closing and resizing while a list may be
    /// visible.
    func observeWindowIfNeeded() {
        guard let window = textView?.window, observedWindow !== window else {
            return
        }
        if let old = observedWindow {
            NotificationCenter.default.removeObserver(
                self,
                name: NSWindow.willCloseNotification,
                object: old
            )
            NotificationCenter.default.removeObserver(
                self,
                name: NSWindow.didResizeNotification,
                object: old
            )
        }
        observedWindow = window
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowWillClose),
            name: NSWindow.willCloseNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResize),
            name: NSWindow.didResizeNotification,
            object: window
        )
    }

    /// Tears down the editor coordination when the window closes so no orphan
    /// panel, observer or event monitor remains for a closed Script View.
    @objc func windowWillClose() {
        tearDown()
    }

    /// Keeps the panel aligned with the caret after a window resize.
    @objc func windowDidResize() {
        repositionPanelIfNeeded()
    }

    /// Keeps the panel on the caret after a scroll, or hides it when the
    /// caret leaves the visible part of the editor.
    @objc func clipViewDidScroll() {
        repositionPanelIfNeeded()
        refreshGutter()
    }

    /// Repositions the visible panel under the caret, hiding the panel or ghost
    /// when the caret scrolls or resizes out of view.
    func repositionPanelIfNeeded() {
        guard let textView, panel.isVisible || ghostSuggestion != nil else {
            return
        }
        guard let anchor = caretScreenRect(for: textView) else {
            hidePanel()
            return
        }
        if let window = textView.window {
            let inWindow = window.convertFromScreen(anchor)
            let inView = textView.convert(inWindow, from: nil)
            if !textView.visibleRect.insetBy(dx: -2, dy: -2).contains(inView.origin) {
                hidePanel()
                return
            }
        }
        if panel.isVisible {
            showPanel(for: textView)
        }
    }
}
