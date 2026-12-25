// Tests for the shared command table: unique palette ids and complete metadata.

import Testing
@testable import GeometryStudio

@MainActor
@Suite("Command catalog")
struct CommandCatalogTests {
    /// Verifies palette ids are unique across the three tables, so recents and
    /// list identity cannot collide.
    @Test("palette ids are unique across command tables")
    func paletteIDsAreUnique() {
        let ids = SketchCommand.allCases.map { "command.\($0.rawValue)" }
            + ConstructCommand.allCases.map { "construct.\($0.rawValue)" }
            + MeasureKind.allCases.map { "measure.\($0.rawValue)" }
        #expect(Set(ids).count == ids.count)
    }

    /// Verifies every shared command and construction has a title and a symbol,
    /// and that each palette row receives the shortcut label its command
    /// declares.
    @Test("every command has a title, symbol and shortcut label")
    func commandMetadata() {
        let model = SketchModel.sample()
        for command in SketchCommand.allCases {
            #expect(!command.title.isEmpty)
            #expect(!command.symbol.isEmpty)
            let row = command.paletteCommand(for: model)
            #expect(!row.id.isEmpty)
            #expect(!row.category.isEmpty)
            #expect(row.shortcut == (command.shortcut?.display ?? ""))
        }
        for command in ConstructCommand.allCases {
            #expect(!command.title.isEmpty)
            #expect(!command.symbol.isEmpty)
        }
        for kind in MeasureKind.allCases {
            #expect(!kind.title.isEmpty)
            #expect(!kind.symbol.isEmpty)
        }
    }

    /// Verifies shortcut glyphs read in the standard macOS order.
    @Test("shortcut labels order their modifiers")
    func shortcutLabels() {
        #expect(CommandShortcut(key: "z", modifiers: [.command, .shift]).display == "⇧⌘Z")
        #expect(CommandShortcut(key: "m", modifiers: [.command, .shift]).display == "⇧⌘M")
        #expect(CommandShortcut(key: "i", modifiers: [.command, .option]).display == "⌥⌘I")
    }
}
