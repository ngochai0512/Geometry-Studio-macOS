// Colours, object styles, canvas themes and the math-label builder.

import SwiftUI
import AppKit

// MARK: - Style

struct RGBA: Codable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    /// Creates a colour from red, green, blue and alpha on the 0–1 scale; alpha
    /// defaults to fully opaque.
    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    /// Creates a colour from a packed 24-bit `0xRRGGBB` value and an optional
    /// opacity on the 0–1 scale.
    init(hex: UInt32, alpha: Double = 1) {
        self.init(Double((hex >> 16) & 0xFF) / 255,
                  Double((hex >> 8) & 0xFF) / 255,
                  Double(hex & 0xFF) / 255,
                  alpha)
    }

    /// Creates an opaque colour from six hex digits with or without a leading `#`,
    /// or nil when the text is not six hex digits.
    init?(hexString: String) {
        let value = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard value.count == 6, let hex = UInt32(value, radix: 16) else {
            return nil
        }
        self.init(hex: hex)
    }

    var hex: String {
        String(format: "%02X%02X%02X",
               Int((r * 255).rounded()),
               Int((g * 255).rounded()),
               Int((b * 255).rounded()))
    }

    var color: Color {
        Color(red: r, green: g, blue: b).opacity(a)
    }
    var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    /// Perceptual luminance of the RGB channels, ignoring alpha; a single weight
    /// for judging how light or dark a colour is.
    var luminance: Double {
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// WCAG relative luminance, ignoring alpha: each channel is linearised
    /// first, so this is the value contrast ratios are computed from.
    var relativeLuminance: Double {
        /// Linearises one sRGB channel on the 0–1 scale.
        func linear(_ channel: Double) -> Double {
            return channel <= 0.04045
                ? channel / 12.92
                : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// WCAG contrast ratio against another colour, from 1 (identical) to 21
    /// (black on white), ignoring alpha.
    func contrastRatio(against other: RGBA) -> Double {
        let first = relativeLuminance
        let second = other.relativeLuminance
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    /// Returns this colour blended toward `other` by `amount` on the 0–1
    /// scale: 0 keeps it unchanged and 1 returns `other`.
    func blended(with other: RGBA, amount: Double) -> RGBA {
        let t = min(max(amount, 0), 1)
        return RGBA(r + (other.r - r) * t,
                    g + (other.g - g) * t,
                    b + (other.b - b) * t,
                    a + (other.a - a) * t)
    }

    /// Reports whether the colour is dark and nearly neutral, so a dark canvas
    /// swaps it for the ink token instead of tinting it.
    var isNeutralDark: Bool {
        let spread = max(r, g, b) - min(r, g, b)
        return luminance < 0.32 && spread < 0.2
    }

    static let ink = RGBA(0.12, 0.13, 0.16)
    static let black = RGBA(0, 0, 0)
    static let secondaryInk = RGBA(0.35, 0.37, 0.42)
    static let accent = RGBA(0.0, 0.48, 1.0)
    static let magenta = RGBA(0.85, 0.1, 0.55)
    static let teal = RGBA(0.0, 0.55, 0.52)
    static let orange = RGBA(0.95, 0.45, 0.1)
    static let violet = RGBA(0.45, 0.3, 0.8)
    /// Default colour for measurements, calculations, parameters and tables:
    /// deep enough to read on a light canvas and still coloured on a dark one.
    static let rose = RGBA(0.80, 0.20, 0.42)

    static let palette: [(String, RGBA)] = [
        (String(localized: "Ink"), .ink),
        (String(localized: "Blue"), .accent),
        (String(localized: "Teal"), .teal),
        (String(localized: "Violet"), .violet),
        (String(localized: "Orange"), .orange),
        (String(localized: "Magenta"), .magenta),
        (String(localized: "Red"), RGBA(0.85, 0.18, 0.16)),
        (String(localized: "Green"), RGBA(0.12, 0.62, 0.25))
    ]

    /// Neutral shades offered for the grid, darkest first.
    static let gridPalette: [(String, RGBA)] = [
        (String(localized: "Charcoal"), RGBA(hex: 0x1C1C1F)),
        (String(localized: "Graphite"), RGBA(hex: 0x2F2F33)),
        (String(localized: "Slate"), RGBA(hex: 0x6E6D73)),
        (String(localized: "Ash"), RGBA(hex: 0x85848A)),
        (String(localized: "Silver"), RGBA(hex: 0xB4B3BA)),
        (String(localized: "Mist"), RGBA(hex: 0xD1D0D6)),
        (String(localized: "Cloud"), RGBA(hex: 0xE6E6EB)),
        (String(localized: "Paper"), RGBA(hex: 0xF3F2F7))
    ]
}

enum DashStyle: String, Codable, CaseIterable, Identifiable {
    case solid
    case dashed
    case dotted
    var id: String {
        rawValue
    }
    var name: String {
        switch self {
        case .solid:
            return String(localized: "Solid")
        case .dashed:
            return String(localized: "Dashed")
        case .dotted:
            return String(localized: "Dotted")
        }
    }

    /// The on/off lengths a stroke walks, in points; empty for a solid line.
    /// `CanvasDrawing` and the Metal layer share these so a style reads the
    /// same in both renderers.
    var pattern: [CGFloat] {
        switch self {
        case .solid:
            return []
        case .dashed:
            return [7, 4]
        case .dotted:
            return [1.2, 3.5]
        }
    }
}

/// The line weights offered by the inspector and Settings, lightest first.
enum LineWeight: CaseIterable, Identifiable {
    case hairline
    case thin
    case regular
    case bold
    case heavy

    var id: String {
        title
    }

    var title: String {
        switch self {
        case .hairline:
            return String(localized: "Hairline")
        case .thin:
            return String(localized: "Thin")
        case .regular:
            return String(localized: "Regular")
        case .bold:
            return String(localized: "Bold")
        case .heavy:
            return String(localized: "Heavy")
        }
    }

    /// The stroke width in points.
    var width: Double {
        switch self {
        case .hairline:
            return 0.8
        case .thin:
            return 1.2
        case .regular:
            return 1.5
        case .bold:
            return 2.2
        case .heavy:
            return 3.2
        }
    }
}

enum PointShape: String, Codable, CaseIterable, Identifiable {
    case filled
    case hollow
    case square
    case cross
    case diamond
    case triangle
    case plus
    case star
    case pentagon
    case hexagon
    var id: String {
        rawValue
    }
    var name: String {
        switch self {
        case .filled:
            return String(localized: "Filled")
        case .hollow:
            return String(localized: "Hollow")
        case .square:
            return String(localized: "Square")
        case .cross:
            return String(localized: "Cross")
        case .diamond:
            return String(localized: "Diamond")
        case .triangle:
            return String(localized: "Triangle")
        case .plus:
            return String(localized: "Plus")
        case .star:
            return String(localized: "Star")
        case .pentagon:
            return String(localized: "Pentagon")
        case .hexagon:
            return String(localized: "Hexagon")
        }
    }
}

enum AngleMarkerStyle: String, Codable, CaseIterable, Identifiable {
    case arc
    case doubleArc
    case rightAngle
    case none

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .arc:
            return String(localized: "Arc")
        case .doubleArc:
            return String(localized: "Double arc")
        case .rightAngle:
            return String(localized: "Right angle")
        case .none:
            return String(localized: "None")
        }
    }
}

struct AxisLabelStyle: Codable, Hashable {
    var bold = false
    var serif = false

    /// Creates the regular label style, with neither bold nor serif set.
    init() {}

    /// Creates a label style from its bold and serif flags; serif defaults to false,
    /// so a bold-only call passes one argument.
    init(bold: Bool, serif: Bool = false) {
        self.bold = bold
        self.serif = serif
    }

    /// Reads a label style, treating a missing `bold` or `serif` key as false so
    /// older sketches still decode.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bold = try c.decodeIfPresent(Bool.self, forKey: .bold) ?? false
        serif = try c.decodeIfPresent(Bool.self, forKey: .serif) ?? false
    }

    var title: String {
        switch (bold, serif) {
        case (false, false):
            return String(localized: "Regular")
        case (true, false):
            return String(localized: "Bold")
        case (false, true):
            return String(localized: "Serif")
        default:
            return String(localized: "Custom")
        }
    }

    static var presets: [AxisLabelStyle] {
        [
            AxisLabelStyle(),
            AxisLabelStyle(bold: true),
            AxisLabelStyle(bold: false, serif: true)
        ]
    }
}

