// The AppKit text editor behind Script View, with completion keys and a
// suggestion panel anchored to the caret.

import AppKit
import SwiftUI

/// A one-shot request to move the editor caret to a script line.
struct ScriptJumpRequest: Equatable {
    let id = UUID()
    let line: Int

    /// Creates a jump request for a one-based line number.
    init(line: Int) {
        self.line = line
    }
}

/// A monospaced script editor that asks `completionProvider` for suggestions
/// as the user types and accepts them with Return, Tab or a click.
struct ScriptEditor: NSViewRepresentable {

    /// The padding between the text view's edge and its text container, and
    /// the container's own line-fragment inset. Shared with Script View so
    /// overlays align with the first character column.
    static let textInset = NSSize(width: 6, height: 6)
    static let textLineFragmentPadding: CGFloat = 5

    /// The script text, kept in sync with the text view.
    @Binding var text: String
    /// Whether completion suggestions are enabled in this editor.
    let suggestionsEnabled: Bool
    /// How completion suggestions are presented: popup list or inline ghost.
    let suggestionStyle: ScriptSuggestionStyle
    /// User-remappable completion and snippet keys.
    let keyBindings: [ScriptKeyAction: [ScriptKeyChord]]
    /// Live diagnostics underlined in the editor.
    let diagnostics: [SketchScript.Diagnostic]
    /// A request to jump to a diagnostic line.
    let jumpRequest: ScriptJumpRequest?
    /// Reports whether snippet placeholder navigation is active at the caret.
    let onSnippetActivityChange: (@MainActor (Bool) -> Void)?
    /// Reports the active snippet argument guide, such as "Argument 2 of 3 · point".
    let onSnippetGuideChange: (@MainActor (String?) -> Void)?
    /// Reports the caret's one-based line and column.
    let onCaretPositionChange: (@MainActor (Int, Int) -> Void)?
    /// Called after a suggestion is accepted, so the host can remember recency.
    let onAccept: (@MainActor (ScriptCompletionSuggestion) -> Void)?
    /// The accessibility label of the text view.
    let accessibilityLabel: String
    /// Returns ranked suggestions for the text and caret; empty hides the list.
    let completionProvider: @MainActor (String, String.Index) -> [ScriptCompletionSuggestion]

    /// Creates the editor bound to the script text and completion source.
    init(text: Binding<String>,
         suggestionsEnabled: Bool = true,
         suggestionStyle: ScriptSuggestionStyle = .popup,
         keyBindings: [ScriptKeyAction: [ScriptKeyChord]] = ScriptKeyAction.defaultBindings,
         diagnostics: [SketchScript.Diagnostic] = [],
         jumpRequest: ScriptJumpRequest? = nil,
         onSnippetActivityChange: (@MainActor (Bool) -> Void)? = nil,
         onSnippetGuideChange: (@MainActor (String?) -> Void)? = nil,
         onCaretPositionChange: (@MainActor (Int, Int) -> Void)? = nil,
         onAccept: (@MainActor (ScriptCompletionSuggestion) -> Void)? = nil,
         accessibilityLabel: String = String(localized: "Sketch script"),
         completionProvider: @escaping @MainActor (String, String.Index)
             -> [ScriptCompletionSuggestion]) {
        _text = text
        self.suggestionsEnabled = suggestionsEnabled
        self.suggestionStyle = suggestionStyle
        self.keyBindings = keyBindings
        self.diagnostics = diagnostics
        self.jumpRequest = jumpRequest
        self.onSnippetActivityChange = onSnippetActivityChange
        self.onSnippetGuideChange = onSnippetGuideChange
        self.onCaretPositionChange = onCaretPositionChange
        self.onAccept = onAccept
        self.accessibilityLabel = accessibilityLabel
        self.completionProvider = completionProvider
    }

    /// Creates the coordinator that owns the text view and suggestion panel.
    func makeCoordinator() -> ScriptEditorCoordinator {
        ScriptEditorCoordinator(self)
    }

    /// Builds the scroll view and text view.
    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = ScriptEditorScrollView()
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor

        let textView = ScriptCompletionTextView(frame: .zero)
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFontPanel = false
        textView.usesFindBar = true
        textView.font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize,
                                                    weight: .regular)
        textView.textColor = .labelColor
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.textContainerInset = Self.textInset
        textView.textContainer?.lineFragmentPadding = Self.textLineFragmentPadding
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: 0,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.string = text
        if !text.isEmpty {
            let location = ScriptSnippet.offsetAfterLeadingComments(in: text)
            textView.setSelectedRange(NSRange(location: location, length: 0))
        }
        textView.setAccessibilityLabel(accessibilityLabel)
        scrollView.documentView = textView
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        let ruler = ScriptLineNumberRulerView(scrollView: scrollView, textView: textView)
        scrollView.verticalRulerView = ruler
        ruler.refresh()

        context.coordinator.textView = textView
        textView.onTriggerCompletion = { [weak coordinator = context.coordinator] in
            coordinator?.triggerCompletion()
        }
        textView.onKeyEvent = { [weak coordinator = context.coordinator] event in
            coordinator?.handleKeyEvent(event) ?? false
        }
        textView.onAutoClose = { [weak coordinator = context.coordinator] typed, range in
            coordinator?.handleAutoClose(typed, replacementRange: range) ?? false
        }
        textView.onWindowChange = { [weak coordinator = context.coordinator] in
            coordinator?.windowDidChange()
        }
        textView.onResignKey = { [weak coordinator = context.coordinator] in
            coordinator?.hidePanel()
        }
        return scrollView
    }

    /// Keeps the text view in sync with text changed outside the editor.
    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? ScriptCompletionTextView else {
            return
        }
        context.coordinator.parent = self
        context.coordinator.applySettings(enabled: suggestionsEnabled,
                                          style: suggestionStyle)
        context.coordinator.applyKeyBindings(keyBindings)
        if textView.string != text {
            context.coordinator.setText(text)
        }
        context.coordinator.applyDiagnostics(diagnostics)
        context.coordinator.handleJump(jumpRequest)
        scrollView.tile()
        context.coordinator.focusIfNeeded()
        context.coordinator.reportCaretPosition()
    }

    /// Tears down the panel and observers when SwiftUI removes the editor.
    static func dismantleNSView(_ scrollView: NSScrollView,
                                coordinator: ScriptEditorCoordinator) {
        coordinator.tearDown()
    }
}

#Preview("Script editor") {
    @Previewable @State var text = "se"
    ScriptEditor(text: $text) { source, caret in
        guard let context = ScriptCompletion.context(in: source, caret: caret) else {
            return []
        }
        return ScriptCompletion.suggestions(for: context)
    }
    .frame(width: 520, height: 240)
}
