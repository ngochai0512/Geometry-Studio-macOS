// The Help window: a searchable guide to tools, constructions and recipes.

import SwiftUI
import Combine

/// The app-wide guide opened from the Help menu. It stays open beside the
/// document, so a recipe can be followed while drawing.
struct HelpView: View {
    @State private var selection: String? = HelpLibrary.topics.first?.id
    @State private var query = ""
    @State private var shortcutRevision = 0

    private var matchingTopics: [HelpTopic] {
        HelpLibrary.topics.filter { $0.matches(query) }
    }

    private var visibleCategories: [HelpTopic.Category] {
        HelpTopic.Category.allCases.filter { category in
            matchingTopics.contains { $0.category == category }
        }
    }

    private var selectedTopic: HelpTopic? {
        guard let selection else {
            return nil
        }
        return HelpLibrary.topic(with: selection)
    }

    var body: some View {
        let _ = shortcutRevision
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .frame(minWidth: 880, minHeight: 580)
        .onReceive(NotificationCenter.default.publisher(for: .toolKeyBindingsChanged)) { _ in
            shortcutRevision += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .scriptKeyBindingsChanged)) { _ in
            shortcutRevision += 1
        }
        .onChange(of: query) { _, _ in
            // Keep the detail in step with the filtered list.
            if let selection, matchingTopics.contains(where: { $0.id == selection }) {
                return
            }
            selection = matchingTopics.first?.id
        }
    }

    // MARK: sidebar

    private var sidebar: some View {
        List(selection: $selection) {
            ForEach(visibleCategories) { category in
                Section(category.title) {
                    ForEach(matchingTopics.filter { $0.category == category }) { topic in
                        Label(topic.title, systemImage: category.symbol)
                            .tag(topic.id)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        .searchable(text: $query, placement: .sidebar,
                    prompt: Strings.Help.searchPrompt)
    }

    // MARK: detail

    @ViewBuilder
    private var detail: some View {
        if matchingTopics.isEmpty {
            ContentUnavailableView {
                Label(Strings.Help.noResults, systemImage: "magnifyingglass")
            } description: {
                Text(verbatim: Strings.Help.noResultsDetail)
            }
        } else if let selectedTopic {
            HelpTopicView(topic: selectedTopic) { id in
                selection = id
            }
        } else {
            ContentUnavailableView {
                Label(Strings.Help.chooseTopic, systemImage: "book")
            } description: {
                Text(verbatim: Strings.Help.chooseTopicDetail)
            }
        }
    }
}

/// One guide page: summary, optional shortcut, numbered steps and related
/// topics that jump to another page.
struct HelpTopicView: View {
    let topic: HelpTopic
    let onSelect: (String) -> Void

    private var relatedTopics: [HelpTopic] {
        topic.related.compactMap { HelpLibrary.topic(with: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                if let shortcut = topic.shortcut {
                    shortcutRow(shortcut)
                }
                steps
                if !topic.reference.isEmpty {
                    referenceSection
                }
                if !relatedTopics.isEmpty {
                    related
                }
            }
            .padding(32)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .navigationTitle(topic.title)
        .textSelection(.enabled)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: topic.category.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(verbatim: topic.title)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text(verbatim: topic.summary)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func shortcutRow(_ shortcut: String) -> some View {
        HStack(spacing: 10) {
            Label(Strings.Help.shortcutHeading, systemImage: "keyboard")
                .font(.subheadline.weight(.semibold))
            Text(verbatim: shortcut)
                .font(.system(.body, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        }
        .accessibilityElement(children: .combine)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: Strings.Help.stepsHeading)
                .font(.title3.weight(.semibold))
            if topic.steps.count == 1, let step = topic.steps.first {
                Text(verbatim: step)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(topic.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.tint)
                            .frame(width: 24, height: 24)
                            .background(.tint.opacity(0.15), in: Circle())
                            .accessibilityHidden(true)
                        Text(verbatim: step)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var referenceSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: topic.referenceHeading ?? Strings.Help.commandsHeading)
                .font(.title3.weight(.semibold))
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach(Array(topic.reference.enumerated()), id: \.offset) { _, row in
                    GridRow(alignment: .firstTextBaseline) {
                        Text(verbatim: row.name)
                            .font(.system(.body, design: .monospaced).weight(.semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: row.signature.isEmpty ? "—" : row.signature)
                                .font(.system(.body, design: .monospaced))
                                .foregroundStyle(.secondary)
                            if !row.aliases.isEmpty {
                                Text(verbatim: Strings.Help.scriptAliases(row.aliases))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var related: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: Strings.Help.relatedHeading)
                .font(.title3.weight(.semibold))
            ForEach(relatedTopics) { related in
                Button(related.title) {
                    onSelect(related.id)
                }
                .buttonStyle(.link)
            }
        }
    }
}

#Preview("Help") {
    HelpView()
}

#Preview("Help topic") {
    if let topic = HelpLibrary.topic(with: "recipe.orthocenter") {
        HelpTopicView(topic: topic, onSelect: { _ in })
            .frame(width: 760, height: 640)
    }
}
