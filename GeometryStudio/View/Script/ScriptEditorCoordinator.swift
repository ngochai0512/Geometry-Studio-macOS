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
    private var suggestionsEnabled: Bool
    private var suggestionStyle: ScriptSuggestionStyle
    private var keyBindings: [ScriptKeyAction: [ScriptKeyChord]]
    private var diagnostics: [SketchScript.Diagnostic] = []
    private var ghostSuggestion: ScriptCompletionSuggestion?
    private var lastAnnouncedGhostTitle = ""
    private var snippetSlotLabels: [String] = []
    private var snippetSlotIndex = 0
    private var lastJumpID: UUID?
    private var isApplying = false
    private var hasFocused = false
    private var observedClipView: NSClipView?
    private var observedWindow: NSWindow?
    private var mouseMonitor: Any?
    private var lastReportedSnippetActive: Bool?
    private var lastReportedSnippetGuide: String?
    private var pendingSnippetUpdate: (active: Bool, guide: String?)?
    private var snippetActivityScheduled = false
    private var pendingCaretPosition: (line: Int, column: Int)?
    private var caretReportScheduled = false
    private var lastReportedCaretLine: Int?
    private var lastReportedCaretColumn: Int?
    private var isTornDown = false

    /// Creates a coordinator for one editor view.
    init(_ parent: ScriptEditor) {
        self.parent = parent
        suggestionsEnabled = parent.suggestionsEnabled
        suggestionStyle = parent.suggestionStyle
        keyBindings = parent.keyBindings
        super.init()
        installMouseMonitor()
    }

    /// Applies changed suggestion settings, updating any visible presentation.
    func applySettings(enabled: Bool, style: ScriptSuggestionStyle) {
        guard enabled != suggestionsEnabled || style != suggestionStyle else {
            return
        }
        let wasPresenting = panel.isVisible || ghostSuggestion != nil
        let styleChanged = style != suggestionStyle
        suggestionsEnabled = enabled
        suggestionStyle = style
        guard let textView else {
            return
        }
        guard enabled else {
            hidePanel()
            return
        }
        if styleChanged, wasPresenting {
            hidePanel()
            updateCompletion(for: textView, explicit: false)
        }
    }

    /// Replaces the user's key bindings for completion and snippet actions.
    func applyKeyBindings(_ bindings: [ScriptKeyAction: [ScriptKeyChord]]) {
        keyBindings = bindings
    }

    /// Stores live diagnostics and repaints their underlines and placeholder tints.
    func applyDiagnostics(_ items: [SketchScript.Diagnostic]) {
        diagnostics = items
        refreshTemporaryAttributes()
    }

    /// Moves the caret to the requested line once per jump token.
    func handleJump(_ request: ScriptJumpRequest?) {
        guard let request, request.id != lastJumpID else {
            return
        }
        lastJumpID = request.id
        selectLine(request.line)
    }

    /// Handles configured completion and snippet keys before normal editor keys.
    func handleKeyEvent(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else {
            return false
        }
        func matches(_ action: ScriptKeyAction) -> Bool {
            (keyBindings[action] ?? []).contains { $0.matches(event) }
        }
        let hasPresentation = panel.isVisible || ghostSuggestion != nil
        if matches(.dismiss), hasPresentation || snippetIsActive() {
            if hasPresentation {
                hidePanel()
                return true
            }
            if finishSnippetIfActive() {
                return true
            }
            return true
        }
        if snippetIsActive() {
            if matches(.nextPlaceholder), selectNextPlaceholder(forward: true) {
                return true
            }
            if matches(.previousPlaceholder), selectNextPlaceholder(forward: false) {
                return true
            }
        }
        if panel.isVisible, matches(.acceptList) {
            accept(selectedIndex)
            return true
        }
        if ghostSuggestion != nil, matches(.acceptGhost) {
            return acceptGhost()
        }
        if matches(.triggerSuggestions) {
            if suggestionsEnabled {
                triggerCompletion()
            }
            return true
        }
        return false
    }

    /// Auto-closes `(` and `"` in code and skips over existing closing pairs.
    func handleAutoClose(_ typed: String, replacementRange: NSRange) -> Bool {
        guard typed.count == 1, let textView, !textView.hasMarkedText() else {
            return false
        }
        let source = textView.string
        let ns = source as NSString
        let length = ns.length
        let range = replacementRange.location == NSNotFound
            ? textView.selectedRange()
            : replacementRange
        guard range.location >= 0, range.length >= 0,
              range.location + range.length <= length else {
            return false
        }
        let context = ScriptSyntax.context(in: source, at: range.location)
        if context == .comment {
            return false
        }
        let nextIndex = range.location + range.length
        let next = range.length == 0 && nextIndex < length ? ns.character(at: nextIndex) : nil
        if typed == "\"" {
            if next == 34 {
                textView.setSelectedRange(NSRange(location: range.location + 1, length: 0))
                return true
            }
            if context == .string {
                return false
            }
            return insertPair(open: "\"", close: "\"", range: range, in: textView)
        }
        if typed == ")" {
            if context == .code, next == 41 {
                textView.setSelectedRange(NSRange(location: range.location + 1, length: 0))
                return true
            }
            return false
        }
        if typed == "(" {
            if context == .string || next == 41 {
                return false
            }
            return insertPair(open: "(", close: ")", range: range, in: textView)
        }
        return false
    }

    /// Replaces a range with an open/close pair and puts the caret or selection
    /// inside it, registering the change with undo.
    private func insertPair(open: String, close: String, range: NSRange,
                            in textView: ScriptCompletionTextView) -> Bool {
        let ns = textView.string as NSString
        let selected = ns.substring(with: range)
        let replacement = open + selected + close
        let openLength = (open as NSString).length
        let selection: NSRange
        if range.length > 0 {
            selection = NSRange(location: range.location + openLength,
                                length: (selected as NSString).length)
        } else {
            selection = NSRange(location: range.location + openLength, length: 0)
        }
        guard textView.shouldChangeText(in: range, replacementString: replacement) else {
            return false
        }
        textView.textStorage?.replaceCharacters(in: range, with: replacement)
        textView.setSelectedRange(selection)
        textView.didChangeText()
        textView.scrollRangeToVisible(selection)
        return true
    }

    /// Reports the caret's one-based line and column, coalescing updates to
    /// the next main-actor turn so view updates never mutate SwiftUI state.
    func reportCaretPosition() {
        guard let textView else {
            return
        }
        let ns = textView.string as NSString
        let location = min(max(textView.selectedRange().location, 0), ns.length)
        let before = ns.substring(to: location) as NSString
        var line = 1
        var lineStart = 0
        var index = 0
        while index < before.length {
            if before.character(at: index) == 10 {
                line += 1
                lineStart = index + 1
            }
            index += 1
        }
        let columnText = ns.substring(
            with: NSRange(location: lineStart, length: location - lineStart)
        )
        let position = (line: line, column: columnText.count + 1)
        guard position.line != lastReportedCaretLine
            || position.column != lastReportedCaretColumn else {
            return
        }
        lastReportedCaretLine = position.line
        lastReportedCaretColumn = position.column
        pendingCaretPosition = position
        guard !caretReportScheduled else {
            return
        }
        caretReportScheduled = true
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            self.caretReportScheduled = false
            guard !self.isTornDown, let position = self.pendingCaretPosition else {
                return
            }
            self.pendingCaretPosition = nil
            self.parent.onCaretPositionChange?(position.line, position.column)
        }
    }

    /// Updates the binding when the user types in the text view.
    func textDidChange(_ notification: Notification) {
        guard let textView else {
            return
        }
        if isApplying {
            parent.text = textView.string
            reportCaretPosition()
            return
        }
        parent.text = textView.string
        reportSnippetActivity()
        reportCaretPosition()
        refreshTemporaryAttributes()
        updateCompletion(for: textView, explicit: false)
    }

    /// Hides the list when editing ends, such as when focus leaves the editor.
    func textDidEndEditing(_ notification: Notification) {
        hidePanel()
    }

    /// Hides the list when the caret moves somewhere other than where it
    /// was opened, such as a mouse click elsewhere in the script.
    func textViewDidChangeSelection(_ notification: Notification) {
        reportCaretPosition()
        if !isApplying {
            reportSnippetActivity()
        }
        defer {
            refreshTemporaryAttributes()
        }
        guard !isApplying, let textView, panel.isVisible || ghostSuggestion != nil else {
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
        case #selector(NSResponder.cancelOperation(_:)):
            // Escape never closes Script View; mapped dismiss keys hide the
            // completion or finish the snippet before reaching here.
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
        refreshTemporaryAttributes()
        reportSnippetActivity()
        reportCaretPosition()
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
        guard suggestionsEnabled, let textView else {
            return
        }
        if panel.isVisible || ghostSuggestion != nil {
            hidePanel()
            return
        }
        updateCompletion(for: textView, explicit: true)
    }

    /// Hides the suggestion panel or ghost text and clears its rows.
    func hidePanel() {
        panel.hide()
        suggestions = []
        completionCaretOffset = -1
        clearGhost()
    }

    /// Clears the inline ghost suggestion and redraws the editor.
    private func clearGhost() {
        ghostSuggestion = nil
        lastAnnouncedGhostTitle = ""
        if let textView {
            textView.ghostText = ""
        }
    }

    /// Removes observers, closes the panel and clears editor references when
    /// the Script View window closes or SwiftUI removes the editor.
    func tearDown() {
        isTornDown = true
        pendingSnippetUpdate = nil
        pendingCaretPosition = nil
        panel.tearDown()
        clearGhost()
        suggestions = []
        completionCaretOffset = -1
        snippetSlotLabels = []
        snippetSlotIndex = 0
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

    /// Computes suggestions at the caret and shows or hides the panel or ghost.
    private func updateCompletion(for textView: ScriptCompletionTextView, explicit: Bool) {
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
    private func showGhost(for textView: ScriptCompletionTextView,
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
    private func announceGhost(_ suggestion: ScriptCompletionSuggestion) {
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
    private func acceptGhost() -> Bool {
        guard let ghostSuggestion,
              let index = suggestions.firstIndex(of: ghostSuggestion) else {
            hidePanel()
            return false
        }
        accept(index)
        return true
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
        snippetSlotLabels = []
        snippetSlotIndex = 0
        textView.setSelectedRange(end)
        textView.scrollRangeToVisible(end)
        refreshTemporaryAttributes()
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

    /// Tells the host when snippet navigation or the active argument guide
    /// changes. Delivery is deferred to the next main-actor turn so a call made
    /// from `updateNSView` never mutates SwiftUI state during a view update.
    private func reportSnippetActivity() {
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

    /// Applies syntax colours, placeholder tints, diagnostic underlines and
    /// matching bracket/quote highlights as layout-manager temporary
    /// attributes, leaving the text storage untouched.
    private func refreshTemporaryAttributes() {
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
    private func refreshGutter() {
        guard let scrollView = textView?.enclosingScrollView,
              let ruler = scrollView.verticalRulerView as? ScriptLineNumberRulerView else {
            return
        }
        ruler.refresh()
    }

    /// Returns the range to underline for a diagnostic: its term on the line
    /// when found, otherwise the line itself.
    private func range(for diagnostic: SketchScript.Diagnostic,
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
    private func lineInfo(for line: Int, in text: String) -> (range: NSRange, offset: Int, line: String)? {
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
    private func selectLine(_ line: Int) {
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
    private func installMouseMonitor() {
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
        refreshGutter()
    }

    /// Repositions the visible panel under the caret, hiding the panel or ghost
    /// when the caret scrolls or resizes out of view.
    private func repositionPanelIfNeeded() {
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
