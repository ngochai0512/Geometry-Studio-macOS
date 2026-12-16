// Script completion: call templates, argument labels and the arithmetic
// for inserting a suggestion over the typed token.

import Foundation

extension ScriptCompletion {

    // MARK: - Templates

    /// Returns the call template for a command: required arguments only, with
    /// text arguments already wrapped in quotes.
    static func template(for command: ScriptCommand) -> ScriptTemplate {
        let labels = placeholderLabels(for: command)
        var text = command.name + "("
        for (index, argument) in command.arguments.enumerated() {
            if index > 0 {
                text += ", "
            }
            let label = index < labels.count ? labels[index] : kindLabel(argument)
            switch argument {
            case .text:
                text += "\"<#\(label)#>\""
            default:
                text += "<#\(label)#>"
            }
        }
        text += ")"
        return ScriptTemplate(text)
    }

    /// Returns the argument placeholder labels for a command, with semantic
    /// names where the kind alone would be vague.
    private static func placeholderLabels(for command: ScriptCommand) -> [String] {
        switch command.id {
        case .point:
            return ["x", "y"]
        case .circle:
            return ["center", "point or radius"]
        case .angleBisector:
            return ["point", "vertex", "point"]
        case .angle:
            return ["first point", "vertex", "second point"]
        case .arc:
            return ["circle", "start point", "end point"]
        case .function:
            return ["expression"]
        case .text:
            return ["x", "y", "caption"]
        default:
            return command.arguments.map(kindLabel)
        }
    }

    /// Returns the argument signature shown beside a command in the list.
    static func signature(for command: ScriptCommand) -> String {
        var parts = command.arguments.map(kindLabel)
        if command.variadic, let last = parts.popLast() {
            parts.append(last + "…")
        }
        return parts.joined(separator: ", ")
    }

    /// Returns the English type word for an argument kind, used in signatures
    /// and placeholder labels.
    static func kindLabel(_ argument: ScriptArgument) -> String {
        switch argument {
        case .number:
            return "number"
        case .text:
            return "text"
        case .point:
            return "point"
        case .path:
            return "path"
        case .straight:
            return "straight object"
        case .circle:
            return "circle"
        case .arc:
            return "arc"
        case .polygon:
            return "polygon"
        case .object:
            return "object"
        case .solutionIndex:
            return "solution number"
        case .pointOrNumber:
            return "point or radius"
        }
    }

    /// Returns the English name of a produced kind, shown beside an object.
    static func productLabel(_ product: ScriptProduct) -> String {
        switch product {
        case .point:
            return "point"
        case .straight:
            return "straight object"
        case .circle:
            return "circle"
        case .arc:
            return "arc"
        case .polygon:
            return "polygon"
        case .measurement:
            return "measurement"
        case .caption:
            return "caption"
        case .graph:
            return "graph"
        case .object:
            return "object"
        }
    }

    // MARK: - Applying

    /// Replaces `range` in `source` with the suggestion's template and returns
    /// the new text, the caret at the first placeholder (or the end when there
    /// is none), and the placeholder ranges in the new text. Parentheses the
    /// user already typed after a command name are reused rather than doubled.
    static func applying(_ suggestion: ScriptCompletionSuggestion,
                         to source: String,
                         replacing range: Range<String.Index>) -> ScriptEdit {
        let template = suggestion.template
        var replacementRange = range
        var replacementText = template.text
        var useSlots = true

        // Reuse parentheses already present after a command name: fill empty
        // parens with the template, or keep existing arguments untouched.
        if case .command = suggestion.kind,
           let open = source[range.upperBound...].firstIndex(where: {
               $0 != " " && $0 != "\t"
           }),
           source[open] == "(" {
            let name = template.text.prefix { $0 != "(" }
            let afterOpen = source.index(after: open)
            let spaced = source[afterOpen...].drop(while: { $0 == " " || $0 == "\t" })
            if spaced.first == ")" {
                let close = spaced.startIndex
                replacementRange = range.lowerBound..<source.index(after: close)
                replacementText = template.text
            } else {
                replacementText = String(name)
                useSlots = false
            }
        }

        let offset = source.distance(from: source.startIndex,
                                     to: replacementRange.lowerBound)
        let edited = source.replacingCharacters(in: replacementRange,
                                                with: replacementText)
        let start = edited.index(edited.startIndex, offsetBy: offset)
        let templateStart = template.text.startIndex
        let slots: [Range<String.Index>]
        if useSlots {
            slots = template.slotRanges.map { local -> Range<String.Index> in
                let lowerOffset = template.text.distance(from: templateStart,
                                                         to: local.lowerBound)
                let length = template.text.distance(from: local.lowerBound,
                                                    to: local.upperBound)
                let lower = edited.index(start, offsetBy: lowerOffset)
                let upper = edited.index(lower, offsetBy: length)
                return lower..<upper
            }
        } else {
            slots = []
        }
        let caret = slots.first?.lowerBound
            ?? edited.index(start, offsetBy: replacementText.count)
        return ScriptEdit(text: edited, caret: caret, slots: slots)
    }
}