struct ObjectStyle: Codable, Hashable {
    var color: RGBA = .black
    var lineWidth: Double = LineWeight.regular.width
    var dash: DashStyle = .solid
    var pointSize: Double = 5.5
    var pointShape: PointShape = .filled
    var fillOpacity: Double = 0.12
    /// Tick marks on a segment: 0 means none, up to three.
    var tickCount: Int = 0
    var angleMarker: AngleMarkerStyle = .arc

    /// Creates the default style: black, 1.5 point lines, solid dashes, 5.5 point
    /// filled markers, 0.12 fill opacity, no tick marks and an arc angle marker.
    init() {}

    /// Reads an object style, falling back to each property's default when its key
    /// is missing so styles saved by older builds load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = try c.decodeIfPresent(RGBA.self, forKey: .color) ?? .black
        lineWidth = try c.decodeIfPresent(Double.self, forKey: .lineWidth)
            ?? LineWeight.regular.width
        dash = try c.decodeIfPresent(DashStyle.self, forKey: .dash) ?? .solid
        pointSize = try c.decodeIfPresent(Double.self, forKey: .pointSize) ?? 5.5
        pointShape = try c.decodeIfPresent(PointShape.self, forKey: .pointShape) ?? .filled
        fillOpacity = try c.decodeIfPresent(Double.self, forKey: .fillOpacity) ?? 0.12
        tickCount = try c.decodeIfPresent(Int.self, forKey: .tickCount) ?? 0
        angleMarker = try c.decodeIfPresent(AngleMarkerStyle.self, forKey: .angleMarker) ?? .arc
    }
}

