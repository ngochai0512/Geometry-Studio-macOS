// The Help guide's topics: a searchable page per tool, construction and recipe.

import Foundation

/// One page in the Help window. Flow and search stay pure so the guide can be
/// tested without a window, and the content is built where it is used.
struct HelpTopic: Identifiable, Hashable, Sendable {
    /// The sidebar groups. Order is the reading order in the window.
    enum Category: String, CaseIterable, Identifiable, Sendable {
        case basics
        case tools
        case constructions
        case scripts
        case recipes

        var id: String {
            rawValue
        }

        var title: String {
            switch self {
            case .basics:
                return Strings.Help.categoryBasics
            case .tools:
                return Strings.Help.categoryTools
            case .constructions:
                return Strings.Help.categoryConstructions
            case .scripts:
                return Strings.Help.categoryScripts
            case .recipes:
                return Strings.Help.categoryRecipes
            }
        }

        var symbol: String {
            switch self {
            case .basics:
                return "hand.point.up.left"
            case .tools:
                return "pencil.tip"
            case .constructions:
                return "compass.drawing"
            case .scripts:
                return "terminal"
            case .recipes:
                return "triangle"
            }
        }
    }

    /// One row in an optional reference table on a topic page.
    struct ReferenceRow: Hashable, Sendable {
        let name: String
        let signature: String
        let aliases: [String]

        /// Creates one reference row with an optional list of aliases.
        init(name: String, signature: String, aliases: [String] = []) {
            self.name = name
            self.signature = signature
            self.aliases = aliases
        }
    }

    let id: String
    let category: Category
    let title: String
    let summary: String
    var steps: [String] = []
    var shortcut: String?
    var keywords: [String] = []
    /// IDs of topics to offer at the foot of the page.
    var related: [String] = []
    /// Heading for the optional reference table shown under the steps.
    var referenceHeading: String?
    /// Rows of the optional command reference table.
    var reference: [ReferenceRow] = []

    /// Reports whether any searchable field contains `query`, ignoring case and
    /// diacritics so "truc tam" also finds "trực tâm".
    func matches(_ query: String) -> Bool {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return true
        }
        let searchable = ([title, summary] + keywords + steps).joined(separator: "\n")
        return searchable.localizedStandardContains(text)
    }
}

/// Every topic in the guide. Tool and construction pages are generated from the
/// same enums the menus use, so a renamed tool or command cannot leave the help
/// behind; a test enforces one page per case.
enum HelpLibrary {
    static var topics: [HelpTopic] {
        basics + toolTopics + constructionTopics + scriptTopics + recipeTopics + referenceTopics
    }

    /// Current display text for the script suggestion trigger shortcut.
    private static var scriptTriggerShortcut: String {
        AppPreferences.scriptKeyBindings()[.triggerSuggestions]?.first?.display ?? "⌃Space"
    }

    /// Current display text for accepting a suggestion in the list.
    private static var scriptAcceptShortcut: String {
        AppPreferences.scriptKeyBindings()[.acceptList]?.first?.display ?? "↩"
    }

    /// Returns the topic with `id`, or nil when a related link is stale.
    static func topic(with id: String) -> HelpTopic? {
        topics.first { $0.id == id }
    }

    // MARK: getting started

    private static var basics: [HelpTopic] {
        [
            HelpTopic(id: "basics.pan", category: .basics,
                      title: Strings.Help.basicsPanTitle,
                      summary: Strings.Help.basicsPanSummary,
                      steps: Strings.Help.basicsPanSteps,
                      keywords: ["pan", "zoom", "di chuyển", "thu phóng"]),
            HelpTopic(id: "basics.select", category: .basics,
                      title: Strings.Help.basicsSelectTitle,
                      summary: Strings.Help.basicsSelectSummary,
                      steps: Strings.Help.basicsSelectSteps,
                      keywords: ["select", "move", "chọn", "di chuyển"]),
            HelpTopic(id: "basics.undo", category: .basics,
                      title: Strings.Help.basicsUndoTitle,
                      summary: Strings.Help.basicsUndoSummary,
                      steps: Strings.Help.basicsUndoSteps,
                      keywords: ["undo", "redo", "hoàn tác", "làm lại"]),
            HelpTopic(id: "basics.files", category: .basics,
                      title: Strings.Help.basicsFilesTitle,
                      summary: Strings.Help.basicsFilesSummary,
                      steps: Strings.Help.basicsFilesSteps,
                      keywords: ["save", "open", "export", "lưu", "mở", "xuất"])
        ]
    }

    // MARK: tools

