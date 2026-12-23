// Textual scripts: a sketch written as one command per line, the parser that
// reads it, the writer that rebuilds it from a sketch, and the runner that
// applies it to the model.

import Foundation

/// A construction written as text: one command per line, coordinates in the
/// canvas length unit, `#` starts a comment.
///
/// ```text
/// A = (1, 2)
/// B = (4, 2)
/// s = Segment(A, B)
/// PerpendicularLine(A, Line(A, B))
/// ```
///
/// A name before `=` labels the object the line creates, and a line whose name
/// already exists in the sketch is skipped, so a script can be extended and run
/// again without duplicating what it already built.
enum SketchScript {

    // MARK: - Errors and values

    /// A syntax or execution failure, reported with the line that caused it.
    struct ScriptError: Error, LocalizedError {
        var line: Int
        var message: String

        var errorDescription: String? {
            line > 0 ? "Line \(line): \(message)" : message
        }
    }

    /// Whether a live script diagnostic blocks running or only warns.
    enum DiagnosticSeverity: String, Sendable {
        case error
        case warning
    }

    /// One live problem found before running a script.
    struct Diagnostic: Equatable, Sendable {
        let line: Int
        let message: String
        let term: String?
        let severity: DiagnosticSeverity

        /// The message prefixed with its line number.
        var displayMessage: String {
            line > 0 ? "Line \(line): \(message)" : message
        }
    }

    /// What one expression resolves to while a script runs.
    enum Value {
        case object(UUID)
        case number(Double)
        case text(String)
    }

    /// One parsed expression: a command, a name, a number, quoted text or a
    /// coordinate pair.
    indirect enum Expression {
        case coordinates(x: Double, y: Double)
        case number(Double)
        case text(String)
        case reference(String)
        case call(name: String, arguments: [Expression])
    }

    /// One script line: an optional name to bind, the expression and the source
    /// line number used by error messages.
    struct Statement {
        var name: String?
        var expression: Expression
        var line: Int
    }

    /// What a run added, skipped and refused.
    struct Result {
        var created: [UUID] = []
        var skipped = 0
        var error: ScriptError?
    }

    // MARK: - Text helpers

    /// Formats a script number with up to six decimals, trimming trailing zeros
    /// and the locale-independent dot, so a written script reads back exactly.
    static func numberText(_ value: Double) -> String {
        guard value.isFinite else {
            return "0"
        }
        var text = String(format: "%.6f", value)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        if text == "-0" {
            return "0"
        }
        return text
    }

    /// Wraps text in double quotes, escaping backslashes and quotes so a caption
    /// or expression survives the parser unchanged.
    static func quoted(_ text: String) -> String {
        var out = "\""
        for character in text {
            if character == "\\" || character == "\"" {
                out.append("\\")
            }
            out.append(character)
        }
        out.append("\"")
        return out
    }

