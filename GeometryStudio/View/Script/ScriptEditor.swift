// The AppKit text editor behind the script surfaces, with completion keys and
// a suggestion panel anchored to the caret.

import AppKit
import SwiftUI

/// A monospaced script editor that asks `completionProvider` for suggestions
/// as the user types and accepts them with Return, Tab or a click.
struct ScriptEditor: NSViewRepresentable {

    /// Whether the editor is a multi-line sheet or a single-line command bar.
    enum Mode: Equatable {
        case multiline
        case singleLine
    }

    /// The script text, kept in sync with the text view.
    @Binding var text: String
    /// The editing layout: multi-line in Script View, one line in the bar.
    let mode: Mode
    /// Called when Return is pressed with no completion list open.
    let onSubmit: (@MainActor () -> Void)?
    /// Called when Escape is pressed with no completion list open.
    let onCancel: (@MainActor () -> Void)?
    /// The accessibility label of the text view.
    let accessibilityLabel: String
    /// Returns ranked suggestions for the text and caret; empty hides the list.
    let completionProvider: @MainActor (String, String.Index) -> [ScriptCompletionSuggestion]

    /// Creates the editor bound to the script text and completion source.
    init(text: Binding<String>,
         mode: Mode = .multiline,
         onSubmit: (@MainActor () -> Void)? = nil,
         onCancel: (@MainActor () -> Void)? = nil,
         accessibilityLabel: String = String(localized: "Sketch script"),
         completionProvider: @escaping @MainActor (String, String.Index)
             -> [ScriptCompletionSuggestion]) {
        _text = text
        self.mode = mode
        self.onSubmit = onSubmit
        self.onCancel = onCancel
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
        scrollView.isSingleLine = mode == .singleLine
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        if mode == .singleLine {
            scrollView.hasVerticalScroller = false
            scrollView.hasHorizontalScroller = false
            scrollView.drawsBackground = false
            scrollView.backgroundColor = .clear
        } else {
            scrollView.hasVerticalScroller = true
            scrollView.drawsBackground = true
            scrollView.backgroundColor = .textBackgroundColor
        }

        let textView = ScriptCompletionTextView(frame: .zero)
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFontPanel = false
        textView.usesFindBar = mode == .multiline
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
        if mode == .singleLine {
            textView.textContainerInset = NSSize(width: 1, height: 3)
            textView.isVerticallyResizable = false
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            textView.textContainer?.widthTracksTextView = false
            textView.textContainer?.containerSize = NSSize(
                width: CGFloat.greatestFiniteMagnitude,
                height: CGFloat.greatestFiniteMagnitude
            )
            textView.maxSize = NSSize(
                width: CGFloat.greatestFiniteMagnitude,
                height: CGFloat.greatestFiniteMagnitude
            )
        } else {
            textView.textContainerInset = NSSize(width: 6, height: 6)
            textView.isVerticallyResizable = true
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            textView.textContainer?.widthTracksTextView = true
            textView.textContainer?.containerSize = NSSize(
                width: 0,
                height: CGFloat.greatestFiniteMagnitude
            )
        }
        textView.string = text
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

    /// Reports whether a responder is the script editor's text view.
    static func isEditing(_ responder: NSResponder?) -> Bool {
        responder is ScriptCompletionTextView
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
