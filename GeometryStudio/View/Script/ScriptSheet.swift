// The script sheet: the full script editor with Generate, Copy, Print and Run.

import AppKit
import SwiftUI

/// The script editor: the sketch written as commands, with Generate, Copy,
/// Print and Run. Running skips lines whose names are already in the sketch.
struct ScriptSheet: View {
    @Bindable var model: SketchModel

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var loaded = false
    @State private var report: String?
    @State private var reportIsError = false

    /// Creates the sheet for one sketch model.
    init(model: SketchModel) {
        _model = Bindable(wrappedValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Script View")
                    .font(.title3.weight(.semibold))
                Text("One command per line. Names already in the sketch are skipped, so Run only adds what is new.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)

            Divider()

            ScriptEditor(text: $text, onCancel: { dismiss() }) { source, caret in
                completionSuggestions(in: source, caret: caret)
            }
            .frame(maxWidth: .infinity, minHeight: 320, maxHeight: .infinity)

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

    /// Returns ranked completion suggestions for the script text at a caret.
    private func completionSuggestions(in source: String,
                                       caret: String.Index) -> [ScriptCompletionSuggestion] {
        guard let context = ScriptCompletion.context(in: source, caret: caret) else {
            return []
        }
        let objects = model.scriptCompletionObjects()
        let bindings = ScriptCompletion.bindings(in: source, before: caret)
        return ScriptCompletion.suggestions(for: context, objects: objects, bindings: bindings)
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
            .disabled(text.isEmpty)
            Button {
                printScript()
            } label: {
                Label("Print", systemImage: "printer")
            }
            .disabled(text.isEmpty)

            Spacer(minLength: 8)

            Text(verbatim: status.message)
                .font(.caption)
                .foregroundStyle(status.isError ? Color.red : Color.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            Button("Run") {
                runScript()
            }
            .keyboardShortcut(.return, modifiers: [.command])
            .help("Run the script (⌘⏎)")
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Done") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
        }
        .padding(12)
    }

    /// The last run's report, the snippet hint while placeholders remain, or
    /// the parse result and statement count while the text changes.
    private var status: (message: String, isError: Bool) {
        if let report {
            return (report, reportIsError)
        }
        if ScriptSnippet.hasPlaceholder(text) {
            return (String(localized: "Tab: next argument · Esc: finish"), false)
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

#Preview("Script View") {
    ScriptSheet(model: SketchModel.sample())
        .frame(width: 700, height: 560)
}