    /// Reports whether text can be a script name: a letter or underscore
    /// followed by letters, digits or underscores.
    static func isIdentifier(_ text: String) -> Bool {
        guard let first = text.first, first.isLetter || first == "_" else {
            return false
        }
        return text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// Returns the script command for a measurement, or nil when a measurement
    /// has no script form.
    static func command(for kind: MeasureKind) -> String? {
        switch kind {
        case .distance:
            return "Distance"
        case .length:
            return "Length"
        case .perimeter:
            return "Perimeter"
        case .circumference:
            return "Circumference"
        case .angle:
            return "AngleMeasure"
        case .arcAngle:
            return "ArcAngle"
        case .arcLength:
            return "ArcLength"
        case .area:
            return "Area"
        case .radius:
            return "Radius"
        case .ratio:
            return "Ratio"
        case .coordinates:
            return "Coordinates"
        case .abscissa:
            return "Abscissa"
        case .ordinate:
            return "Ordinate"
        case .polarDistance:
            return "PolarDistance"
        case .polarDirection:
            return "PolarDirection"
        case .coordinateDistance:
            return "CoordinateDistance"
        case .equation:
            return "Equation"
        case .slope:
            return "Slope"
        }
    }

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
}

// MARK: - Reading

extension SketchScript {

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
            return [Diagnostic(line: 0, message: "The script could not be read",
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
                    throw ScriptError(line: lineNumber, message: "\(text) is not a number")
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
                              message: "Unexpected character “\(character)”")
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
        throw ScriptError(line: line, message: "Unterminated text")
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
                    message: "Unexpected \(SketchScript.describe(tokens[index]))"
                )
            }
            return Statement(name: name, expression: expression, line: line)
        }

        /// Reads one expression: a coordinate pair, a command call, a name, a
        /// number or quoted text.
        mutating func parseExpression() throws -> SketchScript.Expression {
            guard let token = peek() else {
                throw SketchScript.ScriptError(line: line, message: "Missing expression")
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
                        message: "Unexpected \(SketchScript.describe(token))"
                    )
                }
                index += 1
                let x = try parseNumber(what: "x coordinate")
                try expectSymbol(",")
                let y = try parseNumber(what: "y coordinate")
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
                throw SketchScript.ScriptError(line: line, message: "Missing \(description)")
            }
            index += 1
            return value
        }

        /// Consumes the expected symbol or fails.
        mutating func expectSymbol(_ symbol: Character) throws {
            guard peekSymbol() == symbol else {
                throw SketchScript.ScriptError(line: line, message: "Missing “\(symbol)”")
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
                       message: "\(name) is defined twice", term: name)
                return false
            }
            defined.insert(name)
            if let product = existingProduct(named: name) {
                bindings[name] = .product(product)
                report(.warning, line: statement.line,
                       message: "\(name) already exists and will be skipped",
                       term: name)
                return true
            }
            guard let kind = analyze(statement.expression, line: statement.line) else {
                return false
            }
            switch kind {
            case .number, .text:
                report(.error, line: statement.line,
                       message: "\(name) must name an object", term: name)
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
            report(.error, line: line, message: "Unknown object \(name)", term: name)
            return nil
        case .call(let name, let arguments):
            guard let spec = ScriptCatalog.command(named: name) else {
                report(.error, line: line, message: "Unknown command \(name)", term: name)
                return nil
            }
            let minimum = spec.variadic ? spec.minimumArgumentCount : spec.arguments.count
            let maximum = spec.variadic ? Int.max : spec.arguments.count + spec.optionalCount
            guard arguments.count >= minimum, arguments.count <= maximum else {
                let message: String
                if spec.variadic {
                    message = "\(name) needs at least \(minimum) arguments"
                } else if maximum > minimum {
                    message = "\(name) takes \(minimum) to \(maximum) arguments"
                } else {
                    message = "\(name) takes \(minimum) argument\(minimum == 1 ? "" : "s")"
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
                               message: "\(name) needs a point and a straight object",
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
                               message: "\(name): \(describe(arguments[2])) is not a solution number",
                               term: term(for: arguments[2]))
                        return nil
                    }
                    if case .number(let raw) = arguments[2],
                       !raw.isFinite || raw < 1 || raw > 100 {
                        report(.error, line: line,
                               message: "\(name) needs a tangent number from 1 to 100",
                               term: name)
                        return nil
                    }
                }
                if isResolved(first), isResolved(second) {
                    let valid = (compatible(first, .point) && compatible(second, .circle))
                        || (compatible(first, .circle) && compatible(second, .circle))
                    guard valid else {
                        report(.error, line: line,
                               message: "\(name) needs a point and a circle, or two circles",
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
                           message: "\(name): \(describe(arguments[index])) is not \(argumentDescription(expected))",
                           term: term(for: arguments[index]))
                    return nil
                }
            }

            if spec.id == .intersection, arguments.count == 3,
               case .number(let index) = arguments[2],
               !index.isFinite || index < 1 || index > 100 {
                report(.error, line: line,
                       message: "\(name) needs a solution number from 1 to 100", term: name)
                return nil
            }
            if spec.id == .circle, arguments.count == 2,
               case .number(let radius) = arguments[1],
               !radius.isFinite || radius <= 0 {
                report(.error, line: line,
                       message: "\(name) needs a radius above zero", term: name)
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
                   message: "\(spelling): \(describe(expression)) is not an object",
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
            return "a number"
        case .text:
            return "text"
        case .point:
            return "a point"
        case .path:
            return "a path"
        case .straight:
            return "a straight object"
        case .circle:
            return "a circle"
        case .arc:
            return "an arc"
        case .polygon:
            return "a polygon"
        case .object:
            return "an object"
        case .solutionIndex:
            return "a solution number"
        case .pointOrNumber:
            return "a point or a number"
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
            return "a coordinate pair"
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

// MARK: - Writing

extension SketchModel {

    /// Writes the sketch as a script in draw order. Named objects become
    /// `name = …` lines, unnamed objects nothing else uses become bare
    /// commands, and unnamed parents are written inline into the command that
    /// needs them. Kinds without a script form leave a comment instead.
    func scriptText() -> String {
        let ordered = objects.sorted { $0.order < $1.order }
        // Two objects can share a label; only the first keeps the script name.
        var names: [UUID: String] = [:]
        var used: Set<String> = []
        for object in ordered where SketchScript.isIdentifier(object.label) {
            guard !used.contains(object.label) else {
                continue
            }
            used.insert(object.label)
            names[object.id] = object.label
        }
        var referenced: Set<UUID> = []
        for object in ordered {
            for parent in parents(of: object) {
                referenced.insert(parent)
            }
        }
        var lines: [String] = [
            "# Geometry Studio script",
            "# One command per line · coordinates in \(settings.lengthUnit.name.lowercased())",
            ""
        ]
        for object in ordered {
            guard let expression = scriptExpression(for: object, names: names, depth: 0) else {
                lines.append("# \(displayName(for: object)) has no script form")
                continue
            }
            if let name = names[object.id] {
                lines.append("\(name) = \(expression)")
            } else if !referenced.contains(object.id) {
                lines.append(expression)
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Builds the command text for one object, naming its parents through
    /// `names` or inlining them up to six levels deep.
    private func scriptExpression(for object: SketchObject,
                                  names: [UUID: String],
                                  depth: Int) -> String? {
        /// Resolves a parent to its name, or to its inlined command.
        func reference(_ id: UUID) -> String? {
            if let name = names[id] {
                return name
            }
            guard depth < 6, let parent = objectByID(id) else {
                return nil
            }
            return scriptExpression(for: parent, names: names, depth: depth + 1)
        }
        /// Builds `Command(a, b)` from a command and its parent ids.
        func call(_ command: String, _ ids: [UUID]) -> String? {
            var parts: [String] = []
            for id in ids {
                guard let text = reference(id) else {
                    return nil
                }
                parts.append(text)
            }
            return "\(command)(\(parts.joined(separator: ", ")))"
        }
        /// Formats a world length in the canvas unit.
        func lengthText(_ worldLength: Double) -> String {
            let unit = max(settings.lengthUnit.perUnit, 1e-6)
            return SketchScript.numberText(worldLength / unit)
        }

        switch object.kind {
        case .freePoint:
            guard let position = object.position else {
                return nil
            }
            let unit = max(settings.lengthUnit.perUnit, 1e-6)
            return "(\(SketchScript.numberText(position.x / unit)), "
                + "\(SketchScript.numberText(position.y / unit)))"

        case .midpoint(let a, let b):
            return call("Midpoint", [a, b])

        case .intersection(let a, let b, let index):
            guard index > 0, let first = reference(a), let second = reference(b) else {
                return call("Intersect", [a, b])
            }
            return "Intersect(\(first), \(second), \(index + 1))"

        case .segment(let a, let b):
            return call("Segment", [a, b])

        case .ray(let a, let b):
            return call("Ray", [a, b])

        case .line(let a, let b):
            return call("Line", [a, b])

        case .perpendicular(let line, let point):
            return call("PerpendicularLine", [point, line])

        case .parallel(let line, let point):
            return call("ParallelLine", [point, line])

        case .angleBisector(let a, let vertex, let c):
            return call("AngleBisector", [a, vertex, c])

        case .circle(let center, let through):
            return call("Circle", [center, through])

        case .circleRadius(let center, let radius):
            guard let centerName = reference(center) else {
                return nil
            }
            return "Circle(\(centerName), \(lengthText(radius)))"

        case .arcOnCircle(let circle, let start, let end):
            return call("Arc", [circle, start, end])

        case .arcThroughPoints(let a, let b, let c):
            return call("ArcThrough", [a, b, c])

        case .polygon(let vertices):
            return call("Polygon", vertices)

        case .angle(let a, let vertex, let c):
            return call("Angle", [a, vertex, c])

        case .measurement(let kind, let refs):
            guard let command = SketchScript.command(for: kind) else {
                return nil
            }
            return call(command, refs)

        case .functionPlot(let expression):
            return "Function(\(SketchScript.quoted(expression)))"

        case .construction(let kind):
            switch kind {
            case .perpendicularBisector(let a, let b):
                return call("PerpendicularBisector", [a, b])
            case .radicalAxis(let a, let b):
                return call("RadicalAxis", [a, b])
            case .tangentPointToCircle, .tangentCircleToCircle:
                return nil
            }

        case .vector(let kind):
            switch kind {
            case .fromPoints(let from, let to):
                return call("Vector", [from, to])
            case .sum:
                return nil
            }

        case .pointOnPath, .calculation, .caption, .transformed, .locus, .parameter,
             .coordinateSystem, .graph, .table:
            return nil
        }
    }
}

// MARK: - Running

extension SketchModel {

    /// Runs a script, creating the objects its lines describe. Lines whose name
    /// already exists are skipped, so an unchanged script run twice adds
    /// nothing; the new objects are selected and share one undo step.
    @discardableResult
    func runScript(_ source: String) -> SketchScript.Result {
        let statements: [SketchScript.Statement]
        do {
            statements = try SketchScript.statements(in: source)
        } catch let error as SketchScript.ScriptError {
            statusMessage = error.localizedDescription
            return SketchScript.Result(created: [], skipped: 0, error: error)
        } catch {
            // The parser throws only ScriptError; this keeps the call total.
            let message = "The script could not be read"
            statusMessage = message
            return SketchScript.Result(created: [], skipped: 0,
                                       error: SketchScript.ScriptError(line: 0, message: message))
        }
        var runner = ScriptRunner(model: self)
        let result = runner.run(statements)
        // Report the outcome in the status bar and hand the copies the selection.
        if let error = result.error {
            statusMessage = error.localizedDescription
        } else if result.created.isEmpty {
            statusMessage = result.skipped > 0 ? "Script already built" : "Script has no statements"
        } else {
            selection = result.created
            let count = result.created.count
            statusMessage = "Script added \(count) object\(count == 1 ? "" : "s")"
        }
        return result
    }
}

/// Applies parsed statements to one sketch, resolving names as it goes.
@MainActor
private struct ScriptRunner {
    let model: SketchModel
    /// Names bound by this run, keyed exactly as the script wrote them.
    var bindings: [String: UUID] = [:]
    var created: [UUID] = []
    var skipped = 0
    var checkpointed = false

    /// Creates a runner for one sketch.
    init(model: SketchModel) {
        self.model = model
    }

    /// Applies every statement in order and stops at the first failure, keeping
    /// what earlier lines built.
    mutating func run(_ statements: [SketchScript.Statement]) -> SketchScript.Result {
        for statement in statements {
            do {
                try apply(statement)
            } catch let error as SketchScript.ScriptError {
                return SketchScript.Result(created: created, skipped: skipped, error: error)
            } catch {
                // Every throw site uses ScriptError; this keeps the loop total.
                return SketchScript.Result(
                    created: created,
                    skipped: skipped,
                    error: SketchScript.ScriptError(line: statement.line,
                                                    message: "The statement failed")
                )
            }
        }
        return SketchScript.Result(created: created, skipped: skipped, error: nil)
    }

    /// Applies one statement: a name already in the sketch is skipped, a new
    /// name is bound to what the line creates.
    private mutating func apply(_ statement: SketchScript.Statement) throws {
        if let name = statement.name {
            if bindings[name] != nil {
                throw SketchScript.ScriptError(line: statement.line,
                                               message: "\(name) is defined twice")
            }
            // A name the sketch already answers to needs no second object.
            if let existing = objectMatching(label: name) {
                bindings[name] = existing
                skipped += 1
                return
            }
        }
        let value = try evaluate(statement.expression, line: statement.line,
                                 label: statement.name)
        if let name = statement.name {
            guard case .object(let id) = value else {
                throw SketchScript.ScriptError(line: statement.line,
                                               message: "\(name) must name an object")
            }
            bindings[name] = id
        }
    }

    /// Evaluates one expression, creating objects for coordinates and commands.
    /// Only a statement's own `label` reaches a created object; nested arguments
    /// stay unnamed.
    private mutating func evaluate(_ expression: SketchScript.Expression, line: Int,
                                   label: String? = nil) throws -> SketchScript.Value {
        switch expression {
        case .number(let value):
            return .number(value)
        case .text(let text):
            return .text(text)
        case .coordinates(let x, let y):
            return .object(try newPoint(x: x, y: y, label: label))
        case .reference(let name):
            guard let id = resolve(name) else {
                throw SketchScript.ScriptError(line: line, message: "Unknown object \(name)")
            }
            return .object(id)
        case .call(let name, let arguments):
            return .object(try newObject(command: name, arguments: arguments,
                                         line: line, label: label))
        }
    }

    /// Creates a free point from display-unit coordinates.
    private mutating func newPoint(x: Double, y: Double, label: String?) throws -> UUID {
        let unit = max(model.settings.lengthUnit.perUnit, 1e-6)
        return append(kind: .freePoint,
                      label: label ?? model.labelForNewPoint(),
                      position: Vec2(x * unit, y * unit),
                      dedupe: label == nil)
    }

    /// Dispatches one command to the object kind it builds.
    private mutating func newObject(command name: String,
                                    arguments list: [SketchScript.Expression],
                                    line: Int,
                                    label: String?) throws -> UUID {
        guard let spec = ScriptCatalog.command(named: name) else {
            throw SketchScript.ScriptError(line: line,
                                            message: "Unknown command \(name)")
        }
        let signature = name
        switch spec.id {
        case .point:
            let pair = try argumentCount(list, 2, signature, line)
            let x = try numberArgument(pair, 0, signature, line: line)
            let y = try numberArgument(pair, 1, signature, line: line)
            return try newPoint(x: x, y: y, label: label)

        case .segment, .ray, .line:
            let pair = try argumentCount(list, 2, signature, line)
            let a = try pointArgument(pair, 0, signature, line: line)
            let b = try pointArgument(pair, 1, signature, line: line)
            let kind: ObjectKind = spec.id == .segment ? .segment(a: a, b: b)
                : spec.id == .ray ? .ray(a: a, b: b) : .line(a: a, b: b)
            return append(kind: kind, label: label ?? "")

        case .midpoint:
            let pair = try argumentCount(list, 2, signature, line)
            let a = try pointArgument(pair, 0, signature, line: line)
            let b = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .midpoint(a: a, b: b), label: label ?? "")

        case .intersection:
            guard list.count == 2 || list.count == 3 else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: "\(signature) takes two objects and an optional solution number"
                )
            }
            let first = try pathArgument(list, 0, signature, line: line)
            let second = try pathArgument(list, 1, signature, line: line)
            var index = 0
            if list.count == 3 {
                let raw = try numberArgument(list, 2, signature, line: line)
                guard raw.isFinite, raw >= 1, raw <= 100 else {
                    throw SketchScript.ScriptError(
                        line: line,
                        message: "\(signature) needs a solution number from 1 to 100"
                    )
                }
                index = Int(raw) - 1
            }
            return append(kind: .intersection(a: first, b: second, index: index),
                          label: label ?? "")

        case .perpendicularLine:
            let pair = try argumentCount(list, 2, signature, line)
            let first = try objectArgument(pair, 0, signature, line: line)
            let second = try objectArgument(pair, 1, signature, line: line)
            if isPoint(first), let straight = straightObject(second) {
                return append(kind: .perpendicular(line: straight, point: first),
                              label: label ?? "")
            }
            if isPoint(second), let straight = straightObject(first) {
                return append(kind: .perpendicular(line: straight, point: second),
                              label: label ?? "")
            }
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature) needs a point and a straight object"
            )

        case .parallelLine:
            let pair = try argumentCount(list, 2, signature, line)
            let first = try objectArgument(pair, 0, signature, line: line)
            let second = try objectArgument(pair, 1, signature, line: line)
            if isPoint(first), let straight = straightObject(second) {
                return append(kind: .parallel(line: straight, point: first),
                              label: label ?? "")
            }
            if isPoint(second), let straight = straightObject(first) {
                return append(kind: .parallel(line: straight, point: second),
                              label: label ?? "")
            }
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature) needs a point and a straight object"
            )

        case .angleBisector:
            let triple = try argumentCount(list, 3, signature, line)
            let a = try pointArgument(triple, 0, signature, line: line)
            let vertex = try pointArgument(triple, 1, signature, line: line)
            let c = try pointArgument(triple, 2, signature, line: line)
            return append(kind: .angleBisector(a: a, vertex: vertex, c: c),
                          label: label ?? "")

        case .perpendicularBisector:
            let pair = try argumentCount(list, 2, signature, line)
            let a = try pointArgument(pair, 0, signature, line: line)
            let b = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .construction(.perpendicularBisector(a: a, b: b)),
                          label: label ?? "")

        case .circle:
            let pair = try argumentCount(list, 2, signature, line)
            let center = try pointArgument(pair, 0, signature, line: line)
            // A numeric second argument is a radius; a point sets the rim.
            if case .number = pair[1] {
                let radius = try numberArgument(pair, 1, signature, line: line)
                guard radius.isFinite, radius > 0 else {
                    throw SketchScript.ScriptError(
                        line: line,
                        message: "\(signature) needs a radius above zero"
                    )
                }
                let unit = max(model.settings.lengthUnit.perUnit, 1e-6)
                return append(kind: .circleRadius(center: center, radius: radius * unit),
                              label: label ?? "")
            }
            let through = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .circle(center: center, through: through),
                          label: label ?? "")

        case .arc:
            let triple = try argumentCount(list, 3, signature, line)
            let circle = try circleArgument(triple, 0, signature, line: line)
            let start = try pointArgument(triple, 1, signature, line: line)
            let end = try pointArgument(triple, 2, signature, line: line)
            return append(kind: .arcOnCircle(circle: circle, start: start, end: end),
                          label: label ?? "")

        case .arcThrough:
            let triple = try argumentCount(list, 3, signature, line)
            let a = try pointArgument(triple, 0, signature, line: line)
            let b = try pointArgument(triple, 1, signature, line: line)
            let c = try pointArgument(triple, 2, signature, line: line)
            return append(kind: .arcThroughPoints(a: a, b: b, c: c),
                          label: label ?? "")

        case .polygon:
            guard list.count >= 3 else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: "\(signature) needs at least three points"
                )
            }
            var vertices: [UUID] = []
            for index in list.indices {
                vertices.append(try pointArgument(list, index, signature, line: line))
            }
            return append(kind: .polygon(vertices: vertices), label: label ?? "")

        case .angle:
            let triple = try argumentCount(list, 3, signature, line)
            let a = try pointArgument(triple, 0, signature, line: line)
            let vertex = try pointArgument(triple, 1, signature, line: line)
            let c = try pointArgument(triple, 2, signature, line: line)
            // An unnamed angle takes its three point labels, as the tool does.
            let derived = "\(model.objectByID(a)?.label ?? "")"
                + "\(model.objectByID(vertex)?.label ?? "")"
                + "\(model.objectByID(c)?.label ?? "")"
            return append(kind: .angle(a: a, vertex: vertex, c: c),
                          label: label ?? derived,
                          dedupe: label == nil)

        case .vector:
            let pair = try argumentCount(list, 2, signature, line)
            let from = try pointArgument(pair, 0, signature, line: line)
            let to = try pointArgument(pair, 1, signature, line: line)
            return append(kind: .vector(.fromPoints(from: from, to: to)),
                          label: label ?? "")

        case .tangent:
            guard list.count == 2 || list.count == 3 else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: "\(signature) takes two objects and an optional tangent number"
                )
            }
            let first = try objectArgument(list, 0, signature, line: line)
            let second = try objectArgument(list, 1, signature, line: line)
            var index = 0
            if list.count == 3 {
                let raw = try numberArgument(list, 2, signature, line: line)
                guard raw.isFinite, raw >= 1, raw <= 100 else {
                    throw SketchScript.ScriptError(
                        line: line,
                        message: "\(signature) needs a tangent number from 1 to 100"
                    )
                }
                index = Int(raw) - 1
            }
            if isPoint(first), isCircle(second) {
                return append(kind: .construction(.tangentPointToCircle(point: first,
                                                                        circle: second,
                                                                        index: index)),
                              label: label ?? "")
            }
            if isCircle(first), isCircle(second) {
                return append(kind: .construction(.tangentCircleToCircle(a: first, b: second,
                                                                        index: index)),
                              label: label ?? "")
            }
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature) needs a point and a circle, or two circles"
            )

        case .radicalAxis:
            let pair = try argumentCount(list, 2, signature, line)
            let first = try circleArgument(pair, 0, signature, line: line)
            let second = try circleArgument(pair, 1, signature, line: line)
            return append(kind: .construction(.radicalAxis(a: first, b: second)),
                          label: label ?? "")

        case .distance, .length, .perimeter, .circumference, .angleMeasure,
             .arcAngle, .arcLength, .area, .radius, .ratio, .coordinates,
             .abscissa, .ordinate, .polarDistance, .polarDirection,
             .coordinateDistance, .equation, .slope:
            guard let kind = spec.measureKind else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: "\(signature) is not a measurement"
                )
            }
            return try newMeasurement(kind: kind, signature: signature,
                                      arguments: list, line: line, label: label)

        case .function:
            let single = try argumentCount(list, 1, signature, line)
            let expression = try textArgument(single, 0, signature, line: line)
            guard Expression(expression) != nil else {
                throw SketchScript.ScriptError(
                    line: line,
                    message: "\(signature) cannot read \(SketchScript.quoted(expression))"
                )
            }
            return append(kind: .functionPlot(expression), label: label ?? "")

        case .text:
            let triple = try argumentCount(list, 3, signature, line)
            let x = try numberArgument(triple, 0, signature, line: line)
            let y = try numberArgument(triple, 1, signature, line: line)
            let content = try textArgument(triple, 2, signature, line: line)
            let unit = max(model.settings.lengthUnit.perUnit, 1e-6)
            return append(kind: .caption(content), label: label ?? "",
                          position: Vec2(x * unit, y * unit))
        }
    }

    /// Builds one measurement from its kind and the objects it refers to.
    private mutating func newMeasurement(kind: MeasureKind, signature: String,
                                         arguments list: [SketchScript.Expression],
                                         line: Int, label: String?) throws -> UUID {
        var refs: [UUID] = []
        switch kind {
        case .distance:
            let pair = try argumentCount(list, 2, signature, line)
            refs = [try pointArgument(pair, 0, signature, line: line),
                    try pointArgument(pair, 1, signature, line: line)]
        case .length:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pathArgument(single, 0, signature, line: line)]
        case .perimeter:
            let single = try argumentCount(list, 1, signature, line)
            let id = try pathArgument(single, 0, signature, line: line)
            guard isPolygon(id) else {
                throw SketchScript.ScriptError(line: line,
                                               message: "\(signature) needs a polygon")
            }
            refs = [id]
        case .circumference:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try circleArgument(single, 0, signature, line: line)]
        case .angle:
            let triple = try argumentCount(list, 3, signature, line)
            refs = [try pointArgument(triple, 0, signature, line: line),
                    try pointArgument(triple, 1, signature, line: line),
                    try pointArgument(triple, 2, signature, line: line)]
        case .arcAngle:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try arcArgument(single, 0, signature, line: line)]
        case .arcLength:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try arcArgument(single, 0, signature, line: line)]
        case .area:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pathArgument(single, 0, signature, line: line)]
        case .radius:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try circleArgument(single, 0, signature, line: line)]
        case .ratio:
            let pair = try argumentCount(list, 2, signature, line)
            refs = [try pathArgument(pair, 0, signature, line: line),
                    try pathArgument(pair, 1, signature, line: line)]
        case .coordinates:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .abscissa:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .ordinate:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .polarDistance:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .polarDirection:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pointArgument(single, 0, signature, line: line)]
        case .coordinateDistance:
            let pair = try argumentCount(list, 2, signature, line)
            refs = [try pointArgument(pair, 0, signature, line: line),
                    try pointArgument(pair, 1, signature, line: line)]
        case .equation:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try pathArgument(single, 0, signature, line: line)]
        case .slope:
            let single = try argumentCount(list, 1, signature, line)
            refs = [try straightArgument(single, 0, signature, line: line)]
        }
        return append(kind: .measurement(kind, refs: refs), label: label ?? "")
    }

    // MARK: arguments

    /// Checks an argument count and returns the list unchanged.
    private func argumentCount(_ list: [SketchScript.Expression], _ count: Int,
                               _ signature: String, _ line: Int) throws
        -> [SketchScript.Expression] {
        guard list.count == count else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature) takes \(count) argument\(count == 1 ? "" : "s")"
            )
        }
        return list
    }

    /// Evaluates one argument and requires it to resolve to an object.
    private mutating func objectArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> UUID {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: "\(signature) needs more arguments")
        }
        let value = try evaluate(list[index], line: line)
        guard case .object(let id) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not an object"
            )
        }
        return id
    }

    /// Evaluates one argument and requires a point.
    private mutating func pointArgument(_ list: [SketchScript.Expression], _ index: Int,
                                        _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard isPoint(id) else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not a point"
            )
        }
        return id
    }

    /// Evaluates one argument and requires any object that draws a path.
    private mutating func pathArgument(_ list: [SketchScript.Expression], _ index: Int,
                                       _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard model.evaluated(id).path != nil else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not a path"
            )
        }
        return id
    }

    /// Evaluates one argument and requires a straight path.
    private mutating func straightArgument(_ list: [SketchScript.Expression], _ index: Int,
                                           _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard straightObject(id) != nil else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not a straight object"
            )
        }
        return id
    }

    /// Evaluates one argument and requires a circle.
    private mutating func circleArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard isCircle(id) else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not a circle"
            )
        }
        return id
    }

    /// Evaluates one argument and requires an arc.
    private mutating func arcArgument(_ list: [SketchScript.Expression], _ index: Int,
                                      _ signature: String, line: Int) throws -> UUID {
        let id = try objectArgument(list, index, signature, line: line)
        guard let path = model.evaluated(id).path, case .arc = path else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not an arc"
            )
        }
        return id
    }

    /// Evaluates one argument and requires a number.
    private mutating func numberArgument(_ list: [SketchScript.Expression], _ index: Int,
                                         _ signature: String, line: Int) throws -> Double {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: "\(signature) needs more arguments")
        }
        let value = try evaluate(list[index], line: line)
        guard case .number(let number) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not a number"
            )
        }
        return number
    }

    /// Evaluates one argument and requires quoted text.
    private mutating func textArgument(_ list: [SketchScript.Expression], _ index: Int,
                                       _ signature: String, line: Int) throws -> String {
        guard index < list.count else {
            throw SketchScript.ScriptError(line: line,
                                           message: "\(signature) needs more arguments")
        }
        let value = try evaluate(list[index], line: line)
        guard case .text(let text) = value else {
            throw SketchScript.ScriptError(
                line: line,
                message: "\(signature): \(describe(list[index])) is not text"
            )
        }
        return text
    }

    // MARK: resolution and checks

    /// Describes an argument for an error message.
    private func describe(_ expression: SketchScript.Expression) -> String {
        switch expression {
        case .reference(let name):
            return name
        case .number(let value):
            return SketchScript.numberText(value)
        case .text(let text):
            return SketchScript.quoted(text)
        case .coordinates:
            return "a coordinate pair"
        case .call(let name, _):
            return "\(name)(…)"
        }
    }

    /// Resolves a name through this run's bindings, then exact labels, then
    /// case-insensitive labels.
    private func resolve(_ name: String) -> UUID? {
        if let id = bindings[name] {
            return id
        }
        if let object = model.objects.first(where: { $0.label == name }) {
            return object.id
        }
        return model.objects.first {
            $0.label.caseInsensitiveCompare(name) == .orderedSame
        }?.id
    }

    /// Finds an object the name already refers to in the sketch, so a repeated
    /// run can skip it.
    private func objectMatching(label: String) -> UUID? {
        if let object = model.objects.first(where: { $0.label == label }) {
            return object.id
        }
        return model.objects.first {
            $0.label.caseInsensitiveCompare(label) == .orderedSame
        }?.id
    }

    /// Returns whether an object resolves to a point.
    private func isPoint(_ id: UUID) -> Bool {
        model.evaluated(id).point != nil
    }

    /// Returns whether an object resolves to a circle.
    private func isCircle(_ id: UUID) -> Bool {
        guard let path = model.evaluated(id).path, case .circle = path else {
            return false
        }
        return true
    }

    /// Returns whether an object resolves to a polygon.
    private func isPolygon(_ id: UUID) -> Bool {
        guard let path = model.evaluated(id).path, case .polygon = path else {
            return false
        }
        return true
    }

    /// Returns the object when it draws a straight path, so a perpendicular or
    /// parallel command can name its direction.
    private func straightObject(_ id: UUID) -> UUID? {
        model.evaluated(id).path?.straight == nil ? nil : id
    }

    /// Appends a new object to the sketch, opening the run's single undo step
    /// before the first one lands. An unnamed line reuses an identical object
    /// instead of adding a copy, so pressing Run twice cannot pile up
    /// duplicates; a named line always creates, because the name is the reason
    /// it exists.
    private mutating func append(kind: ObjectKind, label: String,
                                 position: Vec2? = nil,
                                 dedupe: Bool? = nil) -> UUID {
        let shouldDedupe = dedupe ?? label.isEmpty
        if shouldDedupe, let existing = model.objects.first(where: {
            $0.kind == kind && $0.position == position
        }) {
            skipped += 1
            return existing.id
        }
        if !checkpointed {
            checkpointed = true
            model.checkpoint(String(localized: "Run Script"))
        }
        var object = model.makeObject(kind: kind)
        object.label = label
        object.position = position
        object.order = (model.objects.map(\.order).max() ?? 0) + 1
        object.showLabel = model.isLabelWorthy(kind)
        model.objects.append(object)
        created.append(object.id)
        return object.id
    }
}

