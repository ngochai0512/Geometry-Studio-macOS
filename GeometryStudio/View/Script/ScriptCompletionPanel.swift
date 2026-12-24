// The floating suggestion list shown under the caret while typing a script.

import AppKit
import SwiftUI

/// The rows shown in the script completion panel.
struct ScriptCompletionList: View {
    /// The ranked suggestions to show.
    let suggestions: [ScriptCompletionSuggestion]
    /// The highlighted row.
    let selectedIndex: Int
    /// The panel width chosen for the current suggestions.
    let width: CGFloat
    /// Called when the pointer moves over a row.
    let onHover: @MainActor (Int) -> Void
    /// Called when a row is clicked.
    let onAccept: @MainActor (Int) -> Void

    /// The narrowest and widest panel accepted for any content.
    static let minimumWidth: CGFloat = 300
    static let maximumWidth: CGFloat = 460
    /// The padding around the rows and inside each row.
    static let padding: CGFloat = 4
    static let rowVerticalPadding: CGFloat = 5
    /// The row height derived from the body font and vertical padding.
    static var rowHeight: CGFloat {
        let font = NSFont.preferredFont(forTextStyle: .body, options: [:])
        return ceil(font.ascender - font.descender + font.leading) + rowVerticalPadding * 2 + 2
    }

    /// Returns the positive height that fits a number of rows.
    static func height(for count: Int) -> CGFloat {
        let rows = min(max(count, 1), ScriptCompletion.maximumSuggestionCount)
        return max(1, CGFloat(rows) * rowHeight + padding * 2)
    }

