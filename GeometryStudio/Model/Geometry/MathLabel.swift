// Math label markup: parsing runs, attributed text and the draw-path cache.

import SwiftUI

/// One run of a canvas label after lightweight math markup is expanded.
struct MathLabelRun: Equatable {
    enum Script: Equatable {
        case normal
        case superscript
        case sub
    }

    var text: String
    var script: Script
}

/// Canvas label markup: `^{…}` superscript, `_{…}` subscript, `\alpha`-style
/// Greek names, `\overline{…}` and `\widehat{…}`. Everything else passes
/// through, so plain labels keep working unchanged.
enum MathLabel {
    private static let greek: [String: String] = [
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε",
        "zeta": "ζ", "eta": "η", "theta": "θ", "iota": "ι", "kappa": "κ",
        "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "omicron": "ο",
        "pi": "π", "rho": "ρ", "sigma": "σ", "tau": "τ", "upsilon": "υ",
        "phi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
        "Alpha": "Α", "Beta": "Β", "Gamma": "Γ", "Delta": "Δ", "Epsilon": "Ε",
        "Zeta": "Ζ", "Eta": "Η", "Theta": "Θ", "Iota": "Ι", "Kappa": "Κ",
        "Lambda": "Λ", "Mu": "Μ", "Nu": "Ν", "Xi": "Ξ", "Omicron": "Ο",
        "Pi": "Π", "Rho": "Ρ", "Sigma": "Σ", "Tau": "Τ", "Upsilon": "Υ",
        "Phi": "Φ", "Chi": "Χ", "Psi": "Ψ", "Omega": "Ω"
    ]

    private static let symbols: [String: String] = [
        "degree": "°", "times": "×", "cdot": "·", "pm": "±", "mp": "∓",
        "infty": "∞", "angle": "∠", "triangle": "△", "perp": "⊥",
        "parallel": "∥", "prime": "′", "approx": "≈", "neq": "≠",
        "leq": "≤", "geq": "≥"
    ]

    private static let combiningOverline = "\u{0305}"
    private static let combiningArc = "\u{0311}"
    private static let combiningWideArc = "\u{0361}"

    /// Splits a label into text runs, expanding the canvas markup: `^{…}`
    /// superscripts, `_{…}` subscripts, `\alpha`-style Greek and symbol names, and
    /// `\overline{…}`/`\widehat{…}` comb marks. Unknown names lose the backslash.
    static func parse(_ source: String) -> [MathLabelRun] {
        var runs: [MathLabelRun] = []
        var plain = ""
        /// Appends the pending plain text as its own run and resets the buffer.
        func flushPlain() {
            guard !plain.isEmpty else {
                return
            }
            runs.append(MathLabelRun(text: plain, script: .normal))
            plain.removeAll()
        }

        var index = source.startIndex
        while index < source.endIndex {
            let character = source[index]

            // Fold a backslash name into a symbol or a decorated group.
            if character == "\\" {
                let afterSlash = source.index(after: index)
                guard afterSlash < source.endIndex else {
                    plain.append(character)
                    break
                }
                let (name, nameEnd) = readName(source, from: afterSlash)
                if name == "overline" || name == "widehat" {
                    let group = readGroup(source, from: nameEnd)
                    plain += decorate(group.text, arc: name == "widehat")
                    index = group.end
                } else if let symbol = symbol(for: name) {
                    plain += symbol
                    index = nameEnd
                } else if !name.isEmpty {
                    plain += name
                    index = nameEnd
                } else {
                    plain.append(source[afterSlash])
                    index = source.index(after: afterSlash)
                }
                continue
            }

            // Cut a script marker out as its own run before continuing in plain text.
            if character == "^" || character == "_" {
                flushPlain()
                let group = readScript(source, from: index)
                if !group.text.isEmpty {
                    runs.append(MathLabelRun(text: group.text,
                                             script: character == "^" ? .superscript : .sub))
                }
                index = group.end
                continue
            }

            plain.append(character)
            index = source.index(after: index)
        }
        flushPlain()
        return runs
    }

    /// Returns the label as plain characters for speech and export: markup removed,
    /// scripts flattened, symbols kept.
    static func plainText(_ source: String) -> String {
        parse(source).map(\.text).joined()
    }

    /// Builds the drawn label: normal runs use `base`, script runs use `script` and
    /// are raised by `superscriptOffset` points or lowered by `subscriptOffset`
    /// points from the baseline.
    static func attributed(_ source: String,
                           base: Font = .body,
                           script: Font = .caption2,
                           superscriptOffset: CGFloat = 5,
                           subscriptOffset: CGFloat = -2) -> AttributedString {
        var attributed = AttributedString()
        for run in parse(source) {
            var piece = AttributedString(run.text)
            switch run.script {
            case .normal:
                piece.font = base
            case .superscript:
                piece.font = script
                piece.baselineOffset = superscriptOffset
            case .sub:
                piece.font = script
                piece.baselineOffset = subscriptOffset
            }
            attributed.append(piece)
        }
        return attributed
    }

    /// Looks up a Greek letter or symbol by its backslash name, or nil when the name
    /// is unknown.
    private static func symbol(for name: String) -> String? {
        greek[name] ?? symbols[name]
    }

