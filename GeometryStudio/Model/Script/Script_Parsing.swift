// Parsing, tokenizing and live diagnostics for script text.

import Foundation

// MARK: - Reading

extension SketchScript {

    // MARK: - Tokens

    /// A single lexical token from one line.
    private enum Token {
        case identifier(String)
        case number(Double)
        case text(String)
        case symbol(Character)
    }

    /// Describes a token for an error message, naming identifiers and symbols
    /// as the user typed them.
    private static func describe(_ token: Token) -> String {
        switch token {
        case .identifier(let name):
            return "“\(name)”"
        case .number(let value):
            return numberText(value)
        case .text(let text):
            return quoted(text)
        case .symbol(let symbol):
            return "“\(symbol)”"
        }
    }

    /// Returns live diagnostics for a script without changing the sketch.
    /// Placeholders are masked as wildcard references so partly filled snippets
    /// validate their typed arguments instead of reporting `<` syntax errors.
    static func diagnostics(in source: String,
                            existing: [String: ScriptProduct] = [:]) -> [Diagnostic] {
        let ranges = ScriptSnippet.placeholderRanges(in: source)
        var masked = ""
        var last = source.startIndex
        var placeholderNames: Set<String> = []
        for (offset, range) in ranges.enumerated() {
            masked.append(contentsOf: source[last..<range.lowerBound])
            let name = "__slot\(offset)"
            placeholderNames.insert(name)
            masked.append(name)
            last = range.upperBound
        }
        masked.append(contentsOf: source[last...])
        let parsed: [Statement]
        do {
            parsed = try statements(in: masked)
        } catch let error as ScriptError {
            return [Diagnostic(line: error.line, message: error.message,
                               term: nil, severity: .error)]
        } catch {
            return [Diagnostic(line: 0, message: Strings.Script.unreadableScript,
                               term: nil, severity: .error)]
        }
        var analyzer = ScriptDiagnosticAnalyzer(existing: existing,
                                                placeholders: placeholderNames)
        return analyzer.analyze(parsed)
    }

    /// Splits a script into statements, dropping blank lines and comments, and
    /// throws the first syntax error with its line number.
    static func statements(in source: String) throws -> [Statement] {
        var result: [Statement] = []
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        for (offset, line) in lines.enumerated() {
            let lineNumber = offset + 1
            // An empty or comment-only line carries no statement.
            let tokens = try tokenize(String(line), line: lineNumber)
            if tokens.isEmpty {
                continue
            }
            var parser = LineParser(tokens: tokens, line: lineNumber)
            result.append(try parser.parseStatement())
        }
        return result
    }