// MARK: - Syntax

/// The lexical class of a script token for editor colouring.
enum ScriptSyntaxKind: Equatable, Sendable, CaseIterable {
    case comment
    case string
    case number
    case command
    case identifier
    case placeholder
}

/// Light and dark `0xRRGGBB` inks for one syntax token.
struct ScriptSyntaxInk: Equatable, Sendable {
    let light: UInt32
    let dark: UInt32
}

extension ScriptSyntaxKind {
    /// The editor ink for this token in each appearance; every colour keeps
    /// at least 4.5:1 contrast against its appearance's text background.
    var ink: ScriptSyntaxInk {
        switch self {
        case .comment:
            return ScriptSyntaxInk(light: 0x5A6675, dark: 0xA3AEBB)
        case .string:
            return ScriptSyntaxInk(light: 0x187A3C, dark: 0x7EE787)
        case .number:
            return ScriptSyntaxInk(light: 0x9A4A00, dark: 0xFFB26B)
        case .command:
            return ScriptSyntaxInk(light: 0x0B57D0, dark: 0x7CB7FF)
        case .identifier:
            return ScriptSyntaxInk(light: 0x0E6B73, dark: 0x5FD3DC)
        case .placeholder:
            return ScriptSyntaxInk(light: 0x55616E, dark: 0x9AA7B4)
        }
    }
}