    private static var toolTopics: [HelpTopic] {
        SketchTool.allCases.map { tool in
            HelpTopic(id: "tool.\(tool.rawValue)", category: .tools,
                      title: tool.title,
                      summary: Strings.Help.toolSummary(tool),
                      steps: Strings.Help.toolSteps(tool),
                      shortcut: AppPreferences.toolShortcutLabel(for: tool),
                      keywords: [tool.rawValue, tool.title])
        }
    }

    // MARK: constructions

    private static var constructionTopics: [HelpTopic] {
        ConstructCommand.allCases.map { command in
            HelpTopic(id: "construct.\(command.rawValue)", category: .constructions,
                      title: command.title,
                      summary: Strings.Help.constructionSummary(command),
                      steps: [Strings.Help.constructionInstruction(command)],
                      keywords: [command.rawValue, command.title] + constructionKeywords(command),
                      related: ["tool.select"])
        }
    }

    /// Vietnamese and plain-language search words for each construction, so the
    /// English menu name and the local term both find the page.
    private static func constructionKeywords(_ command: ConstructCommand) -> [String] {
        switch command {
        case .midpoint:
            return ["trung điểm"]
        case .perpendicular:
            return ["perpendicular", "vuông góc", "altitude", "đường cao"]
        case .parallel:
            return ["song song"]
        case .bisector:
            return ["phân giác"]
        case .intersection:
            return ["giao điểm"]
        case .segment:
            return ["đoạn thẳng"]
        case .circle:
            return ["đường tròn"]
        case .circleRadius:
            return ["bán kính", "radius"]
        case .arcOnCircle:
            return ["cung"]
        case .arcThroughPoints:
            return ["cung", "arc"]
        case .polygon:
            return ["đa giác"]
        case .pointOnPath:
            return ["điểm trên đường"]
        case .perpendicularBisector:
            return ["trung trực"]
        case .tangents:
            return ["tiếp tuyến"]
        case .radicalAxis:
            return ["trục đẳng phương"]
        case .vector:
            return ["vectơ", "vector"]
        case .vectorSum:
            return ["tổng vectơ"]
        case .vectorDifference:
            return ["hiệu vectơ"]
        case .parameter:
            return ["tham số", "slider"]
        case .coordinateSystem:
            return ["hệ trục", "tọa độ"]
        case .locus:
            return ["quỹ tích"]
        case .constructionProtocol:
            return ["các bước", "protocol"]
        }
    }

    // MARK: scripts

    private static var scriptTopics: [HelpTopic] {
        [HelpTopic(id: "script.commands", category: .scripts,
                   title: Strings.Help.scriptTitle,
                   summary: Strings.Help.scriptSummary,
                   steps: Strings.Help.scriptSteps.map {
                       $0.replacingOccurrences(of: "⌃Space", with: scriptTriggerShortcut)
                   },
                   shortcut: scriptTriggerShortcut,
                   keywords: ["script", "command", "completion", "snippet",
                              "autocomplete", "kịch bản", "lệnh", "gợi ý"]
                       + ScriptCatalog.commands.map(\.name)
                       + ScriptCatalog.commands.flatMap(\.aliases),
                   referenceHeading: Strings.Help.commandsHeading,
                   reference: scriptCommandRows)]
    }

    /// The help table lists every registry command, so a new command cannot
    /// be added without appearing here.
    private static var scriptCommandRows: [HelpTopic.ReferenceRow] {
        ScriptCatalog.commands.map { command in
            HelpTopic.ReferenceRow(
                name: command.name,
                signature: ScriptCompletion.signature(for: command),
                aliases: command.aliases
            )
        }
    }

    // MARK: reference topics

