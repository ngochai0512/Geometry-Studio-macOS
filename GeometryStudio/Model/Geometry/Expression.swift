// A small expression parser for function plots and calculations.

import Foundation

// MARK: - Expression parser

struct Expression {
    private let tokens: [Token]
    private var index = 0
    private var angleUnit: AngleUnit = .radians

    private enum Token: Equatable {
        case number(Double)
        case name(String)
        case op(Character)
        case lparen
        case rparen
        case comma
    }

    /// Builds an expression from `source`, or returns nil when the text cannot be
    /// tokenised. A leading `y =` or `f(x) =` is stripped, then numbers, names, the
    /// operators `+ - * / ^` and brackets or commas are read; anything else rejects
    /// the source.
    init?(_ source: String) {
        var text = source.trimmingCharacters(in: .whitespacesAndNewlines)
        // Allow what people type into a graph box: "y = 2x+1", "f(x)=sin x".
        if let equals = text.firstIndex(of: "=") {
            let lhs = text[..<equals]
                .replacingOccurrences(of: " ", with: "")
                .lowercased()
            if lhs == "y" || lhs == "f(x)" {
                text = String(text[text.index(after: equals)...])
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        // Split the remaining text into numbers, names and punctuation.
        var out: [Token] = []
        let chars = Array(text.lowercased())
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace {
                i += 1
                continue
            }
            if c.isNumber || c == "." {
                var s = String(c)
                i += 1
                while i < chars.count, chars[i].isNumber || chars[i] == "." {
                    s.append(chars[i])
                    i += 1
                }
                guard let d = Double(s) else {
                    return nil
                }
                out.append(.number(d))
                continue
            }
            if c.isLetter || c == "_" || c == "π" {
                var s = String(c)
                i += 1
                while i < chars.count, chars[i].isLetter || chars[i].isNumber || chars[i] == "_" {
                    s.append(chars[i])
                    i += 1
                }
                out.append(.name(s))
                continue
            }
            switch c {
            case "+", "-", "*", "/", "^":
                out.append(.op(c))
            case "(":
                out.append(.lparen)
            case ")":
                out.append(.rparen)
            case ",":
                out.append(.comma)
            default:
                return nil
            }
            i += 1
        }
        if out.isEmpty {
            return nil
        }
        tokens = out
    }

    /// Sets the unit `sin`, `cos` and `tan` expect their argument in; the default is
    /// `AngleUnit.radians`.
    mutating func setAngleUnit(_ unit: AngleUnit) {
        angleUnit = unit
    }

    /// Makes the expression read trig angles in radians, which is what a function
    /// plot's x coordinate means. Plots do not follow the sketch's measurement
    /// unit: `sin(x)` over a graph's x axis is a sine wave, not a table of angles
    /// in degrees.
    mutating func usePlotUnits() {
        angleUnit = .radians
    }

    /// Evaluates the expression with `x` bound and any extra `variables` looked up
    /// by name; `x` overrides a variable of the same name. Returns nil unless the
    /// whole token stream is consumed, so a partly parsed expression reports no
    /// value rather than a wrong prefix.
    mutating func evaluate(x: Double = 0, variables: [String: Double] = [:]) -> Double? {
        index = 0
        var vars = variables
        vars["x"] = x
        let value = parseExpression(vars)
        // Unconsumed tokens mean the source did not parse as a whole; returning
        // a prefix would plot a wrong curve instead of no curve.
        guard index == tokens.count else {
            return nil
        }
        return value
    }

    /// Returns the next token without consuming it, or nil at the end.
    private mutating func peek() -> Token? {
        index < tokens.count ? tokens[index] : nil
    }
    /// Consumes and returns the next token, or nil at the end.
    private mutating func take() -> Token? {
        guard index < tokens.count else {
            return nil
        }
        defer {
            index += 1
        }
        return tokens[index]
    }
    /// Consumes `t` when it comes next, reporting whether it did.
    private mutating func match(_ t: Token) -> Bool {
        if peek() == t {
            index += 1
            return true
        }
        return false
    }

    /// Parses a sum or difference of terms, left to right, returning nil when any
    /// term fails.
    private mutating func parseExpression(_ vars: [String: Double]) -> Double? {
        var value = parseTerm(vars)
        while let tok = peek(), case .op(let op) = tok, op == "+" || op == "-" {
            _ = take()
            guard let rhs = parseTerm(vars), let lhs = value else {
                return nil
            }
            value = op == "+" ? lhs + rhs : lhs - rhs
        }
        return value
    }

    /// Parses a product or quotient, left to right, and treats a following atom as
    /// implicit multiplication (`2x`, `2(x+1)`). Division by a magnitude under
    /// 1e-15 returns nil instead of an infinite value.
    private mutating func parseTerm(_ vars: [String: Double]) -> Double? {
        var value = parseUnary(vars)
        while let tok = peek() {
            if case .op(let op) = tok, op == "*" || op == "/" {
                _ = take()
                guard let rhs = parseUnary(vars), let lhs = value else {
                    return nil
                }
                value = op == "*" ? lhs * rhs : (abs(rhs) < 1e-15 ? nil : lhs / rhs)
            } else if startsAtom(tok) {
                // Implicit multiplication: 2x, 2(x+1), 2sin(x).
                guard let rhs = parseUnary(vars), let lhs = value else {
                    return nil
                }
                value = lhs * rhs
            } else {
                break
            }
        }
        return value
    }

    /// True when the token can start an atom, which makes implicit multiplication
    /// possible.
    private func startsAtom(_ token: Token) -> Bool {
        switch token {
        case .number, .name, .lparen:
            return true
        default:
            return false
        }
    }

    /// Parses a leading sign: minus negates the unary that follows and plus is
    /// dropped, both recursively so `--x` works.
    private mutating func parseUnary(_ vars: [String: Double]) -> Double? {
        if let tok = peek(), case .op(let op) = tok, op == "-" {
            _ = take()
            return parseUnary(vars).map { -$0 }
        }
        if let tok = peek(), case .op(let op) = tok, op == "+" {
            _ = take()
            return parseUnary(vars)
        }
        return parsePower(vars)
    }

    /// Parses an atom and an optional `^` whose right side is a unary, so powers
    /// group to the right (`2^3^2` is `2^(3^2)`).
    private mutating func parsePower(_ vars: [String: Double]) -> Double? {
        guard let base = parseAtom(vars) else {
            return nil
        }
        if let tok = peek(), case .op(let op) = tok, op == "^" {
            _ = take()
            guard let exp = parseUnary(vars) else {
                return nil
            }
            return pow(base, exp)
        }
        return base
    }

    /// Parses one atom: a number, a bracketed expression, or a name resolved as a
    /// variable, a constant (`pi`, `π`, `e`) or a supported function. Functions take
    /// a bracketed argument or a single term (`sin x`). Domain errors such as
    /// `sqrt(-1)`, `ln(0)` or a tangent beyond 1e12 return nil.
    private mutating func parseAtom(_ vars: [String: Double]) -> Double? {
        guard let tok = take() else {
            return nil
        }
        switch tok {
        case .number(let d):
            return d
        case .lparen:
            let v = parseExpression(vars)
            guard match(.rparen) else {
                return nil
            }
            return v
        case .name(let name):
            if let v = vars[name] {
                return v
            }
            switch name {
            case "pi", "π":
                return .pi
            case "e":
                return M_E
            case "sin", "cos", "tan", "asin", "acos", "atan", "sqrt", "abs", "ln",
                 "log", "exp", "floor", "ceil", "round":
                let argument: Double?
                if match(.lparen) {
                    argument = parseExpression(vars)
                    guard match(.rparen) else {
                        return nil
                    }
                } else {
                    // A function also applies without parentheses: sin x, sin 2x.
                    argument = parseTerm(vars)
                }
                guard let arg = argument else {
                    return nil
                }
                switch name {
                case "sin":
                    return sin(trigInput(arg))
                case "cos":
                    return cos(trigInput(arg))
                case "tan":
                    let t = tan(trigInput(arg))
                    return abs(t) > 1e12 ? nil : t
                case "asin":
                    return asin(arg)
                case "acos":
                    return acos(arg)
                case "atan":
                    return atan(arg)
                case "sqrt":
                    return arg < 0 ? nil : sqrt(arg)
                case "abs":
                    return abs(arg)
                case "ln", "log":
                    return arg <= 0 ? nil : log(arg)
                case "exp":
                    return exp(arg)
                case "floor":
                    return floor(arg)
                case "ceil":
                    return ceil(arg)
                case "round":
                    return arg.rounded()
                default:
                    return nil
                }
            default:
                return nil
            }
        default:
            return nil
        }
    }

    /// Converts a trig argument from degrees to radians unless the angle unit is
    /// `AngleUnit.radians`.
    private func trigInput(_ x: Double) -> Double {
        angleUnit == .radians ? x : x * .pi / 180
    }
}
