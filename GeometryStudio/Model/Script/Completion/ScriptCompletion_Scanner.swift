// Script completion: a tolerant scanner for the half-typed line and for
// the bindings earlier lines establish.

import Foundation

extension ScriptCompletion {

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
            case "|":
                // An unknown name followed by a pipe is the `A(x|y)` point
                // binding, so its parentheses hold coordinates, not arguments.
                if let last = stack.indices.last,
                   case .call(let command) = stack[last].kind,
                   command == nil {
                    stack[last].kind = .coordinates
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

    /// Reads a coordinate pair `(x, y)` or `(x|y)` starting at `open` and
    /// requires it to reach the end of `content`. When `pipeOnly` is true,
    /// only the pipe form is accepted, matching the `name(x|y)` binding.
    private static func isCoordinatePair(in content: String,
                                         from open: String.Index,
                                         pipeOnly: Bool) -> Bool {
        guard open < content.endIndex, content[open] == "(" else {
            return false
        }
        var index = skipWhitespace(in: content,
                                   from: content.index(after: open))
        guard let afterX = endOfNumber(in: content, from: index) else {
            return false
        }
        index = skipWhitespace(in: content, from: afterX)
        guard index < content.endIndex else {
            return false
        }
        let separator = content[index]
        if pipeOnly {
            guard separator == "|" else {
                return false
            }
        } else {
            guard separator == "|" || separator == "," else {
                return false
            }
        }
        index = skipWhitespace(in: content,
                               from: content.index(after: index))
        guard let afterY = endOfNumber(in: content, from: index) else {
            return false
        }
        index = skipWhitespace(in: content, from: afterY)
        guard index < content.endIndex, content[index] == ")" else {
            return false
        }
        return content.index(after: index) == content.endIndex
    }

    /// Returns the index just past one number starting at `start`, or nil
    /// when no valid number begins there. Mirrors the script tokenizer's
    /// number grammar closely enough for binding detection.
    private static func endOfNumber(in content: String,
                                    from start: String.Index) -> String.Index? {
        guard start < content.endIndex else {
            return nil
        }
        var cursor = start
        if content[cursor] == "+" || content[cursor] == "-" {
            cursor = content.index(after: cursor)
            guard cursor < content.endIndex else {
                return nil
            }
        }
        if content[cursor] == "." {
            cursor = content.index(after: cursor)
            guard cursor < content.endIndex, content[cursor].isNumber else {
                return nil
            }
        } else if !content[cursor].isNumber {
            return nil
        }
        var index = start
        while index < content.endIndex, isNumberBody(content[index]) {
            index = content.index(after: index)
        }
        let text = String(content[start..<index])
        guard Double(text) != nil else {
            return nil
        }
        return index
    }

    /// Returns the first index at or after `start` that is not whitespace.
    private static func skipWhitespace(in content: String,
                                       from start: String.Index) -> String.Index {
        var index = start
        while index < content.endIndex, content[index].isWhitespace {
            index = content.index(after: index)
        }
        return index
    }

    /// Reports whether a character may continue a number literal, matching
    /// the script tokenizer.
    private static func isNumberBody(_ character: Character) -> Bool {
        character.isNumber || character == "." || character == "e"
            || character == "E" || character == "+" || character == "-"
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

    /// Reads a binding line (`name = expression`, `name(x|y)` or
    /// `name:(x, y)`) and infers what the expression builds from its first
    /// token.
    private static func binding(in line: String) -> ScriptObjectSummary? {
        let content = lineWithoutComment(line)
            .trimmingCharacters(in: .whitespacesAndNewlines)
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
        guard index < content.endIndex else {
            return nil
        }
        if content[index] == ":" {
            index = skipWhitespace(in: content,
                                   from: content.index(after: index))
            guard isCoordinatePair(in: content, from: index, pipeOnly: false) else {
                return nil
            }
            return ScriptObjectSummary(label: name, product: .point)
        }
        if content[index] == "(" {
            guard ScriptCatalog.command(named: name) == nil,
                  isCoordinatePair(in: content, from: index, pipeOnly: true) else {
                return nil
            }
            return ScriptObjectSummary(label: name, product: .point)
        }
        guard content[index] == "=" else {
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
}
