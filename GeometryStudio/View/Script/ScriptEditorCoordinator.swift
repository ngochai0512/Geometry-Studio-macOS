// Coordinates the script editor's typing, completion panel, key handling,
// caret geometry and pure snippet navigation.

import AppKit

/// Coordinates typing, selection, key commands and the suggestion panel.
@MainActor
final class ScriptEditorCoordinator: NSObject, NSTextViewDelegate {
    var parent: ScriptEditor
    weak var textView: ScriptCompletionTextView?
    private let panel = ScriptCompletionPanelController()
    private var suggestions: [ScriptCompletionSuggestion] = []
    private var selectedIndex = 0
    private var completionCaretOffset = -1
    private var isApplying = false
    private var hasFocused = false
    private var observedClipView: NSClipView?
    private var observedWindow: NSWindow?
    private var mouseMonitor: Any?
    private var lastReportedSnippetActive: Bool?
    private var pendingSnippetActivity: Bool?
    private var snippetActivityScheduled = false
    private var isTornDown = false

    /// Creates a coordinator for one editor view.
    init(_ parent: ScriptEditor) {
        self.parent = parent
        super.init()
        installMouseMonitor()
    }

    /// Updates the binding when the user types in the text view.
    func textDidChange(_ notification: Notification) {
        guard let textView else {
            return
        }
        if isApplying {
            parent.text = textView.string
            return
        }
        parent.text = textView.string
        reportSnippetActivity()
        updateCompletion(for: textView, explicit: false)
    }

    /// Hides the list when editing ends, such as when focus leaves the editor.
    func textDidEndEditing(_ notification: Notification) {
        hidePanel()
    }

    /// Hides the list when the caret moves somewhere other than where it
    /// was opened, such as a mouse click elsewhere in the script.
    func textViewDidChangeSelection(_ notification: Notification) {
        if !isApplying {
            reportSnippetActivity()
        }
        guard !isApplying, let textView, panel.isVisible else {
            return
        }
        let selection = textView.selectedRange()
        if selection.length > 0 || selection.location != completionCaretOffset {
            hidePanel()
        }
    }

