// Script completion: a tolerant line scanner, ranked command and object
// suggestions, and the call templates they insert.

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

/// The result of accepting one suggestion: the new text, the caret and the
/// selected placeholder ranges inside `text`.
struct ScriptEdit: Equatable, Sendable {
    let text: String
    let caret: String.Index
    let slots: [Range<String.Index>]
}

/// Deterministic script completion: context detection for a half-typed line,
/// ranking, templates and insertion arithmetic.
enum ScriptCompletion {

    /// The most rows a completion list shows.
    static let maximumSuggestionCount = 12

    // MARK: - Context

    /// Returns where the caret sits on its line, or nil when the caret is
    /// inside quoted text, after a comment, inside a number, or outside the
    /// source. The line may be half-typed; the full parser is never called.
    static func context(in source: String, caret: String.Index) -> ScriptCompletionContext? {
        guard caret >= source.startIndex, caret <= source.endIndex else {
            return nil
        }
        let lineStart = source[..<caret].lastIndex(of: "\n")
            .map { source.index(after: $0) } ?? source.startIndex
        let lineEnd = source[caret...].firstIndex(of: "\n") ?? source.endIndex
        if inQuoteOrComment(source[lineStart..<caret]) {
            return nil
        }

        // Expand to the identifier around the caret.
        var tokenStart = caret
        while tokenStart > lineStart {
            let previous = source.index(before: tokenStart)
            guard isIdentifierCharacter(source[previous]) else {
                break
            }
            tokenStart = previous
        }
        var tokenEnd = caret
        while tokenEnd < lineEnd, isIdentifierCharacter(source[tokenEnd]) {
            tokenEnd = source.index(after: tokenEnd)
        }
        let token = String(source[tokenStart..<tokenEnd])
        // A token starting with a digit is a number, not a name.
        if let first = token.first, first.isNumber {
            return nil
        }

        let structure = scanStructure(source[lineStart..<tokenStart])
        let position: ScriptCompletionContext.Position
        if let frame = structure.stack.last {
            switch frame.kind {
            case .coordinates:
                position = .coordinates
            case .call(let command):
                position = .argument(command: command, index: frame.commas)
            }
        } else if structure.sawEquals {
            position = .afterEquals
        } else {
            position = .statement
        }
        return ScriptCompletionContext(
            position: position,
            prefix: String(source[tokenStart..<caret]),
            replacementRange: tokenStart..<tokenEnd,
            token: token
        )
    }