/// Canvas colour scheme. Selecting a theme proposes its background; a custom
/// background still wins, and the palette flips to the opposite ink set when
/// that custom background is dark.
enum CanvasTheme: String, Codable, CaseIterable, Identifiable {
    case automatic
    case light
    case dark
    case paper
    case custom

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .automatic:
            return String(localized: "Automatic")
        case .light:
            return String(localized: "Light")
        case .dark:
            return String(localized: "Dark")
        case .paper:
            return String(localized: "Paper")
        case .custom:
            return String(localized: "Colour")
        }
    }

    var background: RGBA {
        switch self {
        case .automatic, .light, .custom:
            return RGBA(1, 1, 1)
        case .dark:
            return RGBA(0.07, 0.08, 0.10)
        case .paper:
            return RGBA(0.97, 0.95, 0.90)
        }
    }

    /// Common paper and notebook tints offered for the Paper theme.
    static let paperTints: [(String, RGBA)] = [
        (String(localized: "Paper"), RGBA(0.97, 0.95, 0.90)),
        (String(localized: "White"), RGBA(1, 1, 1)),
        (String(localized: "Cream"), RGBA(0.99, 0.94, 0.84)),
        (String(localized: "Legal"), RGBA(1.00, 0.97, 0.74)),
        (String(localized: "Manila"), RGBA(0.96, 0.90, 0.76)),
        (String(localized: "Grey"), RGBA(0.94, 0.94, 0.94)),
        (String(localized: "Blue"), RGBA(0.91, 0.95, 0.99)),
        (String(localized: "Green"), RGBA(0.92, 0.96, 0.92))
    ]

    /// Returns the theme actually drawn with: `automatic` follows the system
    /// appearance, and every other preset is returned unchanged.
    func resolved(systemDark: Bool) -> CanvasTheme {
        guard self == .automatic else {
            return self
        }
        return systemDark ? .dark : .light
    }
}

/// Screen tokens derived from the theme and the actual background. Ink, label,
/// card, axis and halo colours change together, so a dark canvas never leaves
/// black text on black or white chips on white.
struct CanvasPalette {
    /// Contrast target for object colours on a dark canvas, matching the WCAG AA
    /// threshold for normal text.
    static let darkMinimumContrast = 4.5

    var isDark: Bool
    /// The background actually drawn, so colours can be judged against it.
    var background: RGBA
    var ink: RGBA
    var secondaryInk: RGBA
    var halo: RGBA
    var card: RGBA
    var cardBorder: RGBA
    var axisLabel: RGBA
    var grid: RGBA

    /// Returns the colour actually drawn. On a dark canvas, dark neutral strokes
    /// borrow the ink token and every other colour that would fall below
    /// `darkMinimumContrast` against the canvas or a card is blended toward white
    /// just enough to read, keeping its hue. On a light canvas, near-white
    /// strokes borrow the ink token and the other colours pass through.
    func resolve(_ color: RGBA) -> RGBA {
        if isDark {
            if color.isNeutralDark {
                return ink
            }
            return liftedForDarkCanvas(color)
        }
        if color.luminance > 0.92 {
            return ink
        }
        return color
    }

    /// Blends a colour toward white until it clears `darkMinimumContrast`
    /// against the lightest surface it can sit on (the canvas or a card), or
    /// returns it unchanged when it already reads well.
    private func liftedForDarkCanvas(_ color: RGBA) -> RGBA {
        let surface = card.relativeLuminance > background.relativeLuminance ? card : background
        guard color.contrastRatio(against: surface) < Self.darkMinimumContrast else {
            return color
        }
        let white = RGBA(1, 1, 1, color.a)
        // Binary search the smallest blend that clears the target; 12 steps
        // settle the amount within 0.0003.
        var low = 0.0
        var high = 1.0
        for _ in 0..<12 {
            let mid = (low + high) / 2
            if color.blended(with: white, amount: mid).contrastRatio(against: surface)
                < Self.darkMinimumContrast {
                low = mid
            } else {
                high = mid
            }
        }
        return color.blended(with: white, amount: high)
    }
}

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
