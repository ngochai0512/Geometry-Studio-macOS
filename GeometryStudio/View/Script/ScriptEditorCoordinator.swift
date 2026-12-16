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

    /// Creates a coordinator for one editor view.
    init(_ parent: ScriptEditor) {
        self.parent = parent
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
        updateCompletion(for: textView, explicit: false)
    }

    /// Hides the list when editing ends, such as when focus leaves the editor.
    func textDidEndEditing(_ notification: Notification) {
        hidePanel()
    }

    /// Hides the list when the caret moves somewhere other than where it
    /// was opened, such as a mouse click elsewhere in the script.
    func textViewDidChangeSelection(_ notification: Notification) {
        guard !isApplying, let textView, panel.isVisible else {
            return
        }
        let selection = textView.selectedRange()
        if selection.length > 0 || selection.location != completionCaretOffset {
            hidePanel()
        }
    }

    /// Handles the completion keys while the list is open; otherwise routes
    /// Return and Escape to the bar or lets the text view keep its normal
    /// editing behaviour.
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
            if panel.isVisible {
                accept(selectedIndex)
                return true
            }
            if let onSubmit = parent.onSubmit {
                onSubmit()
                return true
            }
            return false
        case #selector(NSResponder.insertTab(_:)):
            if panel.isVisible {
                accept(selectedIndex)
                return true
            }
            return selectNextPlaceholder(forward: true)
        case #selector(NSResponder.insertBacktab(_:)):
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
            if let onCancel = parent.onCancel {
                onCancel()
                return true
            }
            return false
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
        let length = (value as NSString).length
        textView.setSelectedRange(NSRange(location: initial ? 0 : length, length: 0))
        if initial {
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
        hidePanel()
    }

    /// Makes the text view first responder once its window appears.
    func focusIfNeeded() {
        guard !hasFocused, let textView, let window = textView.window else {
            return
        }
        hasFocused = true
        window.makeFirstResponder(textView)
        installScrollObserver(for: textView)
    }

    /// Hides the panel when the editor leaves its window.
    func windowDidChange() {
        if textView?.window == nil {
            hidePanel()
        } else {
            focusIfNeeded()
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

    /// Removes observers and hides the panel when the editor goes away.
    func tearDown() {
        hidePanel()
        if let observedClipView {
            NotificationCenter.default.removeObserver(
                self,
                name: NSView.boundsDidChangeNotification,
                object: observedClipView
            )
            self.observedClipView = nil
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
                self?.hover(index)
            },
            onAccept: { [weak self] index in
                self?.accept(index)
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
        let range = NSRange(context.replacementRange, in: source)
        isApplying = true
        defer { isApplying = false }
        textView.breakUndoCoalescing()
        if textView.shouldChangeText(in: range, replacementString: edit.text) {
            textView.textStorage?.replaceCharacters(in: range, with: edit.text)
            textView.didChangeText()
        }
        let selection: NSRange
        if let first = edit.slots.first {
            let slot = NSRange(first, in: edit.text)
            selection = NSRange(location: range.location + slot.location, length: slot.length)
        } else {
            selection = NSRange(location: range.location + (edit.text as NSString).length,
                                length: 0)
        }
        textView.setSelectedRange(selection)
        textView.scrollRangeToVisible(selection)
        parent.text = textView.string
        hidePanel()
    }

    /// Moves the selection to the next or previous `<#…#>` placeholder on
    /// the caret's line; past the last placeholder it finishes the snippet
    /// at the end of the line. Returns whether a move happened.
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
        return true
    }

    /// Moves the caret to the end of the line when a snippet placeholder is
    /// still active there, finishing snippet navigation without closing the
    /// sheet or the bar. Returns whether the caret moved.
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
        return true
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

    /// Keeps the panel on the caret after a scroll, or hides it when the
    /// caret leaves the visible part of the editor.
    @objc private func clipViewDidScroll() {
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