/// One coloured UTF-16 range in a script.
struct ScriptSyntaxSpan: Equatable, Sendable {
    let range: NSRange
    let kind: ScriptSyntaxKind
}

/// What the text around a caret is doing for auto-close decisions.
enum ScriptTextContext: Equatable, Sendable {
    case code
    case string
    case comment
}

/// Pure script text helpers for syntax highlighting, bracket/quote matching
/// and editor auto-close. They mirror the parser's strings, comments and
/// `<#…#>` placeholders without changing the text.
enum ScriptSyntax {

    /// Returns lexical spans in source order, leaving punctuation and
    /// whitespace uncoloured.
    static func spans(in text: String) -> [ScriptSyntaxSpan] {
        let ns = text as NSString
        let length = ns.length
        var result: [ScriptSyntaxSpan] = []
        var index = 0
        while index < length {
            let character = ns.character(at: index)
            if character == 10 {
                index += 1
                continue
            }
            if character == 35 {
                let start = index
                while index < length, ns.character(at: index) != 10 {
                    index += 1
                }
                result.append(ScriptSyntaxSpan(
                    range: NSRange(location: start, length: index - start),
                    kind: .comment
                ))
                continue
            }
            if character == 34 {
                let start = index
                index += 1
                var escaped = false
                while index < length {
                    let current = ns.character(at: index)
                    if current == 10 {
                        break
                    }
                    if escaped {
                        escaped = false
                        index += 1
                        continue
                    }
                    if current == 92 {
                        escaped = true
                        index += 1
                        continue
                    }
                    index += 1
                    if current == 34 {
                        break
                    }
                }
                result.append(ScriptSyntaxSpan(
                    range: NSRange(location: start, length: index - start),
                    kind: .string
                ))
                continue
            }
            if character == 60, index + 1 < length,
               ns.character(at: index + 1) == 35,
               let end = placeholderEnd(in: ns, from: index, limit: length) {
                result.append(ScriptSyntaxSpan(
                    range: NSRange(location: index, length: end - index),
                    kind: .placeholder
                ))
                index = end
                continue
            }
            if isIdentifierStart(character) {
                let start = index
                index += 1
                while index < length, isIdentifierBody(ns.character(at: index)) {
                    index += 1
                }
                let name = ns.substring(with: NSRange(location: start, length: index - start))
                var lookahead = index
                while lookahead < length {
                    let next = ns.character(at: lookahead)
                    if next == 32 || next == 9 {
                        lookahead += 1
                    } else {
                        break
                    }
                }
                let isCall = lookahead < length && ns.character(at: lookahead) == 40
                    && ScriptCatalog.command(named: name) != nil
                result.append(ScriptSyntaxSpan(
                    range: NSRange(location: start, length: index - start),
                    kind: isCall ? .command : .identifier
                ))
                continue
            }
            if isNumberStart(in: ns, at: index, limit: length) {
                let start = index
                index += 1
                while index < length, isNumberBody(ns.character(at: index)) {
                    index += 1
                }
                result.append(ScriptSyntaxSpan(
                    range: NSRange(location: start, length: index - start),
                    kind: .number
                ))
                continue
            }
            index += 1
        }
        return result
    }

