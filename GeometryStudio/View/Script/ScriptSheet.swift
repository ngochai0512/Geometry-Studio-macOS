// The Script View window content and its standalone window controller.

import AppKit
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
    @State private var snippetActive = false
    @State private var recentCommands: [ScriptCommandID] = []
    private static let recentCommandLimit = 5

    /// Creates the script view for one sketch model and draft binding.
    init(model: SketchModel, text: Binding<String>, startsLoaded: Bool,
         onClose: (@MainActor () -> Void)? = nil) {
        _model = Bindable(wrappedValue: model)
        _text = text
        _loaded = State(initialValue: startsLoaded)
        self.onClose = onClose
    }

    var body: some View {
        VStack(spacing: 0) {
            ScriptEditor(text: $text,
                         onSnippetActivityChange: { snippetActive = $0 },
                         onAccept: { remember($0) }) { source, caret in
                completionSuggestions(in: source, caret: caret)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 320, maxHeight: .infinity)

            Divider()

            footer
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
        }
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
    }

    /// The action row: Generate, Copy, Print, the parse status, Run and Done.
    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                text = model.scriptText()
                report = "Script generated from the sketch"
                reportIsError = false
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

            Text(verbatim: status.message)
                .font(.caption)
                .foregroundStyle(status.isError ? Color.red : Color.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)

            Button("Run") {
                runScript()
            }
            .keyboardShortcut(.return, modifiers: [.command])
            .help("Run the script (⌘⏎)")
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Done") {
                close()
            }
        }
        .padding(12)
    }

    /// The last run's report, the snippet hint while placeholders remain, or
    /// the parse result and statement count while the text changes.
    private var status: (message: String, isError: Bool) {
        if let report {
            return (report, reportIsError)
        }
        if snippetActive {
            return (String(localized: "Tab: next argument · Esc: finish"), false)
        }
        if ScriptSnippet.hasPlaceholder(text) {
            return (String(localized: "Fill the highlighted arguments first"), false)
        }
        do {
            let count = try SketchScript.statements(in: text).count
            return ("\(count) statement\(count == 1 ? "" : "s")", false)
        } catch let error as SketchScript.ScriptError {
            return (error.localizedDescription, true)
        } catch {
            return ("The script could not be read", true)
        }
    }

    /// Runs the script, leaving the report in the footer and the status bar.
    private func runScript() {
        if ScriptSnippet.hasPlaceholder(text) {
            report = String(localized: "Fill the highlighted arguments first")
            reportIsError = true
            return
        }
        let result = model.runScript(text)
        if let error = result.error {
            report = error.localizedDescription
            reportIsError = true
            return
        }
        reportIsError = false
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
    }

    /// Prints the script through the standard print panel. The print panel is
    /// main-actor code, and this runs from a button action on the main thread.
    private func printScript() {
        let printed = MainActor.assumeIsolated {
            SketchPrinter.printScript(text)
        }
        report = printed ? "Printed the script" : "Printing cancelled"
        reportIsError = false
    }
}

/// Owns the standalone Script View window for one sketch. The window uses the
/// standard macOS title bar with close, minimize and zoom buttons, tears its
/// editor down when closed, and restores the in-memory draft when reopened.
@MainActor
final class ScriptWindowController: NSObject, NSWindowDelegate {
    private let model: SketchModel
    private var window: NSWindow?
    private var draft: String?
    private var hasContent = false

    /// Creates a controller for one sketch model.
    init(model: SketchModel) {
        self.model = model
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
                set: { [weak self] in self?.draft = $0 }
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
