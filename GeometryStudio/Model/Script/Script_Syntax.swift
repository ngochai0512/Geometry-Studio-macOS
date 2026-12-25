// Script syntax colouring: token context and the light and dark inks.

import Foundation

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