    /// Returns whether an offset is in code, a string or a comment on its line.
    static func context(in text: String, at offset: Int) -> ScriptTextContext {
        let ns = text as NSString
        let length = ns.length
        let location = min(max(offset, 0), length)
        let bounds = lineBounds(in: ns, containing: location)
        var inString = false
        var escaped = false
        var index = bounds.start
        while index < location {
            let character = ns.character(at: index)
            if inString {
                if escaped {
                    escaped = false
                    index += 1
                    continue
                }
                if character == 92 {
                    escaped = true
                    index += 1
                    continue
                }
                if character == 34 {
                    inString = false
                }
                index += 1
                continue
            }
            if character == 35 {
                return .comment
            }
            if character == 34 {
                inString = true
                index += 1
                continue
            }
            if character == 60, index + 1 < bounds.end,
               ns.character(at: index + 1) == 35,
               let end = placeholderEnd(in: ns, from: index, limit: bounds.end) {
                index = end
                continue
            }
            index += 1
        }
        return inString ? .string : .code
    }

    /// Returns the matching `(`/`)` or `"`/`"` pair around the caret, if any.
    static func matchingPair(in text: String,
                             selection: NSRange) -> (NSRange, NSRange)? {
        guard selection.length == 0 else {
            return nil
        }
        let ns = text as NSString
        let length = ns.length
        let location = selection.location
        guard location >= 0, location <= length else {
            return nil
        }
        var target: (index: Int, character: unichar)?
        if location < length {
            let character = ns.character(at: location)
            if character == 40 || character == 41 || character == 34 {
                target = (location, character)
            }
        }
        if target == nil, location > 0 {
            let character = ns.character(at: location - 1)
            if character == 40 || character == 41 || character == 34 {
                target = (location - 1, character)
            }
        }
        guard let target else {
            return nil
        }
        if target.character == 34 {
            return quotePair(in: text, target: target.index)
        }
        return parenPair(in: text, target: target.index)
    }

