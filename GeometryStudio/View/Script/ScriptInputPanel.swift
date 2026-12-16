// The floating script bar: its SwiftUI content, panel window and controller.

import AppKit
import SwiftUI

/// A floating command bar for typing a construction: one field, Return runs the
/// text, Escape closes it, and a link opens the full Script View.
struct ScriptInputPanel: View {
    let model: SketchModel
    @Binding var text: String
    var onClose: () -> Void
    var onOpenScript: () -> Void

    @State private var report: String?
    @State private var failed = false
    @State private var keyMonitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            commandRow
            statusRow
        }
        .padding(12)
        .frame(width: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(.quaternary, lineWidth: 1)
        }
        .onAppear {
            installKeyMonitor()
        }
        .onDisappear {
            removeKeyMonitor()
        }
        .onChange(of: text) { _, _ in
            // Editing after a failure clears the error; a success report stays.
            if failed {
                failed = false
                report = nil
            }
        }
    }

    /// The title row; the window server drags the panel when it is dragged.
    private var header: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 5)
                Text("Script")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .gesture(WindowDragGesture())
            .help("Drag to move")
            .accessibilityLabel("Move script bar")
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Close script input")
        }
    }

    /// The command field and its Run button.
    private var commandRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .foregroundStyle(.tint)
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text("A = (1, 2) · Line(A, B) · Circle(A, B)")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                ScriptEditor(text: $text, mode: .singleLine,
                             onSubmit: { runScript() },
                             onCancel: { onClose() },
                             accessibilityLabel: String(localized: "Script command")) { source, caret in
                    completionSuggestions(in: source, caret: caret)
                }
            }
            .frame(height: 24)
            Button("Run") {
                runScript()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(trimmed.isEmpty)
        }
    }

    /// Returns ranked completion suggestions for the bar text at a caret.
    private func completionSuggestions(in source: String,
                                       caret: String.Index) -> [ScriptCompletionSuggestion] {
        guard let context = ScriptCompletion.context(in: source, caret: caret) else {
            return []
        }
        let objects = model.scriptCompletionObjects()
        let bindings = ScriptCompletion.bindings(in: source, before: caret)
        return ScriptCompletion.suggestions(for: context, objects: objects, bindings: bindings)
    }

    /// The status line and the link to the full editor. The fixed height keeps
    /// the panel window from resizing as a message changes.
    private var statusRow: some View {
        HStack(spacing: 6) {
            Text(verbatim: statusText)
                .font(.caption)
                .foregroundStyle(failed ? Color.red : Color.secondary)
                .lineLimit(2)
                .frame(minHeight: 30, alignment: .topLeading)
            Spacer(minLength: 8)
            Button("Script View…") {
                onOpenScript()
            }
            .buttonStyle(.link)
            .font(.caption)
        }
    }

    /// The current input without surrounding whitespace.
    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The last run's report, the snippet hint while placeholders remain, or
    /// the key hint while the bar is fresh.
    private var statusText: String {
        if let report {
            return report
        }
        if ScriptSnippet.hasPlaceholder(text) {
            return String(localized: "Tab: next argument · Esc: finish")
        }
        return "Return runs · Esc closes"
    }

    /// Runs the typed text, clearing the field after it builds something so the
    /// next command can be typed at once; a failure keeps the text for fixing.
    private func runScript() {
        guard !trimmed.isEmpty else {
            return
        }
        if ScriptSnippet.hasPlaceholder(text) {
            report = String(localized: "Fill the highlighted arguments first")
            failed = true
            return
        }
        let result = model.runScript(text)
        if let error = result.error {
            report = error.localizedDescription
            failed = true
            return
        }
        failed = false
        if result.created.isEmpty {
            report = result.skipped > 0 ? "Already built · nothing new" : "Nothing to add"
            return
        }
        let count = result.created.count
        report = "Added \(count) object\(count == 1 ? "" : "s")"
        text = ""
    }

    /// Installs a local key monitor so Escape closes the bar while its floating
    /// panel is the key window; keys aimed at the document window pass through.
    private func installKeyMonitor() {
        guard keyMonitor == nil else {
            return
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53, NSApp.keyWindow?.isFloatingPanel == true else {
                return event
            }
            // The editor handles Escape itself so an open suggestion list
            // closes first and only the next Escape closes the bar.
            if ScriptEditor.isEditing(NSApp.keyWindow?.firstResponder) {
                return event
            }
            onClose()
            return nil
        }
    }

    /// Removes the key monitor so none outlives the panel.
    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }
}

/// A borderless floating panel that can still take keyboard focus for its text
/// field, which a plain borderless window cannot.
private final class ScriptPanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }
}

/// Owns the floating script bar as a child of the document window. The bar is a
/// real `NSPanel`, so dragging it is handled by the window server instead of
/// re-laying out a SwiftUI tree on every mouse move.
@MainActor
final class ScriptPanelController {
    private let panel: NSPanel

    /// Builds the panel around the bar content, sized to the content's own
    /// height and cleared so the material's rounded corners show through.
    init(model: SketchModel,
         text: Binding<String>,
         onOpenScript: @escaping () -> Void,
         onClose: @escaping () -> Void) {
        let content = ScriptInputPanel(model: model, text: text,
                                       onClose: onClose, onOpenScript: onOpenScript)
        let hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = [.intrinsicContentSize]
        let panel = ScriptPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 120),
                                styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered,
                                defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.contentView = hosting
        let fitting = hosting.fittingSize
        panel.setContentSize(NSSize(width: 560, height: max(fitting.height, 120)))
        self.panel = panel
    }

    /// Shows the panel centred near the top of `parent` and attaches it as a
    /// child, so it travels with the document window.
    func show(relativeTo parent: NSWindow?) {
        guard let parent else {
            return
        }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: parent.frame.midX - size.width / 2,
                                     y: parent.frame.maxY - 96 - size.height))
        if panel.parent == nil {
            parent.addChildWindow(panel, ordered: .above)
        }
        panel.makeKeyAndOrderFront(nil)
    }

    /// Orders the panel out and detaches it from its parent.
    func close() {
        panel.orderOut(nil)
        panel.parent?.removeChildWindow(panel)
    }
}

#Preview("Script Input") {
    ScriptInputPanel(model: SketchModel.sample(),
                     text: .constant("A = (1, 2)"),
                     onClose: {},
                     onOpenScript: {})
        .padding()
        .frame(width: 640, height: 220)
}