    /// Reads the run of letters starting at `index`, returning it with the index
    /// just past the last letter.
    private static func readName(_ source: String, from index: String.Index)
        -> (name: String, end: String.Index) {
        var cursor = index
        var name = ""
        while cursor < source.endIndex, source[cursor].isLetter {
            name.append(source[cursor])
            cursor = source.index(after: cursor)
        }
        return (name, cursor)
    }

    /// Reads a braced group from `index`, counting nested braces, and returns its
    /// text with the index past the closing brace. Without a brace it returns empty
    /// text; an unclosed group runs to the end of the source.
    private static func readGroup(_ source: String, from index: String.Index)
        -> (text: String, end: String.Index) {
        guard index < source.endIndex, source[index] == "{" else {
            return ("", index)
        }
        var cursor = source.index(after: index)
        var depth = 1
        var text = ""
        while cursor < source.endIndex {
            let character = source[cursor]
            if character == "{" {
                depth += 1
                text.append(character)
            } else if character == "}" {
                depth -= 1
                if depth == 0 {
                    return (text, source.index(after: cursor))
                }
                text.append(character)
            } else {
                text.append(character)
            }
            cursor = source.index(after: cursor)
        }
        return (text, cursor)
    }

    /// Reads what `^` or `_` at `index` applies to: a braced group, a single
    /// `\name` symbol, or one character.
    private static func readScript(_ source: String, from index: String.Index)
        -> (text: String, end: String.Index) {
        let after = source.index(after: index)
        guard after < source.endIndex else {
            return ("", after)
        }
        if source[after] == "{" {
            return readGroup(source, from: after)
        }
        if source[after] == "\\" {
            let nameStart = source.index(after: after)
            let (name, end) = readName(source, from: nameStart)
            return (symbol(for: name) ?? "", end)
        }
        return (String(source[after]), source.index(after: after))
    }

    /// Puts a combining overline (or arc when `arc` is true) over every visible
    /// character of `text`; a two-character arc uses the wide glyph, and spaces stay
    /// bare so word gaps remain clear.
    private static func decorate(_ text: String, arc: Bool) -> String {
        let characters = Array(text)
        guard !characters.isEmpty else {
            return text
        }
        if arc {
            if characters.count == 2 {
                return String(characters[0]) + combiningWideArc + String(characters[1])
            }
            return characters.map {
                $0 == " " ? " " : String($0) + combiningArc
            }.joined()
        }
        return characters.map {
            $0 == " " ? " " : String($0) + combiningOverline
        }.joined()
    }
}

/// The standard canvas text styles for labels, so the cached attributed form
/// can be looked up by a small key instead of rebuilding fonts and strings on
/// every redraw.
enum MathLabelStyle: Hashable {
    /// Point names drawn beside a point.
    case point
    /// Measurement cards, angle values and the like.
    case measure
    /// Free text captions inside a rounded plate.
    case caption
    /// Monospaced value tables.
    case table

    /// The base and script fonts this style draws with.
    var fonts: (base: Font, script: Font) {
        switch self {
        case .point:
            return (.system(.callout, design: .rounded, weight: .semibold),
                    .system(.caption2, design: .rounded, weight: .semibold))
        case .measure:
            return (.system(.callout, design: .rounded, weight: .medium),
                    .system(.caption2, design: .rounded, weight: .medium))
        case .caption:
            return (.system(.body, design: .rounded, weight: .medium).italic(),
                    .system(.caption2, design: .rounded, weight: .medium).italic())
        case .table:
            return (.system(.caption, design: .monospaced, weight: .regular),
                    .system(.caption2, design: .monospaced, weight: .regular))
        }
    }
}

/// Parsed canvas labels kept between redraws. A label's runs and attributed
/// text depend only on its source and style, so panning, hovering and dragging
/// reuse them instead of re-parsing the same text on every frame.
@MainActor
private enum MathLabelCache {
    struct Key: Hashable {
        let source: String
        let style: MathLabelStyle
    }

    static var entries: [Key: AttributedString] = [:]
    /// Upper bound before the cache is cleared, keeping memory bounded while
    /// live measurements and dragged labels keep producing new strings.
    static let limit = 512
}

extension MathLabel {
    /// Returns the attributed text for a label in one of the standard canvas
    /// styles, reusing the previous result while the text and style are
    /// unchanged. Sized for the draw path: it runs on the main actor and is
    /// bounded so a long session with live measurements cannot grow forever.
    @MainActor
    static func cachedAttributed(_ source: String, style: MathLabelStyle) -> AttributedString {
        let key = MathLabelCache.Key(source: source, style: style)
        if let cached = MathLabelCache.entries[key] {
            return cached
        }
        let fonts = style.fonts
        let built = attributed(source, base: fonts.base, script: fonts.script,
                               superscriptOffset: 5, subscriptOffset: -2)
        if MathLabelCache.entries.count >= MathLabelCache.limit {
            MathLabelCache.entries.removeAll(keepingCapacity: true)
        }
        MathLabelCache.entries[key] = built
        return built
    }
}