    /// Returns the UTF-16 offset where each line starts, including a trailing
    /// empty line after a final newline.
    static func lineStarts(in text: String) -> [Int] {
        let ns = text as NSString
        let length = ns.length
        var result = [0]
        var index = 0
        while index < length {
            if ns.character(at: index) == 10 {
                result.append(index + 1)
            }
            index += 1
        }
        return result
    }

    /// Returns the matching parentheses around a target bracket, skipping
    /// strings, comments and placeholders.
    private static func parenPair(in text: String, target: Int) -> (NSRange, NSRange)? {
        let ns = text as NSString
        let length = ns.length
        var stack: [Int] = []
        var inString = false
        var escaped = false
        var index = 0
        while index < length {
            let character = ns.character(at: index)
            if inString {
                if escaped {
                    escaped = false
                    index += 1
                    continue
                }
                if character == 92 {
                    escaped = true
                    index += 1
                    continue
                }
                if character == 34 {
                    inString = false
                }
                index += 1
                continue
            }
            if character == 35 {
                while index < length, ns.character(at: index) != 10 {
                    index += 1
                }
                continue
            }
            if character == 34 {
                inString = true
                index += 1
                continue
            }
            if character == 60, index + 1 < length,
               ns.character(at: index + 1) == 35,
               let end = placeholderEnd(in: ns, from: index, limit: length) {
                index = end
                continue
            }
            if character == 40 {
                stack.append(index)
            } else if character == 41, let open = stack.popLast() {
                if open == target || index == target {
                    return (NSRange(location: open, length: 1),
                            NSRange(location: index, length: 1))
                }
            }
            index += 1
        }
        return nil
    }

