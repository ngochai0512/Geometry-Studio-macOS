// Modal sheets and the floating command palette.

import AppKit
import SwiftUI

// The modal cards ContentView presents. Each owns its chrome and validation;
// the values themselves stay in ContentView as bindings so reopening a sheet
// keeps the last entry, as it did when the forms were inline.

struct AddTextSheet: View {
    @Binding var text: String
    var insertableNames: [String] = []
    var onAdd: (String) -> Void

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Caption", text: $text, axis: .vertical)
                        .lineLimit(4...8)
                        .accessibilityLabel("Caption")
                    Menu("Insert Value") {
                        ForEach(insertableNames, id: \.self) { name in
                            Button(name) {
                                if !text.isEmpty, !text.hasSuffix(" ") {
                                    text += " "
                                }
                                text += "{{\(name)}}"
                            }
                        }
                    }
                    .disabled(insertableNames.isEmpty)
                } header: {
                    Label("Add Text", systemImage: "textformat")
                } footer: {
                    Text("Captions are objects on the canvas. They can be selected, moved and styled just like geometry.")
                    Text("Insert Value writes a {{name}} token, so the embedded value stays live as the sketch changes.")
                }
            }
            .formStyle(.grouped)

            SheetFooter("Add", isEnabled: !trimmedText.isEmpty) { onAdd(trimmedText) }
        }
        .frame(minWidth: 420, minHeight: 240)
    }
}

struct FunctionSheet: View {
    @Binding var text: String
    var onPlot: (String) -> Void

    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("f(x) =", text: $text)
                        .textFieldStyle(.bordered)
                        .textInputBorderShape(.roundedRectangle)
                        .font(.system(.body, design: .monospaced))
                        .focused($fieldFocused)
                } header: {
                    Label("Plot a Function", systemImage: "function")
                } footer: {
                    Text("Type an expression in x. Examples: sin(x), sin x, 2x + 1, x^2 - 2, 3cos(2x) + 1. Plots use radians.")
                }
            }
            .formStyle(.grouped)

            SheetFooter("Plot", isEnabled: Expression(text) != nil) { onPlot(text) }
        }
        .frame(minWidth: 420, minHeight: 240)
        .onAppear {
            fieldFocused = true
        }
    }
}

struct CalculationSheet: View {
    @Binding var text: String
    /// Measurement labels with spaces turned into underscores.
    var names: [String]
    var onAdd: (String) -> Void

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("expression", text: $text)
                        .textFieldStyle(.bordered)
                        .textInputBorderShape(.roundedRectangle)
                        .font(.system(.body, design: .monospaced))
                } header: {
                    Label("Calculate", systemImage: "function")
                } footer: {
                    Text("Use measurement names (spaces become underscores), numbers, + − × ÷, ^ and functions such as sqrt, sin and cos.")
                }

                if !names.isEmpty {
                    Section("Measurements") {
                        FlowChips(items: names) { name in
                            if !text.isEmpty && !text.hasSuffix(" ") && !text.hasSuffix("(") {
                                text += " "
                            }
                            text += name
                        }
                    }
                }
            }
            .formStyle(.grouped)

            SheetFooter("Add", isEnabled: !trimmedText.isEmpty) { onAdd(text) }
        }
        .frame(minWidth: 420, minHeight: 240)
    }
}

struct CircleRadiusSheet: View {
    @Binding var radius: Double
    var centerName: String?
    var unit: String
    var onConstruct: (Double) -> Void

    private var isValid: Bool {
        centerName != nil && radius.isFinite && radius > 0
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if let centerName {
                        LabeledContent("Center") {
                            Text(verbatim: centerName)
                                .foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Radius") {
                        HStack(spacing: 6) {
                            TextField("Radius", value: $radius, format: .number)
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .frame(minWidth: 80)
                            Text(verbatim: unit)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Label("Circle by Radius", systemImage: "circle")
                } footer: {
                    if centerName == nil {
                        Text("Select a center point first.")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Draw a circle with a fixed radius around the selected point.")
                    }
                }
            }
            .formStyle(.grouped)

            SheetFooter("Create", isEnabled: isValid) { onConstruct(radius) }
        }
        .frame(minWidth: 420, minHeight: 240)
    }
}

// MARK: - Onboarding, palette and history

private let welcomeTips: [(String, String)] = [
    ("hand.draw", String(localized: "Drag a free point and every construction follows")),
    ("cursorarrow.click.2", String(localized: "Shift-click adds to the selection; drag on empty space to marquee")),
    ("character.cursor.ibeam", String(localized: "Double-click a free point to type its coordinates, or a label to rename it")),
    ("command", String(localized: "⌘K opens the command palette; ⌘D duplicates the selection")),
    ("ruler", String(localized: "Select regions and paths to see area and perimeter in the status bar"))
]