    /// Measures the widest row and clamps the panel between its minimum and
    /// maximum widths so long details truncate instead of clipping the layout.
    static func preferredWidth(for suggestions: [ScriptCompletionSuggestion]) -> CGFloat {
        let titleFont = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let detailFont = NSFont.preferredFont(forTextStyle: .caption1, options: [:])
        func textWidth(_ text: String, font: NSFont) -> CGFloat {
            (text as NSString).size(withAttributes: [.font: font]).width
        }
        let widestRow = suggestions.map { suggestion in
            16 + 8 + textWidth(suggestion.title, font: titleFont)
                + 8 + textWidth(suggestion.detail, font: detailFont)
        }.max() ?? 0
        let total = widestRow + padding * 2 + 8 * 2 + 4
        return min(max(ceil(total), minimumWidth), maximumWidth)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(suggestions.enumerated()),
                            id: \.element.id) { index, suggestion in
                        row(suggestion, index: index)
                            .id(suggestion.id)
                    }
                }
                .padding(Self.padding)
            }
            .onChange(of: selectedIndex) { _, index in
                guard suggestions.indices.contains(index) else {
                    return
                }
                proxy.scrollTo(suggestions[index].id)
            }
        }
        .frame(width: width, height: Self.height(for: suggestions.count))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(.quaternary, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: String(localized: "Script suggestions")))
    }

    /// Builds one row with its symbol, name and detail.
    private func row(_ suggestion: ScriptCompletionSuggestion, index: Int) -> some View {
        let selected = index == selectedIndex
        return HStack(spacing: 8) {
            Image(systemName: symbol(for: suggestion.kind))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(verbatim: suggestion.title)
                .font(.system(.body, design: .monospaced).weight(selected ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 0, alignment: .leading)
                .layoutPriority(1)
            Spacer(minLength: 8)
            Text(verbatim: suggestion.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 0, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, Self.rowVerticalPadding)
        .frame(minHeight: Self.rowHeight, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 6)
                .fill(selected ? Color.accentColor.opacity(0.18) : Color.clear)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onAccept(index)
        }
        .onHover { inside in
            if inside {
                onHover(index)
            }
        }
        .help(Text(verbatim: "\(suggestion.title) — \(suggestion.detail)"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(suggestion.title), \(suggestion.detail)"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    /// Returns the symbol that marks a command row or an object row.
    private func symbol(for kind: ScriptCompletionSuggestion.Kind) -> String {
        switch kind {
        case .command:
            return "chevron.left.forwardslash.chevron.right"
        case .object:
            return "smallcircle.filled.circle"
        }
    }
}

/// Hosts the suggestion list in a borderless panel that never takes key status
/// from the script editor.
@MainActor
final class ScriptCompletionPanelController {
    private let panel: CompletionPanel
    private let hostingView: CompletionHostingView<ScriptCompletionList>
    private var lastAnnouncedList = ""
    private var lastSuggestions: [ScriptCompletionSuggestion] = []
    private var lastSelectedIndex = -1
    private var lastWidth: CGFloat = 0
    private var hasContent = false

    /// Creates the hidden panel.
    init() {
        let panel = CompletionPanel(
            contentRect: NSRect(x: 0, y: 0, width: ScriptCompletionList.minimumWidth, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.isExcludedFromWindowsMenu = true
        panel.acceptsMouseMovedEvents = true
        self.panel = panel
        hostingView = CompletionHostingView(rootView: ScriptCompletionList(
            suggestions: [],
            selectedIndex: 0,
            width: ScriptCompletionList.minimumWidth,
            onHover: { _ in },
            onAccept: { _ in }
        ))
        panel.contentView = hostingView
    }

    /// Whether the panel is on screen.
    var isVisible: Bool {
        panel.isVisible
    }

    /// Reports whether a window is the suggestion panel itself.
    func containsWindow(_ window: NSWindow?) -> Bool {
        panel === window
    }

    /// Shows or updates the panel under a caret rectangle in screen space.
    func show(suggestions: [ScriptCompletionSuggestion], selectedIndex: Int,
              anchor: NSRect, in window: NSWindow,
              onHover: @escaping @MainActor (Int) -> Void,
              onAccept: @escaping @MainActor (Int) -> Void) {
        let announcedList = suggestions.map(\.title).joined(separator: "\n")
        let width = ScriptCompletionList.preferredWidth(for: suggestions)
        let announce = announcedList != lastAnnouncedList
        lastAnnouncedList = announcedList
        if !hasContent || suggestions != lastSuggestions
            || selectedIndex != lastSelectedIndex || width != lastWidth {
            hasContent = true
            lastSuggestions = suggestions
            lastSelectedIndex = selectedIndex
            lastWidth = width
            hostingView.rootView = ScriptCompletionList(
                suggestions: suggestions,
                selectedIndex: selectedIndex,
                width: width,
                onHover: onHover,
                onAccept: onAccept
            )
        }
        let size = NSSize(width: max(width, 1),
                          height: max(ScriptCompletionList.height(for: suggestions.count), 1))
        var origin = NSPoint(x: anchor.minX, y: anchor.minY - size.height - 4)
        if let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            if origin.y < visible.minY {
                origin.y = anchor.maxY + 4
            }
            let minimumX = visible.minX + 4
            let maximumX = max(minimumX, visible.maxX - size.width - 4)
            origin.x = min(max(origin.x, minimumX), maximumX)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        if panel.parent !== window {
            panel.parent?.removeChildWindow(panel)
            window.addChildWindow(panel, ordered: .above)
        }
        panel.orderFront(nil)
        if announce {
            let announcement = String(format: String(localized: "%lld suggestions available"),
                                      suggestions.count)
            NSAccessibility.post(
                element: NSApplication.shared,
                notification: .announcementRequested,
                userInfo: [
                    .announcement: announcement,
                    .priority: NSAccessibilityPriorityLevel.medium.rawValue
                ]
            )
        }
    }

    /// Hides the panel and detaches it from its parent window.
    func hide() {
        lastAnnouncedList = ""
        hasContent = false
        lastSuggestions = []
        lastSelectedIndex = -1
        lastWidth = 0
        guard panel.isVisible || panel.parent != nil else {
            return
        }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    /// Hides the panel, releases its hosting view and closes its window when
    /// the editor is torn down.
    func tearDown() {
        hide()
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
    }
}

/// A borderless panel that never becomes key or main.
private final class CompletionPanel: NSPanel {
    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }
}

/// A hosting view that accepts the first click while its panel is not key, so
/// clicking a suggestion does not get swallowed by activation.
@MainActor
private final class CompletionHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

#Preview("Script completion") {
    let source = "se"
    let caret = source.endIndex
    let context = ScriptCompletion.context(in: source, caret: caret)
    let suggestions = context.map { ScriptCompletion.suggestions(for: $0) } ?? []
    ScriptCompletionList(suggestions: suggestions, selectedIndex: 0,
                         width: ScriptCompletionList.preferredWidth(for: suggestions),
                         onHover: { _ in }, onAccept: { _ in })
        .padding(20)
}
