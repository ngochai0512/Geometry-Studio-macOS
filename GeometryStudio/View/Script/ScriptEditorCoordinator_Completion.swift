// Script editor completion: the suggestion panel, ghost text and snippet slots.

import AppKit

extension ScriptEditorCoordinator {
    /// Computes suggestions at the caret and shows or hides the panel or ghost.
    func updateCompletion(for textView: ScriptCompletionTextView, explicit: Bool) {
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
        if suggestionStyle == .ghost {
            showGhost(for: textView, suggestion: items[0], context: context)
        } else {
            clearGhost()
            showPanel(for: textView)
        }
    }

    /// Shows the missing suffix of the top suggestion inline, or hides the
    /// presentation when no prefix-completing suffix exists for this caret.
    func showGhost(for textView: ScriptCompletionTextView,
                           suggestion: ScriptCompletionSuggestion,
                           context: ScriptCompletionContext) {
        guard context.prefix == context.token,
              let suffix = ScriptCompletion.ghostSuffix(for: suggestion,
                                                        prefix: context.prefix) else {
            hidePanel()
            return
        }
        panel.hide()
        ghostSuggestion = suggestion
        textView.ghostText = suffix
        announceGhost(suggestion)
    }

    /// Announces a changed ghost suggestion for VoiceOver users.
    func announceGhost(_ suggestion: ScriptCompletionSuggestion) {
        guard suggestion.title != lastAnnouncedGhostTitle else {
            return
        }
        lastAnnouncedGhostTitle = suggestion.title
        let announcement = String(format: String(localized: "Suggestion: %@"),
                                  suggestion.title)
        NSAccessibility.post(
            element: NSApplication.shared,
            notification: .announcementRequested,
            userInfo: [
                .announcement: announcement,
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ]
        )
    }

    /// Accepts the inline ghost suggestion. Returns whether there was one.
    func acceptGhost() -> Bool {
        guard let ghostSuggestion,
              let index = suggestions.firstIndex(of: ghostSuggestion) else {
            hidePanel()
            return false
        }
        accept(index)
        return true
    }

    /// Positions the panel under the caret for the current suggestions.
    func showPanel(for textView: NSTextView) {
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
    func caretScreenRect(for textView: NSTextView) -> NSRect? {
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
    func moveSelection(by delta: Int) {
        guard !suggestions.isEmpty else {
            return
        }
        selectedIndex = (selectedIndex + delta + suggestions.count) % suggestions.count
        if let textView {
            showPanel(for: textView)
        }
    }

    /// Highlights the row under the pointer.
    func hover(_ index: Int) {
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
    func accept(_ index: Int) {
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
        if edit.slots.isEmpty {
            snippetSlotLabels = []
            snippetSlotIndex = 0
        } else {
            snippetSlotLabels = suggestion.template.slotLabels
            snippetSlotIndex = 0
        }
        textView.setSelectedRange(selection)
        textView.scrollRangeToVisible(selection)
        textView.needsDisplay = true
        parent.text = textView.string
        hidePanel()
        refreshTemporaryAttributes()
        reportCaretPosition()
        parent.onAccept?(suggestion)
        reportSnippetActivity()
    }

    /// Moves the selection to the next or previous `<#…#>` placeholder on
    /// the caret's line; past the last placeholder it finishes the snippet
    /// at the end of the line. Returns whether a move happened.
    func selectNextPlaceholder(forward: Bool) -> Bool {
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
        if forward {
            snippetSlotIndex = min(snippetSlotIndex + 1, max(0, snippetSlotLabels.count - 1))
        } else {
            snippetSlotIndex = max(0, snippetSlotIndex - 1)
        }
        textView.setSelectedRange(next)
        textView.scrollRangeToVisible(next)
        refreshTemporaryAttributes()
        reportSnippetActivity()
        return true
    }

    /// Moves the caret to the end of the line when a snippet placeholder is
    /// still active there, finishing snippet navigation without closing the
    /// window. Returns whether the caret moved.
    func finishSnippetIfActive() -> Bool {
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
        snippetSlotLabels = []
        snippetSlotIndex = 0
        textView.setSelectedRange(end)
        textView.scrollRangeToVisible(end)
        refreshTemporaryAttributes()
        reportSnippetActivity()
        return true
    }

    /// Reports whether the caret is currently inside an active snippet line.
    func snippetIsActive() -> Bool {
        guard let textView else {
            return false
        }
        return ScriptSnippet.snippetEndSelection(
            in: textView.string,
            selection: textView.selectedRange()
        ) != nil
    }

    /// Tells the host when snippet navigation or the active argument guide
    /// changes. Delivery is deferred to the next main-actor turn so a call made
    /// from `updateNSView` never mutates SwiftUI state during a view update.
    func reportSnippetActivity() {
        let active = snippetIsActive()
        if !active {
            snippetSlotLabels = []
            snippetSlotIndex = 0
        }
        let guide: String?
        if active, !snippetSlotLabels.isEmpty {
            let index = min(snippetSlotIndex, snippetSlotLabels.count - 1)
            guide = String(format: String(localized: "Argument %lld of %lld · %@"),
                           index + 1, snippetSlotLabels.count, snippetSlotLabels[index])
        } else {
            guide = nil
        }
        guard active != lastReportedSnippetActive || guide != lastReportedSnippetGuide else {
            return
        }
        lastReportedSnippetActive = active
        lastReportedSnippetGuide = guide
        pendingSnippetUpdate = (active, guide)
        guard !snippetActivityScheduled else {
            return
        }
        snippetActivityScheduled = true
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            self.snippetActivityScheduled = false
            guard !self.isTornDown, let update = self.pendingSnippetUpdate else {
                return
            }
            self.pendingSnippetUpdate = nil
            self.parent.onSnippetActivityChange?(update.active)
            self.parent.onSnippetGuideChange?(update.guide)
        }
    }
}