struct WelcomeSheet: View {
    var isFirstRun: Bool
    var onTemplate: (SketchTemplate) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "compass.drawing")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            Text(verbatim: isFirstRun
                 ? String(localized: "Welcome to Geometry Studio")
                 : String(localized: "Tips and Shortcuts"))
                .font(.system(.title2, design: .rounded, weight: .semibold))
            Text("Construct points, lines, circles and polygons, then drag a free point to see the whole construction update.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 430)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(welcomeTips.indices, id: \.self) { index in
                    Label {
                        Text(verbatim: welcomeTips[index].1)
                    } icon: {
                        Image(systemName: welcomeTips[index].0)
                            .foregroundStyle(.tint)
                    }
                    .font(.subheadline)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )

            HStack(spacing: 10) {
                Spacer()
                Button("Start with a Triangle") {
                    onTemplate(.triangle)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                Button("Done") {
                    dismiss()
                }
            }
        }
        .padding(24)
        .frame(minWidth: 520)
    }
}

/// One command palette entry.
struct PaletteCommand: Identifiable {
    let id = UUID()
    var title: String
    var category: String
    var symbol: String
    var shortcut: String = ""
    var action: () -> Void
}

/// A floating command palette: fuzzy search, arrow keys, a highlighted row and
/// a Recent section, rather than a modal list of every command.
struct CommandPalettePanel: View {
    var commands: [PaletteCommand]
    @Binding var recents: [String]
    var onClose: () -> Void

    @State private var query = ""
    @State private var selectedIndex = 0
    @State private var visible: [PaletteRow] = []
    @State private var keyMonitor: Any?
    @FocusState private var searchFocused: Bool

    private struct PaletteRow: Identifiable {
        let id: String
        let command: PaletteCommand
        let section: String
    }

    /// Rebuilds the visible rows after the query or recents change, keeping the
    /// highlight inside the list by clamping it to the last row or to 0.
    private func refreshRows() {
        visible = computeRows()
        if selectedIndex >= visible.count {
            selectedIndex = max(0, visible.count - 1)
        }
    }

