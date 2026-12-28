// Units, precision and the canvas metrics constants.

import Foundation

enum LengthUnit: String, Codable, CaseIterable, Identifiable {
    case cm
    case inches
    case pixels
    var id: String {
        rawValue
    }
    var name: String {
        switch self {
        case .cm:
            return String(localized: "Centimeters")
        case .inches:
            return String(localized: "Inches")
        case .pixels:
            return String(localized: "Pixels")
        }
    }
    var short: String {
        switch self {
        case .cm:
            return "cm"
        case .inches:
            return "in"
        case .pixels:
            return "px"
        }
    }

    /// Centimetres per selected unit, so a world value divides by this to convert:
    /// 1 for cm, 2.54 for inches, and the 72-ppi point ratio for pixels.
    var perUnit: Double {
        switch self {
        case .cm:
            return 1
        case .inches:
            return 2.54
        case .pixels:
            return SketchMetrics.centimetresPerInch / SketchMetrics.pointsPerInch
        }
    }
}

enum SketchMetrics {
    /// Classic Mac screen resolution: 72 points per inch.
    static let pointsPerInch = 72.0
    static let centimetresPerInch = 2.54
    /// 100% zoom: 72 points per inch ÷ 2.54 cm per inch.
    static let pixelsPerCentimetre = pointsPerInch / centimetresPerInch
    /// The zoom presets in the toolbar, as fractions of 100 % zoom.
    static let zoomPresetFactors: [Double] = [0.5, 0.75, 1, 1.5, 2]

    /// Returns the scale, in points per world unit, that shows `factor` of
    /// 100 % zoom. The toolbar presets and their tick marks share this rule.
    static func zoomScale(forFactor factor: Double) -> Double {
        pixelsPerCentimetre * factor
    }

    /// Vector arrowheads on the canvas: screen length range and half-angle.
    /// One set of values so the printed and on-screen heads stay identical.
    static let arrowMinimumLength = 10.0
    static let arrowMaximumLength = 15.0
    static let arrowHalfAngle = 0.45

    /// Returns the screen length of a vector arrowhead: half the shaft length,
    /// clamped to `arrowMinimumLength` (10 points) through `arrowMaximumLength`
    /// (15 points) so short vectors stay legible and long ones stay balanced.
    static func arrowHeadLength(for length: Double) -> Double {
        min(arrowMaximumLength, max(arrowMinimumLength, length * 0.5))
    }

    /// How many visible objects smart snapping and the crossing search inspect, so
    /// previews, clicks and the crossing lookup agree.
    static let snapObjectLimit = 18
    /// Above this many visible objects, crossing snapshots skip the pair pass so a
    /// large sketch stays responsive.
    static let snapObjectCeiling = 240
    /// The intersection command creates at most this many points per plot pair.
    static let constructedIntersectionLimit = 24
    /// Rows a measurement table samples across its driver's path, including the
    /// two end rows.
    static let measurementTableRows = 6

    /// Traces: the thin stroke every renderer uses, the flat opacity when fading
    /// is off, and the tail-to-head ramp when it is on. Core Graphics splits the
    /// trail into `traceFadeChunks` strokes; Metal ramps every segment.
    static let traceLineWidth = 1.1
    static let traceOpacity = 0.5
    static let traceTailOpacity = 0.06
    static let traceHeadOpacity = 0.6
    static let traceFadeChunks = 24
    /// A trace never trims below this many samples, even from a corrupted setting.
    static let minimumTraceSamples = 10
}

enum AngleUnit: String, Codable, CaseIterable, Identifiable {
    case degrees
    case radians
    var id: String {
        rawValue
    }
    var name: String {
        switch self {
        case .degrees:
            return String(localized: "Degrees")
        case .radians:
            return String(localized: "Radians")
        }
    }
    var short: String {
        switch self {
        case .degrees:
            return "°"
        case .radians:
            return "rad"
        }
    }

    /// Reads a stored angle unit, treating the retired directed-degrees value
    /// as degrees so older sketches and preferences still open.
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = raw == AngleUnit.radians.rawValue ? .radians : .degrees
    }

    /// Writes the raw value so documents and preferences stay readable.
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
