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
    /// Contrast target for object colours on any canvas, matching the WCAG AA
    /// threshold for normal text.
    static let minimumContrast = 4.5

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
    /// borrow the ink token and other colours that would fall below
    /// `minimumContrast` are blended toward white just enough to read, keeping
    /// their hue. On a light canvas, near-white strokes borrow the ink token and
    /// other colours are blended toward black until they clear the same target.
    func resolve(_ color: RGBA) -> RGBA {
        if isDark {
            if color.isNeutralDark {
                return ink
            }
            return adjustedForContrast(color, toward: RGBA(1, 1, 1, color.a))
        }
        if color.luminance > 0.92 {
            return ink
        }
        return adjustedForContrast(color, toward: RGBA(0, 0, 0, color.a))
    }

    /// Blends a colour toward `target` until it clears `minimumContrast` against
    /// the lightest surface it can sit on (the canvas or a card), or returns it
    /// unchanged when it already reads well.
    private func adjustedForContrast(_ color: RGBA, toward target: RGBA) -> RGBA {
        let surface = card.relativeLuminance > background.relativeLuminance ? card : background
        guard color.contrastRatio(against: surface) < Self.minimumContrast else {
            return color
        }
        // Binary search the smallest blend that clears the target; 12 steps
        // settle the amount within 0.0003.
        var low = 0.0
        var high = 1.0
        for _ in 0..<12 {
            let mid = (low + high) / 2
            if color.blended(with: target, amount: mid).contrastRatio(against: surface)
                < Self.minimumContrast {
                low = mid
            } else {
                high = mid
            }
        }
        return color.blended(with: target, amount: high)
    }
}
