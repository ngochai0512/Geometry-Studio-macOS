// The AppKit text editor behind Script View, with completion keys and a
// suggestion panel anchored to the caret.

import AppKit
import SwiftUI

/// A monospaced script editor that asks `completionProvider` for suggestions
/// as the user types and accepts them with Return, Tab or a click.
struct ScriptEditor: NSViewRepresentable {

    /// The script text, kept in sync with the text view.
    @Binding var text: String
    /// Reports whether snippet placeholder navigation is active at the caret.
    let onSnippetActivityChange: (@MainActor (Bool) -> Void)?
    /// Called after a suggestion is accepted, so the host can remember recency.
    let onAccept: (@MainActor (ScriptCompletionSuggestion) -> Void)?
    /// The accessibility label of the text view.
    let accessibilityLabel: String
    /// Returns ranked suggestions for the text and caret; empty hides the list.
    let completionProvider: @MainActor (String, String.Index) -> [ScriptCompletionSuggestion]

    /// Creates the editor bound to the script text and completion source.
    init(text: Binding<String>,
         onSnippetActivityChange: (@MainActor (Bool) -> Void)? = nil,
         onAccept: (@MainActor (ScriptCompletionSuggestion) -> Void)? = nil,
         accessibilityLabel: String = String(localized: "Sketch script"),
         completionProvider: @escaping @MainActor (String, String.Index)
             -> [ScriptCompletionSuggestion]) {
        _text = text
        self.onSnippetActivityChange = onSnippetActivityChange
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
        textView.textContainerInset = NSSize(width: 6, height: 6)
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

        context.coordinator.textView = textView
        textView.onTriggerCompletion = { [weak coordinator = context.coordinator] in
            coordinator?.triggerCompletion()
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
        if textView.string != text {
            context.coordinator.setText(text)
        }
        scrollView.tile()
        context.coordinator.focusIfNeeded()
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