    /// Reports whether the text before the caret ends inside a quoted string
    /// or after an unquoted `#`.
    private static func inQuoteOrComment(_ text: Substring) -> Bool {
        var inQuote = false
        var escaped = false
        for character in text {
            if inQuote {
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inQuote = false
                }
            } else if character == "\"" {
                inQuote = true
            } else if character == "#" {
                return true
            }
        }
        return inQuote
    }

    /// One open parenthesis while the scanner walks a line.
    private struct Frame {
        enum Kind {
            case call(ScriptCommandID?)
            case coordinates
        }
        var kind: Kind
        var commas: Int
    }

    /// Walks the part of a line before the token and returns whether a
    /// top-level `=` appeared and which parentheses remain open.
    private static func scanStructure(_ text: Substring) -> (sawEquals: Bool, stack: [Frame]) {
        var stack: [Frame] = []
        var sawEquals = false
        var pending: String?
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character == "\"" {
                index = skipQuoted(text, from: text.index(after: index))
                pending = nil
                continue
            }
            if character == "#" {
                break
            }
            if character.isWhitespace {
                index = text.index(after: index)
                continue
            }
            if isIdentifierStart(character) {
                var name = ""
                while index < text.endIndex, isIdentifierCharacter(text[index]) {
                    name.append(text[index])
                    index = text.index(after: index)
                }
                pending = name
                continue
            }
            switch character {
            case "(":
                if let pending {
                    stack.append(Frame(kind: .call(ScriptCatalog.command(named: pending)?.id),
                                       commas: 0))
                } else {
                    stack.append(Frame(kind: .coordinates, commas: 0))
                }
                pending = nil
            case ",":
                if let last = stack.indices.last, case .call = stack[last].kind {
                    stack[last].commas += 1
                }
                pending = nil
            case ")":
                if !stack.isEmpty {
                    stack.removeLast()
                }
                pending = nil
            case "=":
                if stack.isEmpty {
                    sawEquals = true
                }
                pending = nil
            default:
                pending = nil
            }
            index = text.index(after: index)
        }
        return (sawEquals, stack)
    }

    /// Returns the index just past the closing quote of a quoted string.
    private static func skipQuoted(_ text: Substring, from start: String.Index) -> String.Index {
        var index = start
        var escaped = false
        while index < text.endIndex {
            let character = text[index]
            index = text.index(after: index)
            if escaped {
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "\"" {
                break
            }
        }
        return index
    }

    /// Reports whether a character may start an identifier.
    private static func isIdentifierStart(_ character: Character) -> Bool {
        character.isLetter || character == "_"
    }

    /// Reports whether a character may continue an identifier.
    private static func isIdentifierCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    // MARK: - Bindings

    /// Returns the objects bound by complete lines before the caret's line, in
    /// order, with a product inferred from the expression they assign.
    static func bindings(in source: String, before caret: String.Index) -> [ScriptObjectSummary] {
        guard caret >= source.startIndex, caret <= source.endIndex else {
            return []
        }
        let lineStart = source[..<caret].lastIndex(of: "\n")
            .map { source.index(after: $0) } ?? source.startIndex
        var result: [ScriptObjectSummary] = []
        for line in source[source.startIndex..<lineStart].split(separator: "\n",
                                                                omittingEmptySubsequences: false) {
            if let binding = binding(in: String(line)) {
                result.append(binding)
            }
        }
        return result
    }

    /// Reads `name = expression` from one complete line and infers what the
    /// expression builds from its first token.
    private static func binding(in line: String) -> ScriptObjectSummary? {
        let content = lineWithoutComment(line).trimmingCharacters(in: .whitespaces)
        guard let first = content.first, isIdentifierStart(first) else {
            return nil
        }
        var index = content.startIndex
        var name = ""
        while index < content.endIndex, isIdentifierCharacter(content[index]) {
            name.append(content[index])
            index = content.index(after: index)
        }
        while index < content.endIndex, content[index].isWhitespace {
            index = content.index(after: index)
        }
        guard index < content.endIndex, content[index] == "=" else {
            return nil
        }
        index = content.index(after: index)
        while index < content.endIndex, content[index].isWhitespace {
            index = content.index(after: index)
        }
        guard index < content.endIndex else {
            return nil
        }
        let product: ScriptProduct
        if content[index] == "(" {
            product = .point
        } else if isIdentifierStart(content[index]) {
            var word = ""
            var scan = index
            while scan < content.endIndex, isIdentifierCharacter(content[scan]) {
                word.append(content[scan])
                scan = content.index(after: scan)
            }
            product = ScriptCatalog.command(named: word)?.produces ?? .object
        } else {
            product = .object
        }
        return ScriptObjectSummary(label: name, product: product)
    }

    /// Returns one line with an unquoted `#` comment removed.
    private static func lineWithoutComment(_ line: String) -> String {
        var result = ""
        var inQuote = false
        var escaped = false
        for character in line {
            if inQuote {
                result.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inQuote = false
                }
            } else if character == "\"" {
                inQuote = true
                result.append(character)
            } else if character == "#" {
                break
            } else {
                result.append(character)
            }
        }
        return result
    }

    // MARK: - Suggestions

    /// Returns the ranked suggestions for one context, capped at
    /// `maximumSuggestionCount`. `objects` come from the sketch, `bindings`
    /// from earlier lines of the script, and `recent` holds accepted commands.
    static func suggestions(for context: ScriptCompletionContext,
                            objects: [ScriptObjectSummary] = [],
                            bindings: [ScriptObjectSummary] = [],
                            recent: [ScriptCommandID] = []) -> [ScriptCompletionSuggestion] {
        let expectation = expectation(for: context.position)
        if case .none = expectation {
            return []
        }
        let expected: ScriptArgument?
        if case .kind(let argument) = expectation {
            expected = argument
        } else {
            expected = nil
        }

        var candidates: [Candidate] = []
        var order = 0
        let includeCommands: Bool
        let includeObjects: Bool
        switch context.position {
        case .statement:
            includeCommands = true
            includeObjects = false
        case .afterEquals, .argument:
            includeCommands = true
            includeObjects = true
        case .coordinates:
            includeCommands = false
            includeObjects = false
        }

        if includeCommands {
            for command in ScriptCatalog.commands {
                defer { order += 1 }
                guard let score = commandScore(command, query: context.prefix) else {
                    continue
                }
                var total = score
                if let expected {
                    total += compatibilityBonus(command.produces, for: expected)
                }
                if let recentIndex = recent.firstIndex(of: command.id) {
                    total += max(0, 20 - recentIndex * 5)
                }
                candidates.append(Candidate(
                    suggestion: ScriptCompletionSuggestion(
                        kind: .command(command.id),
                        title: command.name,
                        detail: signature(for: command),
                        template: template(for: command)
                    ),
                    score: total,
                    order: order
                ))
            }
        }

        if includeObjects {
            var seen: Set<String> = []
            for summary in objects + bindings {
                let key = fold(summary.label)
                guard !seen.contains(key) else {
                    continue
                }
                seen.insert(key)
                guard let score = labelScore(summary.label, query: context.prefix) else {
                    continue
                }
                defer { order += 1 }
                var total = score
                if let expected {
                    total += compatibilityBonus(summary.product, for: expected)
                }
                if summary.isSelected {
                    total += 30
                }
                candidates.append(Candidate(
                    suggestion: ScriptCompletionSuggestion(
                        kind: .object,
                        title: summary.label,
                        detail: productLabel(summary.product),
                        template: ScriptTemplate(summary.label)
                    ),
                    score: total,
                    order: order
                ))
            }
        }

        let sorted = candidates.sorted { left, right in
            if left.score != right.score {
                return left.score > right.score
            }
            let leftTitle = left.suggestion.title
            let rightTitle = right.suggestion.title
            if leftTitle.count != rightTitle.count {
                return leftTitle.count < rightTitle.count
            }
            let leftKey = leftTitle.lowercased()
            let rightKey = rightTitle.lowercased()
            if leftKey != rightKey {
                return leftKey < rightKey
            }
            return left.order < right.order
        }
        return Array(sorted.prefix(maximumSuggestionCount).map(\.suggestion))
    }

    /// What an argument position allows an identifier to be.
    private enum Expectation {
        case any
        case kind(ScriptArgument)
        case none
    }

    /// Resolves the expected argument kind from the caret position.
    private static func expectation(for position: ScriptCompletionContext.Position) -> Expectation {
        switch position {
        case .statement, .afterEquals, .coordinates:
            return .any
        case .argument(let command, let index):
            guard let command else {
                return .any
            }
            guard let spec = ScriptCatalog.command(id: command) else {
                return .any
            }
            if spec.variadic {
                return .kind(spec.arguments.last ?? .object)
            }
            if index < spec.arguments.count {
                let argument = spec.arguments[index]
                switch argument {
                case .number, .text, .solutionIndex:
                    return .none
                default:
                    return .kind(argument)
                }
            }
            if index < spec.arguments.count + spec.optionalCount {
                return .none
            }
            return .none
        }
    }

    /// One candidate before sorting.
    private struct Candidate {
        let suggestion: ScriptCompletionSuggestion
        let score: Int
        let order: Int
    }

    // MARK: - Ranking

    /// Folds case and diacritics for matching, so `a` finds `Ă`.
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Scores a command against the typed prefix, taking the best of its
    /// canonical name and aliases; aliases score fifty points lower.
    private static func commandScore(_ command: ScriptCommand, query: String) -> Int? {
        guard !query.isEmpty else {
            return 0
        }
        var best = matchScore(command.name, query: query, penalty: 0)
        for alias in command.aliases {
            if let score = matchScore(alias, query: query, penalty: 50) {
                best = max(best ?? Int.min, score)
            }
        }
        return best
    }

    /// Scores a name against the query: exact-case prefix beats
    /// case-insensitive prefix, which beats a camel/subsequence match.
    private static func matchScore(_ name: String, query: String, penalty: Int) -> Int? {
        let foldedName = fold(name)
        let foldedQuery = fold(query)
        let score: Int
        if name.hasPrefix(query) {
            score = 1000 - name.count
        } else if foldedName.hasPrefix(foldedQuery) {
            score = 800 - name.count
        } else if query.count >= 2,
                  let subsequence = subsequenceScore(query: foldedQuery,
                                                     in: foldedName,
                                                     original: name) {
            score = subsequence
        } else {
            return nil
        }
        return score - penalty
    }

    /// Scores an object label, which matches case- and diacritic-insensitively
    /// and has no aliases.
    private static func labelScore(_ label: String, query: String) -> Int? {
        guard !query.isEmpty else {
            return 0
        }
        return matchScore(label, query: query, penalty: 0)
    }

    /// Scores a subsequence match, rewarding word boundaries and penalising
    /// skipped characters, or nil when the query is not a subsequence.
    private static func subsequenceScore(query: String, in name: String,
                                         original: String) -> Int? {
        let needle = Array(query)
        let haystack = Array(name)
        let originalCharacters = Array(original)
        guard !needle.isEmpty, needle.count <= haystack.count else {
            return nil
        }
        let aligned = originalCharacters.count == haystack.count
        var matched = 0
        var previous = -2
        var gaps = 0
        var boundaries = 0
        for (index, character) in haystack.enumerated() where matched < needle.count {
            guard character == needle[matched] else {
                continue
            }
            if matched > 0 {
                gaps += max(0, index - previous - 1)
            }
            if index == 0 || (aligned && originalCharacters[index].isUppercase) {
                boundaries += 1
            }
            previous = index
            matched += 1
        }
        guard matched == needle.count else {
            return nil
        }
        return min(590, max(400, 520 + boundaries * 10 - gaps * 2))
    }

    /// How well a produced kind fits an expected argument kind.
    private enum Compatibility {
        case compatible
        case unknown
        case mismatch
    }

    /// Scores a candidate's product against the expected argument kind.
    private static func compatibilityBonus(_ product: ScriptProduct,
                                           for argument: ScriptArgument) -> Int {
        switch compatibility(product, for: argument) {
        case .compatible:
            return 100
        case .unknown:
            return 40
        case .mismatch:
            return 0
        }
    }

    /// Classifies a product against an argument kind; an unidentified object
    /// ranks below a matching kind but is still offered.
    private static func compatibility(_ product: ScriptProduct,
                                      for argument: ScriptArgument) -> Compatibility {
        switch argument {
        case .number, .text, .solutionIndex:
            return .mismatch
        case .object:
            return .compatible
        case .point, .pointOrNumber:
            if product == .point {
                return .compatible
            }
            return product == .object ? .unknown : .mismatch
        case .path:
            switch product {
            case .straight, .circle, .arc, .polygon:
                return .compatible
            case .object:
                return .unknown
            default:
                return .mismatch
            }
        case .straight:
            if product == .straight {
                return .compatible
            }
            return product == .object ? .unknown : .mismatch
        case .circle:
            if product == .circle {
                return .compatible
            }
            return product == .object ? .unknown : .mismatch
        case .arc:
            if product == .arc {
                return .compatible
            }
            return product == .object ? .unknown : .mismatch
        case .polygon:
            if product == .polygon {
                return .compatible
            }
            return product == .object ? .unknown : .mismatch
        }
    }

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

/// Helpers for the `<#…#>` argument placeholders template completion inserts.
enum ScriptSnippet {

    /// Returns every placeholder range in `text`, in order.
    static func placeholderRanges(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var search = text.startIndex
        while let open = text.range(of: "<#", range: search..<text.endIndex),
              let close = text.range(of: "#>", range: open.upperBound..<text.endIndex) {
            ranges.append(open.lowerBound..<close.upperBound)
            search = close.upperBound
        }
        return ranges
    }

    /// Reports whether `text` holds a placeholder waiting to be filled.
    static func hasPlaceholder(_ text: String) -> Bool {
        !placeholderRanges(in: text).isEmpty
    }

    /// Returns the range of the line containing `index`, without its newline.
    static func lineRange(in text: String,
                          containing index: String.Index) -> Range<String.Index> {
        let start = text[..<index].lastIndex(of: "\n")
            .map { text.index(after: $0) } ?? text.startIndex
        let end = text[index...].firstIndex(of: "\n") ?? text.endIndex
        return start..<end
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