    /// Splits one line into tokens, ending at an unquoted `#`. Sign-prefixed
    /// numbers keep their sign so a coordinate such as `-2` reads as one value.
    private static func tokenize(_ line: String, line lineNumber: Int) throws -> [Token] {
        var tokens: [Token] = []
        let characters = Array(line)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "#" {
                break
            }
            if character.isWhitespace {
                index += 1
                continue
            }
            if character == "\"" {
                let pair = try readText(characters, from: index + 1, line: lineNumber)
                tokens.append(.text(pair.text))
                index = pair.end
                continue
            }
            if character.isLetter || character == "_" {
                var name = ""
                while index < characters.count, isNameBody(characters[index]) {
                    name.append(characters[index])
                    index += 1
                }
                tokens.append(.identifier(name))
                continue
            }
            if isNumberStart(characters, at: index) {
                var text = ""
                while index < characters.count, isNumberBody(characters[index]) {
                    text.append(characters[index])
                    index += 1
                }
                guard let value = Double(text) else {
                    throw ScriptError(line: lineNumber, message: Strings.Script.notANumber(text))
                }
                tokens.append(.number(value))
                continue
            }
            if "(),=|:".contains(character) {
                tokens.append(.symbol(character))
                index += 1
                continue
            }
            throw ScriptError(line: lineNumber,
                              message: Strings.Script.unexpectedCharacter(String(character)))
        }
        return tokens
    }

    /// Reads a quoted string, honouring `\\` and `\"`, and returns it with the
    /// index just past the closing quote.
    private static func readText(_ characters: [Character], from start: Int,
                                 line: Int) throws -> (text: String, end: Int) {
        var index = start
        var text = ""
        while index < characters.count {
            let character = characters[index]
            if character == "\\", index + 1 < characters.count {
                let next = characters[index + 1]
                if next == "n" {
                    text.append("\n")
                } else {
                    text.append(next)
                }
                index += 2
                continue
            }
            if character == "\"" {
                return (text, index + 1)
            }
            text.append(character)
            index += 1
        }
        throw ScriptError(line: line, message: Strings.Script.unterminatedText)
    }

    /// Reports whether a number can start at `index`: a digit, a dot before one,
    /// or a sign before either.
    private static func isNumberStart(_ characters: [Character], at index: Int) -> Bool {
        let character = characters[index]
        if character.isNumber {
            return true
        }
        if character == "." {
            return index + 1 < characters.count && characters[index + 1].isNumber
        }
        if character == "-" || character == "+" {
            guard index + 1 < characters.count else {
                return false
            }
            let next = characters[index + 1]
            if next.isNumber {
                return true
            }
            if next == "." {
                return index + 2 < characters.count && characters[index + 2].isNumber
            }
        }
        return false
    }

    /// Reports whether a character may continue an identifier.
    private static func isNameBody(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    /// Reports whether a character may continue a number literal. A sign is
    /// accepted so exponents such as `1e-3` read as one value.
    private static func isNumberBody(_ character: Character) -> Bool {
        character.isNumber || character == "." || character == "e" || character == "E"
            || character == "+" || character == "-"
    }

    /// A recursive-descent parser for one line of script.
    private struct LineParser {
        let tokens: [Token]
        let line: Int
        var index = 0

        /// Creates a parser over one line's tokens and its source line number.
        init(tokens: [Token], line: Int) {
            self.tokens = tokens
            self.line = line
        }

        /// Reads a statement in one of the coordinate forms (`A = (x, y)`,
        /// `A(x|y)`, `A:(x, y)`) or as a bare expression, then rejects any
        /// tokens left over.
        mutating func parseStatement() throws -> Statement {
            var name: String?
            var prefixedCoordinates: SketchScript.Expression?
            if case .identifier(let candidate)? = peek() {
                if peekSymbol(offset: 1) == "=" {
                    name = candidate
                    index += 2
                } else if peekSymbol(offset: 1) == ":" {
                    name = candidate
                    index += 2
                    prefixedCoordinates = try parseCoordinatePair()
                } else if peekSymbol(offset: 1) == "(",
                          case .number? = peek(offset: 2),
                          peekSymbol(offset: 3) == "|",
                          ScriptCatalog.command(named: candidate) == nil {
                    name = candidate
                    index += 1
                    prefixedCoordinates = try parseCoordinatePair()
                }
            }
            let expression = try prefixedCoordinates ?? parseExpression()
            guard index == tokens.count else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: Strings.Script.unexpected(SketchScript.describe(tokens[index]))
                )
            }
            return Statement(name: name, expression: expression, line: line)
        }

        /// Reads one expression: a coordinate pair, a command call, a name, a
        /// number or quoted text.
        mutating func parseExpression() throws -> SketchScript.Expression {
            guard let token = peek() else {
                throw SketchScript.ScriptError(line: line,
                                               message: Strings.Script.missingExpression)
            }
            switch token {
            case .number(let value):
                index += 1
                return .number(value)
            case .text(let text):
                index += 1
                return .text(text)
            case .identifier(let name):
                index += 1
                guard peekSymbol() == "(" else {
                    return .reference(name)
                }
                return .call(name: name, arguments: try parseArguments())
            case .symbol(let symbol):
                guard symbol == "(" else {
                    throw SketchScript.ScriptError(
                        line: line,
                        message: Strings.Script.unexpected(SketchScript.describe(token))
                    )
                }
                return try parseCoordinatePair()
            }
        }

        /// Reads a coordinate pair `(x, y)` or `(x|y)` and returns it as a
        /// coordinates expression.
        mutating func parseCoordinatePair() throws -> SketchScript.Expression {
            try expectSymbol("(")
            let x = try parseNumber(what: Strings.Script.xCoordinate)
            if peekSymbol() == "|" {
                index += 1
            } else {
                try expectSymbol(",")
            }
            let y = try parseNumber(what: Strings.Script.yCoordinate)
            try expectSymbol(")")
            return .coordinates(x: x, y: y)
        }

        /// Reads a bracketed argument list, which may be empty.
        mutating func parseArguments() throws -> [SketchScript.Expression] {
            try expectSymbol("(")
            var arguments: [SketchScript.Expression] = []
            if peekSymbol() == ")" {
                index += 1
                return arguments
            }
            while true {
                arguments.append(try parseExpression())
                guard peekSymbol() == "," else {
                    break
                }
                index += 1
            }
            try expectSymbol(")")
            return arguments
        }

        /// Reads one numeric token or fails with a message naming the value it
        /// was standing in for.
        mutating func parseNumber(what description: String) throws -> Double {
            guard case .number(let value)? = peek() else {
                throw SketchScript.ScriptError(line: line,
                                               message: Strings.Script.missing(description))
            }
            index += 1
            return value
        }

        /// Consumes the expected symbol or fails.
        mutating func expectSymbol(_ symbol: Character) throws {
            guard peekSymbol() == symbol else {
                throw SketchScript.ScriptError(line: line,
                                               message: Strings.Script.missingSymbol(String(symbol)))
            }
            index += 1
        }

        /// Returns the token `offset` places ahead without consuming it.
        func peek(offset: Int = 0) -> Token? {
            let position = index + offset
            guard position < tokens.count else {
                return nil
            }
            return tokens[position]
        }

        /// Returns the symbol `offset` places ahead, or nil when it is absent or
        /// not a symbol.
        func peekSymbol(offset: Int = 0) -> Character? {
            guard case .symbol(let symbol)? = peek(offset: offset) else {
                return nil
            }
            return symbol
        }
    }
}
