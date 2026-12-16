// Coverage and search tests for the Help guide.

import Foundation
import Testing
@testable import GeometryStudio

@Suite("Help guide")
struct HelpTests {

    /// Every drawing tool in the toolbar must have a page.
    @Test("every tool has a help topic")
    func everyToolHasTopic() {
        let ids = Set(HelpLibrary.topics.map(\.id))
        for tool in SketchTool.allCases {
            #expect(ids.contains("tool.\(tool.rawValue)"))
        }
    }

    /// Every construction in the Construct menu must have a page.
    @Test("every construction has a help topic")
    func everyConstructionHasTopic() {
        let ids = Set(HelpLibrary.topics.map(\.id))
        for command in ConstructCommand.allCases {
            #expect(ids.contains("construct.\(command.rawValue)"))
        }
    }

    /// A duplicated id would make the sidebar select the wrong page.
    @Test("topic identifiers are unique")
    func topicIdentifiersAreUnique() {
        let ids = HelpLibrary.topics.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    /// Related links are only useful when they resolve to a real page.
    @Test("related links resolve")
    func relatedLinksResolve() {
        for topic in HelpLibrary.topics {
            for related in topic.related {
                #expect(HelpLibrary.topic(with: related) != nil)
            }
        }
    }

    /// The guide must answer to both the English menu name and the Vietnamese
    /// term, whichever language the reader searches in.
    @Test("orthocenter is searchable in English and Vietnamese")
    func orthocenterIsSearchable() {
        for query in ["orthocenter", "trực tâm", "altitude", "đường cao"] {
            #expect(HelpLibrary.topics.contains { $0.id == "recipe.orthocenter" && $0.matches(query) })
        }
    }

    /// The Script commands page must list every command in the registry, in
    /// order, with a signature, so the help cannot fall behind the parser.
    @Test("script commands page lists every registry command")
    func scriptCommandsPageMatchesCatalog() throws {
        let topic = try #require(HelpLibrary.topic(with: "script.commands"))
        #expect(topic.category == .scripts)
        #expect(topic.reference.count == ScriptCatalog.commands.count)
        for (row, command) in zip(topic.reference, ScriptCatalog.commands) {
            #expect(row.name == command.name)
            #expect(row.signature == ScriptCompletion.signature(for: command))
            #expect(row.aliases == command.aliases)
        }
        #expect(topic.reference.allSatisfy { !$0.name.isEmpty && !$0.signature.isEmpty })
    }

    /// The script page is reachable from command names and both languages.
    @Test("script commands page is searchable")
    func scriptTopicIsSearchable() throws {
        let topic = try #require(HelpLibrary.topic(with: "script.commands"))
        for query in ["script", "completion", "kịch bản", "Segment", "perpendicular", "gợi ý"] {
            #expect(topic.matches(query), "Expected \(query) to match the script topic")
        }
    }
}
