// The floating command palette: fuzzy search, recents and keyboard control.

import AppKit
import SwiftUI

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
    /// The window hosting the palette. Its key monitor ignores events from
    /// other windows of the app.
    @State private var hostWindow: NSWindow?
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
            // Recent commands lead, each matched back to its live command by
            // stable id, so the list survives language changes and renames.
            var result: [PaletteRow] = []
            for id in recents {
                if let command = commands.first(where: { $0.id == id }) {
                    result.append(PaletteRow(id: "recent-\(command.id)", command: command,
                                             section: String(localized: "Recent")))
                }
            }
            let recentIDs = Set(result.map(\.command.id))
            for command in commands where !recentIDs.contains(command.id) {
                result.append(PaletteRow(id: "\(command.id)", command: command,
                                         section: String(localized: "All Commands")))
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
                           section: String(localized: "Results"))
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
        .background {
            HostingWindowReader { window in
                hostWindow = window
            }
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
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
                    .foregroundStyle(row.command.isEnabled ? Color.primary : Color.secondary)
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
            .opacity(row.command.isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!row.command.isEnabled)
        .onHover { hovering in
            if hovering {
                selectedIndex = index
            }
        }
        .padding(.horizontal, 6)
    }

    /// Installs the local key monitor: Escape closes, ↓↑ move the highlight and
    /// Return runs the row. Those keys are swallowed so the search field never
    /// sees them; keys aimed at any other window pass through untouched.
    private func installKeyMonitor() {
        guard keyMonitor == nil else {
            return
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only handle keys for the window that hosts this palette.
            guard let hostWindow, event.window === hostWindow else {
                return event
            }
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
        var index = selectedIndex
        for _ in 0..<visible.count {
            index = min(max(index + delta, 0), visible.count - 1)
            if visible[index].command.isEnabled {
                selectedIndex = index
                return
            }
            let next = index + delta
            if next < 0 || next >= visible.count {
                break
            }
        }
        selectedIndex = min(max(selectedIndex + delta, 0), visible.count - 1)
    }

    /// Runs the highlighted command, doing nothing when the list is empty or the
    /// index is stale.
    private func runSelected() {
        guard visible.indices.contains(selectedIndex),
              visible[selectedIndex].command.isEnabled else {
            return
        }
        run(visible[selectedIndex].command)
    }

    /// Runs a command and moves it to the front of the recents, keeping 6 entries.
    /// Recents are stored by the command's stable id, not its display title, so
    /// a language change never breaks them. The panel closes first so a sheet it
    /// opens appears in front of a shut palette.
    private func run(_ command: PaletteCommand) {
        guard command.isEnabled else {
            return
        }
        // Move the command to the front of the recent list.
        recents.removeAll { $0 == command.id }
        recents.insert(command.id, at: 0)
        if recents.count > 6 {
            recents.removeLast(recents.count - 6)
        }
        onClose()
        // Let the panel close before a command opens another sheet.
        Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(50))
            } catch {
                // Cancellation means the window is going away, so run nothing.
                return
            }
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

#Preview("Command Palette") {
    CommandPalettePanel(commands: [
        PaletteCommand(id: "construct.midpoint", title: "Midpoint",
                       category: "Construct", symbol: "circle.dotted") {},
        PaletteCommand(id: "command.measureAll", title: "Measure All",
                       category: "Measure", symbol: "ruler") {},
        PaletteCommand(id: "command.fitSketch", title: "Fit Sketch",
                       category: "View",
                       symbol: "arrow.up.left.and.arrow.down.right",
                       shortcut: "⇧⌘F") {}
    ],
                       recents: .constant([]),
                       onClose: {})
}
