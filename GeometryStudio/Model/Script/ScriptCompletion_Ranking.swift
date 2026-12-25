// Script completion: expected argument kinds, candidate scoring and the
// deterministic ranking of commands and objects.

import Foundation

extension ScriptCompletion {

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
                guard let match = commandMatch(command, query: context.prefix) else {
                    continue
                }
                var total = match.score
                if let expected {
                    total += compatibilityBonus(command.produces, for: expected)
                }
                if let recentIndex = recent.firstIndex(of: command.id) {
                    total += max(0, 20 - recentIndex * 5)
                }
                var detail = signature(for: command)
                if let alias = match.alias {
                    let aliasText = String(format: String(localized: "Aliases: %@"), alias)
                    detail += " · " + aliasText
                }
                candidates.append(Candidate(
                    suggestion: ScriptCompletionSuggestion(
                        kind: .command(command.id),
                        title: command.name,
                        detail: detail,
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
            let leftKey = leftTitle.lowercased()
            let rightKey = rightTitle.lowercased()
            // An empty query outside an argument reads alphabetically; scored
            // matches and arguments put shorter names first so object labels
            // stay visible beside compatible commands.
            if !context.prefix.isEmpty || expected != nil,
               leftTitle.count != rightTitle.count {
                return leftTitle.count < rightTitle.count
            }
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

    /// One command match and the alias that produced it, when an alias won.
    private struct CommandMatch {
        let score: Int
        let alias: String?
    }

    /// Scores a command against the typed prefix, taking the best of its
    /// canonical name and aliases; aliases score fifty points lower.
    private static func commandMatch(_ command: ScriptCommand, query: String) -> CommandMatch? {
        guard !query.isEmpty else {
            return CommandMatch(score: 0, alias: nil)
        }
        var best: CommandMatch?
        if let score = matchScore(command.name, query: query, penalty: 0) {
            best = CommandMatch(score: score, alias: nil)
        }
        for alias in command.aliases {
            guard let score = matchScore(alias, query: query, penalty: 50) else {
                continue
            }
            if let current = best, current.score >= score {
                continue
            }
            best = CommandMatch(score: score, alias: alias)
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

    /// Returns the suffix to draw as grey inline ghost text when `prefix` is a
    /// case- and diacritic-insensitive prefix of the suggestion's title, or nil
    /// when there is nothing left to append.
    static func ghostSuffix(for suggestion: ScriptCompletionSuggestion,
                            prefix: String) -> String? {
        guard !prefix.isEmpty else {
            return nil
        }
        let title = suggestion.title
        guard title.count > prefix.count, fold(title).hasPrefix(fold(prefix)) else {
            return nil
        }
        let index = title.index(title.startIndex, offsetBy: prefix.count)
        return String(title[index...])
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
}