    /// Picks the rows for the current query: recents first when it is empty,
    /// otherwise fuzzy-scored titles, with category matches worth 6 points less and
    /// equal scores ordered alphabetically.
    private func computeRows() -> [PaletteRow] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            // Recent commands lead, each matched back to its live command.
            var result: [PaletteRow] = []
            for title in recents {
                if let command = commands.first(where: { $0.title == title }) {
                    result.append(PaletteRow(id: "recent-\(command.id)", command: command,
                                             section: "Recent"))
                }
            }
            let recentTitles = Set(result.map(\.command.title))
            for command in commands where !recentTitles.contains(command.title) {
                result.append(PaletteRow(id: "\(command.id)", command: command,
                                         section: "All Commands"))
            }
            return result
        }
        // Score every title, falling back to a category match.
        var scored: [(PaletteCommand, Int)] = []
        for command in commands {
            let score = fuzzyScore(command.title, needle: trimmed)
                ?? fuzzyScore(command.category, needle: trimmed).map { $0 - 6 }
            if let score {
                scored.append((command, score))
            }
        }
        // Best score first; equal scores read alphabetically.
        return scored
            .sorted {
                $0.1 == $1.1 ? $0.0.title < $1.0.title : $0.1 > $1.1
            }
            .map {
                PaletteRow(id: "\($0.0.id)", command: $0.0,
                           section: "Results")
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search commands", text: $query)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .focused($searchFocused)
                Text("esc")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }
            .padding(12)

            Divider()

            if visible.isEmpty {
                Text("No commands match.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(28)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(visible.enumerated()), id: \.element.id) { index, row in
                                if index == 0 || visible[index - 1].section != row.section {
                                    Text(verbatim: row.section)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.top, 8)
                                        .padding(.bottom, 2)
                                }
                                paletteRow(row, index: index)
                                    .id(row.id)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(maxHeight: 360)
                    .onChange(of: selectedIndex) { _, index in
                        guard visible.indices.contains(index) else {
                            return
                        }
                        proxy.scrollTo(visible[index].id)
                    }
                }
            }

            Divider()

            HStack {
                Text("↑↓ to move   ↵ to run")
                Spacer()
                Text("\(visible.count) results")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .frame(width: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(.quaternary, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.28), radius: 26, y: 12)
        .onAppear {
            refreshRows()
            searchFocused = true
            installKeyMonitor()
        }
        .onDisappear {
            if let monitor = keyMonitor {
                NSEvent.removeMonitor(monitor)
            }
            keyMonitor = nil
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
            refreshRows()
        }
    }

    /// Draws one palette row as a button showing its symbol, title, shortcut and
    /// category, tinted with the accent colour when highlighted.
    private func paletteRow(_ row: PaletteRow, index: Int) -> some View {
        Button {
            run(row.command)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: row.command.symbol)
                    .foregroundStyle(.tint)
                    .frame(width: 18)
                Text(verbatim: row.command.title)
                    .foregroundStyle(.primary)
                Spacer(minLength: 12)
                if !row.command.shortcut.isEmpty {
                    Text(verbatim: row.command.shortcut)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: row.command.category)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(index == selectedIndex ? Color.accentColor.opacity(0.18)
                        : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                selectedIndex = index
            }
        }
        .padding(.horizontal, 6)
    }

    /// Installs the local key monitor: Escape closes, ↓↑ move the highlight and
    /// Return runs the row. Those keys are swallowed so the search field never
    /// sees them.
    private func installKeyMonitor() {
        guard keyMonitor == nil else {
            return
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch event.keyCode {
            case 53:
                onClose()
                return nil
            case 125:
                moveSelection(1)
                return nil
            case 126:
                moveSelection(-1)
                return nil
            case 36, 76:
                runSelected()
                return nil
            default:
                return event
            }
        }
    }

    /// Moves the highlight by `delta` rows, clamped to the visible range so the
    /// list does not wrap and an empty list is left alone.
    private func moveSelection(_ delta: Int) {
        guard !visible.isEmpty else {
            return
        }
        selectedIndex = min(max(selectedIndex + delta, 0), visible.count - 1)
    }

    /// Runs the highlighted command, doing nothing when the list is empty or the
    /// index is stale.
    private func runSelected() {
        guard visible.indices.contains(selectedIndex) else {
            return
        }
        run(visible[selectedIndex].command)
    }

    /// Runs a command and moves it to the front of the recents, keeping 6 entries.
    /// The panel closes first so a sheet it opens appears in front of a shut palette.
    private func run(_ command: PaletteCommand) {
        // Move the command to the front of the recent list.
        recents.removeAll { $0 == command.title }
        recents.insert(command.title, at: 0)
        if recents.count > 6 {
            recents.removeLast(recents.count - 6)
        }
        onClose()
        // Let the panel close before a command opens another sheet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            command.action()
        }
    }

    /// Scores a fuzzy subsequence match between a title and the typed needle.
    /// Each character scores 1, a word-start match adds 5, an adjacent run adds 3,
    /// and shorter text earns up to 12 extra points; nil means no match in order.
    private func fuzzyScore(_ text: String, needle: String) -> Int? {
        guard !needle.isEmpty else {
            return 0
        }
        let haystack = text.lowercased()
        let query = needle.lowercased()
        var score = 0
        var cursor = haystack.startIndex
        var previous: String.Index?
        for character in query {
            guard let found = haystack[cursor...].firstIndex(of: character) else {
                return nil
            }
            score += 1
            if found == haystack.startIndex
                || haystack[haystack.index(before: found)] == " " {
                score += 5
            }
            if let previous, haystack.index(after: previous) == found {
                score += 3
            }
            previous = found
            cursor = haystack.index(after: found)
        }
        return score + max(0, 12 - haystack.count / 5)
    }
}

