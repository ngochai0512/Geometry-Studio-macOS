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
            case .recipes:
                return "triangle"
            }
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
    static let topics: [HelpTopic] = basics + toolTopics + constructionTopics + recipeTopics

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
                      shortcut: String(tool.shortcut.character).uppercased(),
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