    /// Returns the quote pair on a target quote's line, skipping escapes,
    /// comments and placeholders.
    private static func quotePair(in text: String, target: Int) -> (NSRange, NSRange)? {
        let ns = text as NSString
        let bounds = lineBounds(in: ns, containing: target)
        var pairs: [(Int, Int)] = []
        var open: Int?
        var escaped = false
        var index = bounds.start
        while index < bounds.end {
            let character = ns.character(at: index)
            if let start = open {
                if escaped {
                    escaped = false
                    index += 1
                    continue
                }
                if character == 92 {
                    escaped = true
                    index += 1
                    continue
                }
                if character == 34 {
                    pairs.append((start, index))
                    open = nil
                }
                index += 1
                continue
            }
            if character == 35 {
                break
            }
            if character == 60, index + 1 < bounds.end,
               ns.character(at: index + 1) == 35,
               let end = placeholderEnd(in: ns, from: index, limit: bounds.end) {
                index = end
                continue
            }
            if character == 34 {
                open = index
            }
            index += 1
        }
        for (start, end) in pairs where start == target || end == target {
            return (NSRange(location: start, length: 1),
                    NSRange(location: end, length: 1))
        }
        return nil
    }

    /// Returns the bounds of the line containing a UTF-16 offset, excluding
    /// the newline.
    private static func lineBounds(in ns: NSString,
                                   containing offset: Int) -> (start: Int, end: Int) {
        let length = ns.length
        var start = offset
        while start > 0, ns.character(at: start - 1) != 10 {
            start -= 1
        }
        var end = offset
        while end < length, ns.character(at: end) != 10 {
            end += 1
        }
        return (start, end)
    }

