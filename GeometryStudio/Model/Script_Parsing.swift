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
            if "(),=".contains(character) {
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

        /// Reads `name = expression` or a bare expression, then rejects any
        /// tokens left over.
        mutating func parseStatement() throws -> Statement {
            var name: String?
            if case .identifier(let candidate)? = peek(), peekSymbol(offset: 1) == "=" {
                name = candidate
                index += 2
            }
            let expression = try parseExpression()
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
                index += 1
                let x = try parseNumber(what: Strings.Script.xCoordinate)
                try expectSymbol(",")
                let y = try parseNumber(what: Strings.Script.yCoordinate)
                try expectSymbol(")")
                return .coordinates(x: x, y: y)
            }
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

/// Checks parsed statements for unknown names, wrong argument counts and
/// kinds, duplicate definitions and names the sketch already contains.
private struct ScriptDiagnosticAnalyzer {
    private enum Kind: Equatable {
        case number
        case text
        case product(ScriptProduct)
        case placeholder
    }

    private let existing: [String: ScriptProduct]
    private let placeholders: Set<String>
    private var bindings: [String: Kind] = [:]
    private var defined: Set<String> = []
    private var diagnostics: [SketchScript.Diagnostic] = []

    /// Creates an analyzer over the sketch's existing labels and placeholder
    /// wildcard names.
    init(existing: [String: ScriptProduct], placeholders: Set<String>) {
        self.existing = existing
        self.placeholders = placeholders
    }

    /// Analyzes statements top-to-bottom, stopping at the first error exactly
    /// like script execution does. Warnings do not stop the walk.
    mutating func analyze(_ statements: [SketchScript.Statement]) -> [SketchScript.Diagnostic] {
        for statement in statements {
            if !analyze(statement: statement) {
                break
            }
        }
        return diagnostics
    }

    /// Analyzes one statement and returns false when execution would stop.
    private mutating func analyze(statement: SketchScript.Statement) -> Bool {
        if let name = statement.name {
            if defined.contains(name) {
                report(.error, line: statement.line,
                       message: Strings.Script.definedTwice(name), term: name)
                return false
            }
            defined.insert(name)
            if let product = existingProduct(named: name) {
                bindings[name] = .product(product)
                report(.warning, line: statement.line,
                       message: Strings.Script.alreadyExists(name),
                       term: name)
                return true
            }
            guard let kind = analyze(statement.expression, line: statement.line) else {
                return false
            }
            switch kind {
            case .number, .text:
                report(.error, line: statement.line,
                       message: Strings.Script.mustNameAnObject(name), term: name)
                bindings[name] = kind
                return false
            default:
                bindings[name] = kind
                return true
            }
        }
        return analyze(statement.expression, line: statement.line) != nil
    }

    /// Analyzes one expression left-to-right and returns its kind, or nil when
    /// an error stops execution.
    private mutating func analyze(_ expression: SketchScript.Expression,
                                  line: Int) -> Kind? {
        switch expression {
        case .number:
            return .number
        case .text:
            return .text
        case .coordinates:
            return .product(.point)
        case .reference(let name):
            if placeholders.contains(name) {
                return .placeholder
            }
            if let kind = bindings[name] {
                return kind
            }
            if let product = existingProduct(named: name) {
                return .product(product)
            }
            report(.error, line: line, message: Strings.Script.unknownObject(name), term: name)
            return nil
        case .call(let name, let arguments):
            guard let spec = ScriptCatalog.command(named: name) else {
                report(.error, line: line, message: Strings.Script.unknownCommand(name), term: name)
                return nil
            }
            let minimum = spec.variadic ? spec.minimumArgumentCount : spec.arguments.count
            let maximum = spec.variadic ? Int.max : spec.arguments.count + spec.optionalCount
            guard arguments.count >= minimum, arguments.count <= maximum else {
                let message: String
                if spec.variadic {
                    message = Strings.Script.needsAtLeastArguments(name, minimum)
                } else if maximum > minimum {
                    message = Strings.Script.takesArgumentsRange(name, minimum, maximum)
                } else {
                    message = Strings.Script.takesArguments(name, minimum)
                }
                report(.error, line: line, message: message, term: name)
                return nil
            }

            // These two commands evaluate both objects, then accept the point
            // and line in either order.
            if spec.id == .perpendicularLine || spec.id == .parallelLine {
                guard let first = analyzeObject(arguments[0], spelling: name, line: line),
                      let second = analyzeObject(arguments[1], spelling: name, line: line) else {
                    return nil
                }
                if isResolved(first), isResolved(second) {
                    let valid = (compatible(first, .point) && compatible(second, .straight))
                        || (compatible(first, .straight) && compatible(second, .point))
                    guard valid else {
                        report(.error, line: line,
                               message: Strings.Script.needsPointAndStraight(name),
                               term: term(for: arguments[0]) ?? term(for: arguments[1]))
                        return nil
                    }
                }
                return .product(spec.produces)
            }

            // A tangent evaluates both objects, then its optional number, and
            // finally checks the point/circle pair.
            if spec.id == .tangent {
                guard let first = analyzeObject(arguments[0], spelling: name, line: line),
                      let second = analyzeObject(arguments[1], spelling: name, line: line) else {
                    return nil
                }
                if arguments.count == 3 {
                    guard let third = analyze(arguments[2], line: line) else {
                        return nil
                    }
                    if third != .placeholder, !compatible(third, .solutionIndex) {
                        report(.error, line: line,
                               message: Strings.Script.notAKind(name, describe(arguments[2]),
                                                                Strings.Script.aSolutionNumber),
                               term: term(for: arguments[2]))
                        return nil
                    }
                    if case .number(let raw) = arguments[2],
                       !raw.isFinite || raw < 1 || raw > 100 {
                        report(.error, line: line,
                               message: Strings.Script.needsTangentNumber(name),
                               term: name)
                        return nil
                    }
                }
                if isResolved(first), isResolved(second) {
                    let valid = (compatible(first, .point) && compatible(second, .circle))
                        || (compatible(first, .circle) && compatible(second, .circle))
                    guard valid else {
                        report(.error, line: line,
                               message: Strings.Script.needsPointAndCircle(name),
                               term: term(for: arguments[0]) ?? term(for: arguments[1]))
                        return nil
                    }
                }
                return .product(spec.produces)
            }

            // Evaluate and type-check every argument left-to-right.
            for index in arguments.indices {
                guard let kind = analyze(arguments[index], line: line) else {
                    return nil
                }
                guard let expected = expectedArgument(for: spec, at: index),
                      kind != .placeholder else {
                    continue
                }
                guard compatible(kind, expected) else {
                    report(.error, line: line,
                           message: Strings.Script.notAKind(name, describe(arguments[index]),
                                                            argumentDescription(expected)),
                           term: term(for: arguments[index]))
                    return nil
                }
            }

            if spec.id == .intersection, arguments.count == 3,
               case .number(let index) = arguments[2],
               !index.isFinite || index < 1 || index > 100 {
                report(.error, line: line,
                       message: Strings.Script.needsSolutionNumber(name), term: name)
                return nil
            }
            if spec.id == .circle, arguments.count == 2,
               case .number(let radius) = arguments[1],
               !radius.isFinite || radius <= 0 {
                report(.error, line: line,
                       message: Strings.Script.needsRadiusAboveZero(name), term: name)
                return nil
            }
            return .product(spec.produces)
        }
    }

    /// Evaluates one argument and requires it to resolve to an object.
    private mutating func analyzeObject(_ expression: SketchScript.Expression,
                                        spelling: String, line: Int) -> Kind? {
        guard let kind = analyze(expression, line: line) else {
            return nil
        }
        switch kind {
        case .number, .text:
            report(.error, line: line,
                   message: Strings.Script.notAKind(spelling, describe(expression),
                                                    Strings.Script.anObject),
                   term: term(for: expression))
            return nil
        default:
            return kind
        }
    }

    /// Returns the argument kind expected at an index, including variadic and
    /// optional trailing arguments.
    private func expectedArgument(for spec: ScriptCommand, at index: Int) -> ScriptArgument? {
        if index < spec.arguments.count {
            return spec.arguments[index]
        }
        if spec.variadic {
            return spec.arguments.last
        }
        if spec.optionalCount > 0, index == spec.arguments.count {
            return .solutionIndex
        }
        return nil
    }

    /// Reports whether a value kind fits an argument kind. Placeholder slots
    /// fit every kind so partly filled snippets stay quiet.
    private func compatible(_ kind: Kind, _ argument: ScriptArgument) -> Bool {
        switch kind {
        case .placeholder:
            return true
        case .number:
            switch argument {
            case .number, .solutionIndex, .pointOrNumber:
                return true
            default:
                return false
            }
        case .text:
            return argument == .text
        case .product(let product):
            switch argument {
            case .number, .text, .solutionIndex:
                return false
            case .object:
                return true
            case .point, .pointOrNumber:
                return product == .point
            case .path:
                return product == .straight || product == .circle || product == .arc
                    || product == .polygon || product == .graph || product == .object
            case .straight:
                return product == .straight
            case .circle:
                return product == .circle
            case .arc:
                return product == .arc
            case .polygon:
                return product == .polygon
            }
        }
    }

    /// Reports whether an expression has a known kind, not a placeholder slot.
    private func isResolved(_ kind: Kind) -> Bool {
        kind != .placeholder
    }

    /// The phrase following "is not" for an expected argument kind.
    private func argumentDescription(_ argument: ScriptArgument) -> String {
        switch argument {
        case .number:
            return Strings.Script.aNumber
        case .text:
            return Strings.Script.text
        case .point:
            return Strings.Script.aPoint
        case .path:
            return Strings.Script.aPath
        case .straight:
            return Strings.Script.aStraightObject
        case .circle:
            return Strings.Script.aCircle
        case .arc:
            return Strings.Script.anArc
        case .polygon:
            return Strings.Script.aPolygon
        case .object:
            return Strings.Script.anObject
        case .solutionIndex:
            return Strings.Script.aSolutionNumber
        case .pointOrNumber:
            return Strings.Script.aPointOrANumber
        }
    }

    /// Describes an expression for an error message.
    private func describe(_ expression: SketchScript.Expression) -> String {
        switch expression {
        case .reference(let name):
            return name
        case .number(let value):
            return SketchScript.numberText(value)
        case .text(let text):
            return SketchScript.quoted(text)
        case .coordinates:
            return Strings.Script.aCoordinatePair
        case .call(let name, _):
            return "\(name)(…)"
        }
    }

    /// Returns the source term to underline for an expression, or nil to
    /// underline the whole line.
    private func term(for expression: SketchScript.Expression) -> String? {
        switch expression {
        case .reference(let name), .call(let name, _):
            return name
        default:
            return nil
        }
    }

    /// Finds an existing sketch object's product by exact or case-insensitive
    /// label.
    private func existingProduct(named name: String) -> ScriptProduct? {
        if let product = existing[name] {
            return product
        }
        return existing.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    /// Appends one diagnostic to the result.
    private mutating func report(_ severity: SketchScript.DiagnosticSeverity,
                                 line: Int, message: String, term: String? = nil) {
        diagnostics.append(SketchScript.Diagnostic(line: line, message: message,
                                                   term: term, severity: severity))
    }
}
