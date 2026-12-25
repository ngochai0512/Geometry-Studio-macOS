// Coordinates the script editor: settings, key handling, auto-closing and
// teardown. Completion and highlighting live in the two extensions beside it.

import AppKit

/// Coordinates typing, selection, key commands and the suggestion panel.
@MainActor
final class ScriptEditorCoordinator: NSObject, NSTextViewDelegate {
    var parent: ScriptEditor
    weak var textView: ScriptCompletionTextView?
    let panel = ScriptCompletionPanelController()
    var suggestions: [ScriptCompletionSuggestion] = []
    var selectedIndex = 0
    var completionCaretOffset = -1
    var suggestionsEnabled: Bool
    var suggestionStyle: ScriptSuggestionStyle
    var keyBindings: [ScriptKeyAction: [ScriptKeyChord]]
    var diagnostics: [SketchScript.Diagnostic] = []
    var ghostSuggestion: ScriptCompletionSuggestion?
    var lastAnnouncedGhostTitle = ""
    var snippetSlotLabels: [String] = []
    var snippetSlotIndex = 0
    var lastJumpID: UUID?
    var isApplying = false
    var hasFocused = false
    var observedClipView: NSClipView?
    var observedWindow: NSWindow?
    var mouseMonitor: Any?
    var lastReportedSnippetActive: Bool?
    var lastReportedSnippetGuide: String?
    var pendingSnippetUpdate: (active: Bool, guide: String?)?
    var snippetActivityScheduled = false
    var pendingCaretPosition: (line: Int, column: Int)?
    var caretReportScheduled = false
    var lastReportedCaretLine: Int?
    var lastReportedCaretColumn: Int?
    var isTornDown = false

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
    func insertPair(open: String, close: String, range: NSRange,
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
    func clearGhost() {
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
}
