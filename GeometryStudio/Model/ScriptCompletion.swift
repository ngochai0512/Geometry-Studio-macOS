// Script completion: the shared value types, template slots and sketch
// snapshot the completion engine works with.

import Foundation

/// One object the sketch can offer to a script, as completion sees it.
struct ScriptObjectSummary: Equatable, Sendable {
    /// The label a script refers to the object by.
    let label: String
    /// The kind of value the object resolves to.
    let product: ScriptProduct
    /// Whether the object is in the current selection.
    let isSelected: Bool

    /// Creates one completion summary for an object.
    init(label: String, product: ScriptProduct, isSelected: Bool = false) {
        self.label = label
        self.product = product
        self.isSelected = isSelected
    }
}

/// Where the caret sits in the script grammar, with the identifier being typed.
struct ScriptCompletionContext: Equatable, Sendable {

    /// The part of the line around the caret that decides what may follow.
    enum Position: Equatable, Sendable {
        case statement
        case afterEquals
        case argument(command: ScriptCommandID?, index: Int)
        case coordinates
    }

    /// The grammatical position of the caret.
    let position: Position
    /// The part of the identifier before the caret, used as the search query.
    let prefix: String
    /// The whole identifier around the caret, which accepting replaces.
    let replacementRange: Range<String.Index>
    /// The complete identifier around the caret, including any suffix.
    let token: String
}

/// The text a suggestion inserts: a call with `<#…#>` slots, or an object label.
struct ScriptTemplate: Equatable, Sendable {
    /// The text that replaces the typed token.
    let text: String

    /// Creates a template from its rendered text.
    init(_ text: String) {
        self.text = text
    }

    /// The placeholder ranges in order, each covering its `<#` and `#>`.
    var slotRanges: [Range<String.Index>] {
        ScriptSnippet.placeholderRanges(in: text)
    }

    /// The placeholder labels without their `<#` and `#>` markers.
    var slotLabels: [String] {
        slotRanges.map { range in
            String(text[range].dropFirst(2).dropLast(2))
        }
    }

    /// The first placeholder, where the caret selects when the template lands.
    var firstSlot: Range<String.Index>? {
        slotRanges.first
    }
}

/// One row in the completion list.
struct ScriptCompletionSuggestion: Identifiable, Equatable, Sendable {

    /// Whether the row inserts a command or names an existing object.
    enum Kind: Equatable, Sendable {
        case command(ScriptCommandID)
        case object
    }

    /// What the row offers.
    let kind: Kind
    /// The canonical command name or the object label shown in the list.
    let title: String
    /// The argument signature or the object kind shown beside the title.
    let detail: String
    /// The text accepting inserts.
    let template: ScriptTemplate

    /// A stable identity for list rendering.
    var id: String {
        switch kind {
        case .command(let command):
            return "command.\(command)"
        case .object:
            return "object.\(title)"
        }
    }
}

/// The result of accepting one suggestion: the new text, the caret, the
/// selected placeholder ranges inside `text`, and the replacement to apply to
/// the edited source range.
struct ScriptEdit: Equatable, Sendable {
    let text: String
    let caret: String.Index
    let slots: [Range<String.Index>]
    /// The text that replaces `replacedRange` in the original source.
    let replacement: String
    /// The range in the original source that `replacement` replaces.
    let replacedRange: Range<String.Index>
}

/// Deterministic script completion: context detection for a half-typed line,
/// ranking, templates and insertion arithmetic.
enum ScriptCompletion {

    /// The most rows a completion list shows.
    static let maximumSuggestionCount = 12
}

extension ScriptCompletion {

    // MARK: - Sketch values

    /// Maps an object kind to the product completion filters on.
    static func product(for kind: ObjectKind) -> ScriptProduct {
        switch kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return .point
        case .segment, .ray, .line, .perpendicular, .parallel, .angleBisector:
            return .straight
        case .circle, .circleRadius:
            return .circle
        case .arcOnCircle, .arcThroughPoints:
            return .arc
        case .polygon:
            return .polygon
        case .measurement:
            return .measurement
        case .caption:
            return .caption
        case .functionPlot:
            return .graph
        case .construction:
            return .straight
        case .angle, .calculation, .transformed, .locus, .parameter, .vector,
             .coordinateSystem, .graph, .table:
            return .object
        }
    }
}

extension SketchModel {

    /// Returns the labelled objects completion can offer, in draw order, with
    /// labels that are valid script names.
    func scriptCompletionObjects() -> [ScriptObjectSummary] {
        let selected = Set(selection)
        var seen: Set<String> = []
        var result: [ScriptObjectSummary] = []
        for object in objects {
            let label = object.label
            guard SketchScript.isIdentifier(label) else {
                continue
            }
            let key = label.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                    locale: Locale(identifier: "en_US_POSIX"))
            guard !seen.contains(key) else {
                continue
            }
            seen.insert(key)
            result.append(ScriptObjectSummary(
                label: label,
                product: ScriptCompletion.product(for: object.kind),
                isSelected: selected.contains(object.id)
            ))
        }
        return result
    }
}
