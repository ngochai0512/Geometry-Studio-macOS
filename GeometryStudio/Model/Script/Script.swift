// Textual scripts: the shared value types, errors and results for the script
// parser, writer, runner and syntax colouring.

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
            line > 0 ? Strings.Script.line(line, message) : message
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
            line > 0 ? Strings.Script.line(line, message) : message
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

    /// Describes an argument expression for a script error message: names,
    /// numbers and quoted text read as written, while a coordinate pair and a
    /// call get a short phrase.
    static func describe(_ expression: Expression) -> String {
        switch expression {
        case .reference(let name):
            return name
        case .number(let value):
            return numberText(value)
        case .text(let text):
            return quoted(text)
        case .coordinates:
            return Strings.Script.aCoordinatePair
        case .call(let name, _):
            return "\(name)(…)"
        }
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
}