    private static var referenceTopics: [HelpTopic] {
        [
            HelpTopic(id: "reference.graphs", category: .basics,
                      title: "Graphs and functions",
                      summary: "Plot functions, derivatives, integrals, tangents and value tables.",
                      steps: ["Type an expression in x in the Plot Function sheet.",
                              "Select a function plot before adding a derivative, integral, tangent or table.",
                              "Edit the source expression or range in the Inspector."],
                      keywords: ["graph", "function", "plot", "derivative", "integral", "tangent", "table", "đồ thị", "hàm"]),
            HelpTopic(id: "reference.measure", category: .basics,
                      title: "Measurements and calculations",
                      summary: "Measure lengths, angles, areas and more, or combine them in a calculation.",
                      steps: ["Select objects and choose a measurement from the Measure menu.",
                              "Use Calculate for arithmetic over measurement names.",
                              "Edit values and ranges in the Inspector."],
                      keywords: ["measure", "calculate", "area", "angle", "đo", "tính toán"]),
            HelpTopic(id: "reference.transform", category: .basics,
                      title: "Transforms and marks",
                      summary: "Reflect, rotate, dilate and translate selections with persistent marks.",
                      steps: ["Set marks from Transform or the Inspector Marks menu.",
                              "Select the objects to copy and run the transform.",
                              "Marks stay live when their points move."],
                      keywords: ["transform", "mark", "reflect", "rotate", "dilate", "translate", "biến hình"]),
            HelpTopic(id: "reference.layers", category: .basics,
                      title: "Inspector and layers",
                      summary: "Inspect properties, toggle visibility, lock and reorder objects.",
                      steps: ["Select an object to edit its style and numeric fields.",
                              "Use the Layers list eye button or context menu to hide or show objects.",
                              "Right-click the canvas for the object action menu."],
                      keywords: ["inspector", "layers", "hide", "show", "lock", "rename", "lớp"]),
            HelpTopic(id: "reference.palette", category: .basics,
                      title: "Command palette",
                      summary: "Search and run commands from the keyboard.",
                      steps: ["Press ⌘K to open the command palette.",
                              "Type to filter, use ↑↓ to move and Return to run.",
                              "Recent commands appear first when the search is empty."],
                      keywords: ["command", "palette", "search", "lệnh", "bảng lệnh"]),
            HelpTopic(id: "reference.settings", category: .basics,
                      title: "Settings and shortcuts",
                      summary: "Configure canvas defaults, appearance, units, scripting and shortcuts.",
                      steps: ["Open Settings from the app menu or the Grid menu’s Canvas Settings… item.",
                              "Choose the Shortcuts tab to remap tools and script actions.",
                              "Duplicate shortcut assignments are flagged in the list."],
                      keywords: ["settings", "shortcut", "preferences", "cài đặt", "phím tắt"]),
            HelpTopic(id: "reference.export", category: .basics,
                      title: "Export and share",
                      summary: "Save sketches as PDF, SVG or PNG and share them with other apps.",
                      steps: ["Choose File > Export for a destination you pick.",
                              "Use the toolbar Share menu for PDF, SVG or PNG.",
                              "Print from File > Print with page setup."],
                      keywords: ["export", "share", "print", "pdf", "svg", "png", "xuất", "chia sẻ"]),
            HelpTopic(id: "reference.presentation", category: .basics,
                      title: "Presentation mode",
                      summary: "Show the sketch full screen without the inspector or toolbar.",
                      steps: ["Choose View > Enter Presentation.",
                              "Use ← and → to page between open sketches.",
                              "Press Escape to leave presentation mode."],
                      keywords: ["presentation", "full screen", "trình bày"]),
            HelpTopic(id: "reference.animation", category: .basics,
                      title: "Animation and tracing",
                      summary: "Move a point along its path and trace geometry as it moves.",
                      steps: ["Select a point on a path and choose Animate.",
                              "Adjust speed and direction in the Inspector.",
                              "Use Trace to draw a fading path, or erase traces from the menu."],
                      keywords: ["animate", "trace", "locus", "hoạt hình", "vết"])
        ]
    }

    // MARK: recipes

    private static var recipeTopics: [HelpTopic] {
        [
            HelpTopic(id: "recipe.orthocenter", category: .recipes,
                      title: Strings.Help.orthocenterTitle,
                      summary: Strings.Help.orthocenterSummary,
                      steps: Strings.Help.orthocenterSteps,
                      keywords: ["orthocenter", "trực tâm", "altitude", "đường cao"],
                      related: ["construct.perpendicular", "construct.intersection"]),
            HelpTopic(id: "recipe.circumcenter", category: .recipes,
                      title: Strings.Help.circumcenterTitle,
                      summary: Strings.Help.circumcenterSummary,
                      steps: Strings.Help.circumcenterSteps,
                      keywords: ["circumcenter", "tâm ngoại tiếp", "perpendicular bisector"],
                      related: ["construct.perpendicularBisector", "construct.intersection"]),
            HelpTopic(id: "recipe.centroid", category: .recipes,
                      title: Strings.Help.centroidTitle,
                      summary: Strings.Help.centroidSummary,
                      steps: Strings.Help.centroidSteps,
                      keywords: ["centroid", "trọng tâm", "median", "trung tuyến"],
                      related: ["construct.midpoint", "construct.segment", "construct.intersection"]),
            HelpTopic(id: "recipe.incenter", category: .recipes,
                      title: Strings.Help.incenterTitle,
                      summary: Strings.Help.incenterSummary,
                      steps: Strings.Help.incenterSteps,
                      keywords: ["incenter", "tâm nội tiếp", "bisector", "phân giác"],
                      related: ["construct.bisector", "construct.intersection"]),
            HelpTopic(id: "recipe.tangent", category: .recipes,
                      title: Strings.Help.tangentTitle,
                      summary: Strings.Help.tangentSummary,
                      steps: Strings.Help.tangentSteps,
                      keywords: ["tangent", "tiếp tuyến"],
                      related: ["construct.tangents"])
        ]
    }
}