struct UndoHistorySheet: View {
    let model: SketchModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Undo History")
                    .font(.title3.weight(.semibold))
                Text("Choose a step to return to. Steps after it can be redone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)

            Divider()

            List {
                historyRow(index: 0, title: "Initial State")
                ForEach(Array(model.undoHistory.enumerated()), id: \.element.id) { index, entry in
                    historyRow(index: index + 1, title: entry.name)
                }
            }
            .listStyle(.inset)

            SheetFooter("Done") {}
        }
        .frame(minWidth: 440, minHeight: 420)
    }

    /// Draws one undo-history row, tinted and dotted when it is the current step,
    /// and disabled for later steps unless a redo exists.
    private func historyRow(index: Int, title: String) -> some View {
        let current = index == model.undoHistoryIndex
        return Button {
            model.travelHistory(to: index)
            dismiss()
        } label: {
            HStack(spacing: 8) {
                Text("\(index)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 22, alignment: .trailing)
                Text(verbatim: title)
                    .foregroundStyle(current ? Color.primary : Color.secondary)
                Spacer()
                if current {
                    Image(systemName: "smallcircle.filled.circle")
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Current state")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(index > model.undoHistoryIndex && !model.canRedo)
    }
}

struct ProtocolSheet: View {
    var steps: [String]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            if steps.isEmpty {
                Text("No construction steps yet.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1).")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 24, alignment: .trailing)
                        Text(verbatim: step)
                            .textSelection(.enabled)
                    }
                }
            }

            Divider()

            HStack(spacing: 10) {
                Button {
                    copySteps()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .disabled(steps.isEmpty)
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(minWidth: 560, minHeight: 420)
    }

    /// Copies the protocol to the clipboard as numbered lines joined by newlines.
    private func copySteps() {
        let text = steps.enumerated()
            .map { "\($0.offset + 1). \($0.element)" }
            .joined(separator: "\n")
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}

/// Manages saved construction tools: name a selection, save it, then apply it.
struct CustomToolsSheet: View {
    @Bindable var model: SketchModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    /// Creates the toolbox for one sketch model.
    init(model: SketchModel) {
        _model = Bindable(wrappedValue: model)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Tool name", text: $name)
                        .textFieldStyle(.roundedBorder)
                    Button("Save Selection as Tool") {
                        if model.createCustomTool(named: trimmedName) {
                            name = ""
                        }
                    }
                    .disabled(!model.canCreateCustomTool || trimmedName.isEmpty)
                } header: {
                    Label("Save a Tool", systemImage: "hammer")
                } footer: {
                    Text("Select the construction you want to reuse; its free points become the tool's inputs. Apply it by selecting one point per input.")
                }

                Section("Tools") {
                    if model.customTools.isEmpty {
                        Text("No saved tools yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.customTools) { tool in
                            toolRow(tool)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Group {
                    if model.customTools.count == 1 {
                        Text("1 tool")
                    } else {
                        Text("\(model.customTools.count) tools")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 480, minHeight: 420)
    }

    /// One toolbox row: name, inputs, and Apply/Delete.
    @ViewBuilder
    private func toolRow(_ tool: CustomTool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: tool.name)
                    .font(.headline)
                Text(verbatim: inputSummary(tool))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Apply") {
                if model.applyCustomTool(tool.id) {
                    dismiss()
                }
            }
            .disabled(!model.canApplyCustomTool(tool))
            Button(role: .destructive) {
                model.deleteCustomTool(tool.id)
            } label: {
                Image(systemName: "trash")
            }
            .accessibilityLabel("Delete \(tool.name)")
            .help("Delete this tool")
        }
    }

    /// "2 inputs: A, B", or just the count when no input has a name.
    private func inputSummary(_ tool: CustomTool) -> String {
        let names = tool.inputs.map(\.name).joined(separator: ", ")
        let count = tool.inputs.count
        return "\(count) input\(count == 1 ? "" : "s")\(names.isEmpty ? "" : ": \(names)")"
    }
}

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
            if NSApp.keyWindow?.firstResponder is ScriptCompletionTextView {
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

/// The Cancel/confirm pair every sheet closes with.
private struct SheetFooter: View {
    var title: String
    var isEnabled: Bool
    var action: () -> Void

    @Environment(\.dismiss) private var dismiss

    /// Creates the footer for a sheet; `isEnabled` defaults to true, so the confirm
    /// button starts active when the sheet has nothing to validate.
    init(_ title: String, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(title) {
                    action()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isEnabled)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
    }
}

#Preview("Add Text") {
    AddTextSheet(text: .constant("Let ABC be a triangle."),
                 insertableNames: ["m AB", "Area ABCD"]) { _ in }
}

#Preview("Plot Function") {
    FunctionSheet(text: .constant("sin(x)")) { _ in }
}

#Preview("Calculate") {
    CalculationSheet(text: .constant("d1 + d2"),
                    names: ["d1", "d2", "angle_A"]) { _ in }
}

#Preview("Circle by Radius") {
    CircleRadiusSheet(radius: .constant(2), centerName: "A", unit: "in") { _ in }
}

#Preview("Construction Protocol") {
    ProtocolSheet(steps: [
        "Free point A at (0.00, 0.00) in",
        "Free point B at (2.00, 1.00) in",
        "Segment AB",
        "Midpoint M of A and B"
    ])
}

#Preview("Welcome") {
    WelcomeSheet(isFirstRun: true,
                 onTemplate: { _ in })
}

#Preview("Command Palette") {
    CommandPalettePanel(commands: [
        PaletteCommand(title: "Midpoint", category: "Construct", symbol: "circle.dotted") {},
        PaletteCommand(title: "Measure All", category: "Measure", symbol: "ruler") {},
        PaletteCommand(title: "Fit Sketch", category: "View",
                       symbol: "arrow.up.left.and.arrow.down.right",
                       shortcut: "⇧⌘F") {}
    ],
                       recents: .constant([]),
                       onClose: {})
}

#Preview("Undo History") {
    UndoHistorySheet(model: SketchModel.sample())
}

#Preview("Custom Tools") {
    CustomToolsSheet(model: SketchModel.sample())
        .frame(width: 520, height: 460)
}

#Preview("Script View") {
    ScriptSheet(model: SketchModel.sample())
        .frame(width: 700, height: 560)
}

#Preview("Script Input") {
    ScriptInputPanel(model: SketchModel.sample(),
                     text: .constant("A = (1, 2)"),
                     onClose: {},
                     onOpenScript: {})
        .padding()
        .frame(width: 640, height: 220)
}