    /// Handles the completion and snippet keys while they are active;
    /// otherwise lets the text view keep its normal editing behaviour.
    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveUp(_:)):
            guard panel.isVisible else {
                return false
            }
            moveSelection(by: -1)
            return true
        case #selector(NSResponder.moveDown(_:)):
            guard panel.isVisible else {
                return false
            }
            moveSelection(by: 1)
            return true
        case #selector(NSResponder.insertNewline(_:)),
             #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
            guard panel.isVisible else {
                return false
            }
            accept(selectedIndex)
            return true
        case #selector(NSResponder.insertTab(_:)):
            // While a snippet is active, Tab advances slots even if typing a
            // value reopened the completion list.
            if snippetIsActive(), selectNextPlaceholder(forward: true) {
                return true
            }
            if panel.isVisible {
                accept(selectedIndex)
                return true
            }
            return selectNextPlaceholder(forward: true)
        case #selector(NSResponder.insertBacktab(_:)):
            if snippetIsActive(), selectNextPlaceholder(forward: false) {
                return true
            }
            guard !panel.isVisible else {
                return false
            }
            return selectNextPlaceholder(forward: false)
        case #selector(NSResponder.cancelOperation(_:)):
            if panel.isVisible {
                hidePanel()
                return true
            }
            if finishSnippetIfActive() {
                return true
            }
            return true
        default:
            return false
        }
    }

    /// Replaces the text from an external source, such as Generate.
    func setText(_ value: String) {
        guard let textView else {
            return
        }
        isApplying = true
        defer { isApplying = false }
        let wasEmpty = textView.string.isEmpty
        let initial = !hasFocused || wasEmpty
        textView.string = value
        textView.undoManager?.removeAllActions()
        let location = initial
            ? ScriptSnippet.offsetAfterLeadingComments(in: value)
            : (value as NSString).length
        textView.setSelectedRange(NSRange(location: location, length: 0))
        if initial {
            textView.scrollRangeToVisible(NSRange(location: location, length: 0))
        }
        hidePanel()
        reportSnippetActivity()
    }

    /// Makes the text view first responder once its window appears.
    func focusIfNeeded() {
        guard !hasFocused, let textView, let window = textView.window else {
            return
        }
        hasFocused = true
        window.makeFirstResponder(textView)
        installScrollObserver(for: textView)
        observeWindowIfNeeded()
    }

    /// Hides the panel when the editor leaves its window.
    func windowDidChange() {
        if textView?.window == nil {
            hidePanel()
        } else {
            focusIfNeeded()
            observeWindowIfNeeded()
        }
    }

    /// Opens the completion list explicitly for the current caret.
    func triggerCompletion() {
        guard let textView else {
            return
        }
        if panel.isVisible {
            hidePanel()
            return
        }
        updateCompletion(for: textView, explicit: true)
    }

    /// Hides the suggestion panel and clears its rows.
    func hidePanel() {
        panel.hide()
        suggestions = []
        completionCaretOffset = -1
    }

    /// Removes observers, closes the panel and clears editor references when
    /// the Script View window closes or SwiftUI removes the editor.
    func tearDown() {
        isTornDown = true
        pendingSnippetActivity = nil
        panel.tearDown()
        suggestions = []
        completionCaretOffset = -1
        if let observedClipView {
            NotificationCenter.default.removeObserver(
                self,
                name: NSView.boundsDidChangeNotification,
                object: observedClipView
            )
            self.observedClipView = nil
        }
        if observedWindow != nil {
            NotificationCenter.default.removeObserver(self)
            observedWindow = nil
        }
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
        textView?.delegate = nil
        textView = nil
    }

    /// Computes suggestions at the caret and shows or hides the panel.
    private func updateCompletion(for textView: NSTextView, explicit: Bool) {
        guard !textView.hasMarkedText() else {
            hidePanel()
            return
        }
        let source = textView.string
        let offset = textView.selectedRange().location
        guard offset >= 0, offset <= source.utf16.count else {
            hidePanel()
            return
        }
        let caret = String.Index(utf16Offset: offset, in: source)
        guard let context = ScriptCompletion.context(in: source, caret: caret) else {
            hidePanel()
            return
        }
        if !explicit, context.prefix.isEmpty {
            hidePanel()
            return
        }
        let items = parent.completionProvider(source, caret)
        guard !items.isEmpty else {
            hidePanel()
            return
        }
        suggestions = items
        selectedIndex = 0
        completionCaretOffset = offset
        showPanel(for: textView)
    }

    /// Positions the panel under the caret for the current suggestions.
    private func showPanel(for textView: NSTextView) {
        guard let window = textView.window,
              let anchor = caretScreenRect(for: textView) else {
            hidePanel()
            return
        }
        panel.show(
            suggestions: suggestions,
            selectedIndex: selectedIndex,
            anchor: anchor,
            in: window,
            onHover: { [weak self] index in
                Task { @MainActor [weak self] in
                    self?.hover(index)
                }
            },
            onAccept: { [weak self] index in
                Task { @MainActor [weak self] in
                    self?.accept(index)
                }
            }
        )
    }

    /// Returns the caret rectangle in screen coordinates. An insertion
    /// point has zero width, so only its height decides whether it exists;
    /// when the view has not laid out yet the layout manager supplies it.
    private func caretScreenRect(for textView: NSTextView) -> NSRect? {
        let location = textView.selectedRange().location
        let range = NSRange(location: location, length: 0)
        let rect = textView.firstRect(forCharacterRange: range, actualRange: nil)
        if rect.height > 0 {
            return rect
        }
        guard let window = textView.window,
              let layoutManager = textView.layoutManager else {
            return nil
        }
        let length = (textView.string as NSString).length
        let extra = layoutManager.extraLineFragmentRect
        let viewRect: NSRect
        if length == 0 || location >= length {
            if !extra.isEmpty {
                viewRect = NSRect(
                    x: extra.minX + textView.textContainerOrigin.x,
                    y: extra.minY + textView.textContainerOrigin.y,
                    width: 1,
                    height: extra.height
                )
            } else {
                viewRect = NSRect(
                    x: textView.textContainerOrigin.x,
                    y: textView.textContainerOrigin.y,
                    width: 1,
                    height: textView.font?.pointSize ?? 14
                )
            }
        } else {
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: location)
            let line = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex,
                                                      effectiveRange: nil)
            let glyph = layoutManager.location(forGlyphAt: glyphIndex)
            viewRect = NSRect(
                x: line.minX + glyph.x + textView.textContainerOrigin.x,
                y: line.minY + textView.textContainerOrigin.y,
                width: 1,
                height: line.height
            )
        }
        return window.convertToScreen(textView.convert(viewRect, to: nil))
    }

    /// Moves the highlighted row, wrapping at either end.
    private func moveSelection(by delta: Int) {
        guard !suggestions.isEmpty else {
            return
        }
        selectedIndex = (selectedIndex + delta + suggestions.count) % suggestions.count
        if let textView {
            showPanel(for: textView)
        }
    }

    /// Highlights the row under the pointer.
    private func hover(_ index: Int) {
        guard suggestions.indices.contains(index), index != selectedIndex else {
            return
        }
        selectedIndex = index
        if let textView {
            showPanel(for: textView)
        }
    }

    /// Applies the suggestion at `index`, selects its first placeholder and
    /// closes the list.
    private func accept(_ index: Int) {
        guard suggestions.indices.contains(index), let textView else {
            return
        }
        let suggestion = suggestions[index]
        let source = textView.string
        let offset = textView.selectedRange().location
        guard offset >= 0, offset <= source.utf16.count else {
            hidePanel()
            return
        }
        let caret = String.Index(utf16Offset: offset, in: source)
        guard let context = ScriptCompletion.context(in: source, caret: caret) else {
            hidePanel()
            return
        }
        let edit = ScriptCompletion.applying(
            suggestion,
            to: source,
            replacing: context.replacementRange
        )
        let range = NSRange(edit.replacedRange, in: source)
        isApplying = true
        defer { isApplying = false }
        textView.breakUndoCoalescing()
        guard textView.shouldChangeText(in: range, replacementString: edit.replacement) else {
            hidePanel()
            return
        }
        textView.textStorage?.replaceCharacters(in: range, with: edit.replacement)
        textView.didChangeText()
        let selection: NSRange
        if let first = edit.slots.first {
            selection = NSRange(first, in: edit.text)
        } else {
            let caretOffset = edit.text.utf16.distance(from: edit.text.startIndex,
                                                       to: edit.caret)
            selection = NSRange(location: caretOffset, length: 0)
        }
        textView.setSelectedRange(selection)
        textView.scrollRangeToVisible(selection)
        parent.text = textView.string
        hidePanel()
        parent.onAccept?(suggestion)
        reportSnippetActivity()
    }

    /// Moves the selection to the next or previous `<#…#>` placeholder on
    /// the caret's line; past the last placeholder it finishes the snippet
    /// at the end of the line. Returns whether a move happened.
    private func selectNextPlaceholder(forward: Bool) -> Bool {
        guard let textView else {
            return false
        }
        let selection = textView.selectedRange()
        guard let next = ScriptSnippet.nextPlaceholderSelection(
            in: textView.string,
            selection: selection,
            forward: forward
        ) else {
            return false
        }
        textView.setSelectedRange(next)
        textView.scrollRangeToVisible(next)
        reportSnippetActivity()
        return true
    }

    /// Moves the caret to the end of the line when a snippet placeholder is
    /// still active there, finishing snippet navigation without closing the
    /// window. Returns whether the caret moved.
    private func finishSnippetIfActive() -> Bool {
        guard let textView else {
            return false
        }
        let selection = textView.selectedRange()
        guard let end = ScriptSnippet.snippetEndSelection(
            in: textView.string,
            selection: selection
        ) else {
            return false
        }
        textView.setSelectedRange(end)
        textView.scrollRangeToVisible(end)
        reportSnippetActivity()
        return true
    }

    /// Reports whether the caret is currently inside an active snippet line.
    private func snippetIsActive() -> Bool {
        guard let textView else {
            return false
        }
        return ScriptSnippet.snippetEndSelection(
            in: textView.string,
            selection: textView.selectedRange()
        ) != nil
    }

    /// Tells the host when snippet navigation starts or ends, only on change.
    /// Delivery is deferred to the next main-actor turn so a call made from
    /// `updateNSView` never mutates SwiftUI state during a view update.
    private func reportSnippetActivity() {
        let active = snippetIsActive()
        guard active != lastReportedSnippetActive else {
            return
        }
        lastReportedSnippetActive = active
        pendingSnippetActivity = active
        guard !snippetActivityScheduled else {
            return
        }
        snippetActivityScheduled = true
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            self.snippetActivityScheduled = false
            guard !self.isTornDown, let value = self.pendingSnippetActivity else {
                return
            }
            self.pendingSnippetActivity = nil
            self.parent.onSnippetActivityChange?(value)
        }
    }

    /// Hides the completion list when the mouse goes down outside its panel.
    private func installMouseMonitor() {
        guard mouseMonitor == nil else {
            return
        }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self, self.panel.isVisible else {
                return event
            }
            if !self.panel.containsWindow(event.window) {
                self.hidePanel()
            }
            return event
        }
    }

    /// Hides the panel when the editor scrolls under it.
    private func installScrollObserver(for textView: NSTextView) {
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
    private func observeWindowIfNeeded() {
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
    @objc private func windowWillClose() {
        tearDown()
    }

    /// Keeps the panel aligned with the caret after a window resize.
    @objc private func windowDidResize() {
        repositionPanelIfNeeded()
    }

    /// Keeps the panel on the caret after a scroll, or hides it when the
    /// caret leaves the visible part of the editor.
    @objc private func clipViewDidScroll() {
        repositionPanelIfNeeded()
    }

    /// Repositions the visible panel under the caret, hiding it when the caret
    /// scrolls or resizes out of view.
    private func repositionPanelIfNeeded() {
        guard panel.isVisible, let textView else {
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
        showPanel(for: textView)
    }
}