    /// Returns the offset just past `<#…#>` when it closes on the same line.
    private static func placeholderEnd(in ns: NSString, from start: Int,
                                       limit: Int) -> Int? {
        let marker = start + 1
        guard marker < limit, ns.character(at: marker) == 35 else {
            return nil
        }
        var index = marker + 1
        while index + 1 < limit {
            let character = ns.character(at: index)
            if character == 10 {
                return nil
            }
            if character == 35, ns.character(at: index + 1) == 62 {
                return index + 2
            }
            index += 1
        }
        return nil
    }

    /// Reports whether a UTF-16 code unit can start an identifier.
    private static func isIdentifierStart(_ character: unichar) -> Bool {
        guard let scalar = UnicodeScalar(Int(character)) else {
            return false
        }
        return CharacterSet.letters.contains(scalar) || character == 95
    }

    /// Reports whether a UTF-16 code unit can continue an identifier.
    private static func isIdentifierBody(_ character: unichar) -> Bool {
        guard let scalar = UnicodeScalar(Int(character)) else {
            return false
        }
        return CharacterSet.alphanumerics.contains(scalar) || character == 95
    }

    /// Reports whether a number can start at an index, matching the parser.
    private static func isNumberStart(in ns: NSString, at index: Int, limit: Int) -> Bool {
        let character = ns.character(at: index)
        if isDigit(character) {
            return true
        }
        if character == 46 {
            return index + 1 < limit && isDigit(ns.character(at: index + 1))
        }
        if character == 43 || character == 45 {
            guard index + 1 < limit else {
                return false
            }
            let next = ns.character(at: index + 1)
            if isDigit(next) {
                return true
            }
            if next == 46 {
                return index + 2 < limit && isDigit(ns.character(at: index + 2))
            }
        }
        return false
    }

    /// Reports whether a UTF-16 code unit can continue a number literal.
    private static func isNumberBody(_ character: unichar) -> Bool {
        isDigit(character) || character == 46 || character == 101 || character == 69
            || character == 43 || character == 45
    }

    /// Reports whether a UTF-16 code unit is an ASCII digit.
    private static func isDigit(_ character: unichar) -> Bool {
        character >= 48 && character <= 57
    }
}
