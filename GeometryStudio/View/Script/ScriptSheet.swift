// The Script View window content and its standalone window controller.

import AppKit
import Combine
import SwiftUI

/// The script editor: the sketch written as commands, with Generate, Copy,
/// Print and Run. Running skips lines whose names are already in the sketch.
struct ScriptSheet: View {
    @Bindable var model: SketchModel
    /// The script text, owned by the window controller so a closed window does
    /// not discard the draft.
    @Binding var text: String
    /// Closes the standalone window; nil falls back to the environment's dismiss.
    var onClose: (@MainActor () -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var loaded: Bool
    @State private var report: String?
    @State private var reportIsError = false
    @State private var reportLine: Int?
    @State private var snippetActive = false
    @State private var snippetGuide: String?
    @State private var caretLine = 1
    @State private var caretColumn = 1
    @State private var recentCommands: [ScriptCommandID] = AppPreferences.recentScriptCommands()
    @State private var keyBindings: [ScriptKeyAction: [ScriptKeyChord]] = AppPreferences.scriptKeyBindings()
    @State private var jumpRequest: ScriptJumpRequest?
    @State private var showsGenerateConfirm = false
    @State private var pendingGenerateText = ""
    @State private var showsRunConfirm = false
    @AppStorage(AppPreferences.Keys.scriptSuggestionsEnabled) private var suggestionsEnabled = true
    @AppStorage(AppPreferences.Keys.scriptSuggestionStyle) private var suggestionStyle: ScriptSuggestionStyle = .popup
    @AppStorage(AppPreferences.Keys.scriptHintSeen) private var completionHintSeen = false
    private static let recentCommandLimit = 5

    private enum StatusTone {
        case normal
        case error
    }

    private struct StatusInfo {
        let message: String
        let tone: StatusTone
        let line: Int?
    }

    /// Creates the script view for one sketch model and draft binding.
    init(model: SketchModel, text: Binding<String>, startsLoaded: Bool,
         onClose: (@MainActor () -> Void)? = nil) {
        _model = Bindable(wrappedValue: model)
        _text = text
        _loaded = State(initialValue: startsLoaded)
        self.onClose = onClose
    }

    var body: some View {
        let diagnostics = currentDiagnostics
        VStack(spacing: 0) {
            ScriptEditor(text: $text,
                         suggestionsEnabled: suggestionsEnabled,
                         suggestionStyle: suggestionStyle,
                         keyBindings: keyBindings,
                         diagnostics: diagnostics,
                         jumpRequest: jumpRequest,
                         onSnippetActivityChange: { snippetActive = $0 },
                         onSnippetGuideChange: { snippetGuide = $0 },
                         onCaretPositionChange: { line, column in
                             caretLine = line
                             caretColumn = column
                         },
                         onAccept: { suggestion in
                             completionHintSeen = true
                             remember(suggestion)
                         }) { source, caret in
                completionSuggestions(in: source, caret: caret)
            }
            .overlay(alignment: .topLeading) {
                if showsFirstHint {
                    firstUseHint
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 320, maxHeight: .infinity)

            Divider()

            footer(diagnostics: diagnostics)
        }
        .frame(minWidth: 640, minHeight: 520)
        .onAppear {
            if !loaded {
                text = model.scriptText()
                loaded = true
            }
        }
        .onChange(of: text) { _, _ in
            report = nil
            reportIsError = false
            reportLine = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .scriptKeyBindingsChanged)) { _ in
            keyBindings = AppPreferences.scriptKeyBindings()
        }
        .alert("Replace Script?", isPresented: $showsGenerateConfirm) {
            Button("Replace", role: .destructive) {
                applyGenerate(pendingGenerateText)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Generate replaces the current draft in the editor. This cannot be undone.")
        }
        .alert("Run Script?", isPresented: $showsRunConfirm) {
            Button("Run") {
                performRun()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: runWarningMessage)
        }
    }

    /// Existing sketch labels mapped to their script products for diagnostics.
    private var existingScriptObjects: [String: ScriptProduct] {
        var result: [String: ScriptProduct] = [:]
        for object in model.objects where !object.label.isEmpty && result[object.label] == nil {
            result[object.label] = ScriptCompletion.product(for: object.kind)
        }
        return result
    }

    /// Live syntax, type, count, name and duplicate diagnostics.
    private var currentDiagnostics: [SketchScript.Diagnostic] {
        SketchScript.diagnostics(in: text, existing: existingScriptObjects)
    }

    /// Shows the short completion hint until the first suggestion is accepted.
    private var showsFirstHint: Bool {
        text.isEmpty && suggestionsEnabled && !completionHintSeen
    }

    /// Leading inset of the editor's first character column, measured from
    /// the gutter width plus the text inset and line-fragment padding.
    private var hintTextLeading: CGFloat {
        let lines = max(1, ScriptSyntax.lineStarts(in: text).count)
        return ScriptLineNumberRulerView.thickness(forLineCount: lines)
            + ScriptEditor.textInset.width + ScriptEditor.textLineFragmentPadding
    }

    /// First-use guidance shown over an empty editor.
    private var firstUseHint: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Type “se” to complete Segment · ↑↓ browse · Tab accept")
            Text("Press ⌃Space or ⌥Esc for suggestions on demand.")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.leading, hintTextLeading)
        .padding(.top, ScriptEditor.textInset.height + 4)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    /// Closes the standalone window, or dismisses the environment presentation
    /// when no close handler was supplied.
    private func close() {
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }

    /// Returns ranked completion suggestions for the script text at a caret.
    private func completionSuggestions(in source: String,
                                       caret: String.Index) -> [ScriptCompletionSuggestion] {
        guard let context = ScriptCompletion.context(in: source, caret: caret) else {
            return []
        }
        let objects = model.scriptCompletionObjects()
        let bindings = ScriptCompletion.bindings(in: source, before: caret)
        return ScriptCompletion.suggestions(for: context, objects: objects,
                                            bindings: bindings, recent: recentCommands)
    }

    /// Remembers an accepted command so it wins later prefix ties.
    private func remember(_ suggestion: ScriptCompletionSuggestion) {
        guard case .command(let id) = suggestion.kind else {
            return
        }
        recentCommands.removeAll { $0 == id }
        recentCommands.insert(id, at: 0)
        if recentCommands.count > Self.recentCommandLimit {
            recentCommands.removeLast(recentCommands.count - Self.recentCommandLimit)
        }
        AppPreferences.saveRecentScriptCommands(recentCommands)
    }

    /// Asks before replacing a non-empty draft, otherwise generates at once.
    private func requestGenerate() {
        let generated = model.scriptText()
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text == generated {
            applyGenerate(generated)
        } else {
            pendingGenerateText = generated
            showsGenerateConfirm = true
        }
    }

    /// Replaces the editor with a generated script and reports it.
    private func applyGenerate(_ generated: String) {
        text = generated
        report = "Script generated from the sketch"
        reportIsError = false
        reportLine = nil
    }

    /// The footer: file and print actions with Run and Done on the first row,
    /// then the parse status and caret position on a second row so long
    /// diagnostics have room to wrap.
    private func footer(diagnostics: [SketchScript.Diagnostic]) -> some View {
        let info = status(diagnostics: diagnostics)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    requestGenerate()
                } label: {
                    Label("Generate", systemImage: "wand.and.stars")
                }
                .help("Replace the editor with a script of the current sketch")
                Button {
                    copyScript()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .disabled(text.isEmpty || ScriptSnippet.hasPlaceholder(text))
                .help(Text(verbatim: String(localized: "Fill the highlighted arguments first")))
                Button {
                    printScript()
                } label: {
                    Label("Print", systemImage: "printer")
                }
                .disabled(text.isEmpty || ScriptSnippet.hasPlaceholder(text))
                .help(Text(verbatim: String(localized: "Fill the highlighted arguments first")))

                Spacer(minLength: 8)

                Button("Run") {
                    requestRun(diagnostics: diagnostics)
                }
                .keyboardShortcut(.return, modifiers: [.command])
                .help("Run the script (⌘⏎)")
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || diagnostics.contains { $0.severity == .error })
                Button("Done") {
                    close()
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                statusLabel(info)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                Text(verbatim: String(format: String(localized: "Ln %lld, Col %lld"),
                                      caretLine, caretColumn))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(12)
    }

    /// Renders the footer status and makes an error with a line clickable.
    @ViewBuilder
    private func statusLabel(_ status: StatusInfo) -> some View {
        let color: Color = status.tone == .error ? .red : .secondary
        if let line = status.line {
            Button {
                jumpRequest = ScriptJumpRequest(line: line)
            } label: {
                Text(verbatim: status.message)
                    .font(.caption)
                    .foregroundStyle(color)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .help(Text(verbatim: String(format: String(localized: "Show line %lld"),
                                        line)))
        } else {
            Text(verbatim: status.message)
                .font(.caption)
                .foregroundStyle(color)
                .lineLimit(2)
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The last report, the first diagnostic error, snippet guide, placeholder
    /// notice, or the statement count while the text changes.
    private func status(diagnostics: [SketchScript.Diagnostic]) -> StatusInfo {
        if let report {
            return StatusInfo(message: report,
                              tone: reportIsError ? .error : .normal,
                              line: reportLine)
        }
        if let error = diagnostics.first(where: { $0.severity == .error }) {
            return StatusInfo(message: error.displayMessage,
                              tone: .error,
                              line: error.line > 0 ? error.line : nil)
        }
        if snippetActive {
            if let snippetGuide {
                let suffix = String(localized: "Tab: next · Esc: finish")
                return StatusInfo(message: "\(snippetGuide) · \(suffix)",
                                  tone: .normal, line: nil)
            }
            return StatusInfo(message: String(localized: "Tab: next argument · Esc: finish"),
                              tone: .normal, line: nil)
        }
        if ScriptSnippet.hasPlaceholder(text) {
            return StatusInfo(message: String(localized: "Fill the highlighted arguments first"),
                              tone: .normal, line: nil)
        }
        do {
            let count = try SketchScript.statements(in: text).count
            return StatusInfo(message: "\(count) statement\(count == 1 ? "" : "s")",
                              tone: .normal, line: nil)
        } catch let error as SketchScript.ScriptError {
            return StatusInfo(message: error.localizedDescription,
                              tone: .error,
                              line: error.line > 0 ? error.line : nil)
        } catch {
            return StatusInfo(message: "The script could not be read",
                              tone: .error, line: nil)
        }
    }

    /// Message for the pre-run warning about names already in the sketch.
    private var runWarningMessage: String {
        let warnings = currentDiagnostics.filter { $0.severity == .warning }
        let lines = warnings.prefix(5).map(\.displayMessage).joined(separator: "\n")
        let more = warnings.count > 5 ? "\n…" : ""
        let prompt = String(localized: "These lines already exist in the sketch and will be skipped. Run anyway?")
        return lines.isEmpty ? prompt : "\(lines)\(more)\n\n\(prompt)"
    }

    /// Runs immediately unless existing names need confirmation first.
    private func requestRun(diagnostics: [SketchScript.Diagnostic]) {
        if ScriptSnippet.hasPlaceholder(text) {
            reportRunError(String(localized: "Fill the highlighted arguments first"), line: nil)
            return
        }
        if let error = diagnostics.first(where: { $0.severity == .error }) {
            reportRunError(error.displayMessage, line: error.line > 0 ? error.line : nil)
            return
        }
        if diagnostics.contains(where: { $0.severity == .warning }) {
            showsRunConfirm = true
            return
        }
        performRun()
    }

    /// Sets a failed run report, including its line when known.
    private func reportRunError(_ message: String, line: Int?) {
        report = message
        reportIsError = true
        reportLine = line
    }

    /// Runs the script, leaving the report in the footer and the status bar.
    private func performRun() {
        if ScriptSnippet.hasPlaceholder(text) {
            reportRunError(String(localized: "Fill the highlighted arguments first"), line: nil)
            return
        }
        let result = model.runScript(text)
        if let error = result.error {
            reportRunError(error.localizedDescription,
                           line: error.line > 0 ? error.line : nil)
            return
        }
        reportIsError = false
        reportLine = nil
        if result.created.isEmpty {
            report = result.skipped > 0
                ? "Already built · \(result.skipped) skipped"
                : "Nothing to add"
            return
        }
        let added = "Added \(result.created.count) object\(result.created.count == 1 ? "" : "s")"
        report = result.skipped > 0 ? "\(added) · \(result.skipped) skipped" : added
    }

    /// Copies the script to the clipboard.
    private func copyScript() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        report = "Copied the script"
        reportIsError = false
        reportLine = nil
    }

    /// Prints the script through the standard print panel. The print panel is
    /// main-actor code, and this runs from a button action on the main thread.
    private func printScript() {
        let printed = MainActor.assumeIsolated {
            SketchPrinter.printScript(text)
        }
        report = printed ? "Printed the script" : "Printing cancelled"
        reportIsError = false
        reportLine = nil
    }
}

/// Owns the standalone Script View window for one sketch. The window uses the
/// standard macOS title bar with close, minimize and zoom buttons, tears its
/// editor down when closed, and restores the in-memory draft when reopened.
@MainActor
final class ScriptWindowController: NSObject, NSWindowDelegate {
    private let model: SketchModel
    private let draftKey: String?
    private var window: NSWindow?
    private var draft: String?
    private var hasContent = false

    /// Creates a controller for one sketch model and optional document
    /// identity used to restore the saved draft across launches.
    init(model: SketchModel, draftKey: String? = nil) {
        self.model = model
        self.draftKey = draftKey
        if let draftKey {
            draft = AppPreferences.scriptDraft(for: draftKey)
        }
        super.init()
    }

    /// Shows the window, focusing an open one or restoring a closed draft.
    func show() {
        let window = self.window ?? makeWindow()
        if window.isVisible || window.isMiniaturized {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
            return
        }
        if !hasContent {
            let binding = Binding<String>(
                get: { [weak self] in self?.draft ?? "" },
                set: { [weak self] in
                    self?.draft = $0
                    if let key = self?.draftKey {
                        AppPreferences.saveScriptDraft($0, for: key)
                    }
                }
            )
            let content = ScriptSheet(
                model: model,
                text: binding,
                startsLoaded: draft != nil
            ) { [weak self] in
                self?.window?.close()
            }
            window.contentView = NSHostingView(rootView: content)
            hasContent = true
        }
        window.makeKeyAndOrderFront(nil)
    }

    /// Closes the window if it exists.
    func close() {
        window?.close()
    }

    /// Releases the hosting view and editor resources when the window closes.
    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        hasContent = false
    }

    /// Builds the standard titled window the first time it is needed.
    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "Script View")
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 640, height: 520)
        window.tabbingMode = .disallowed
        window.delegate = self
        window.center()
        _ = window.setFrameAutosaveName("ScriptViewWindow")
        self.window = window
        return window
    }
}

#Preview("Script View") {
    @Previewable @State var text = ""
    ScriptSheet(model: SketchModel.sample(), text: $text, startsLoaded: false)
        .frame(width: 700, height: 560)
}
