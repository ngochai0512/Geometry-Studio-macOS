// Appearance families and their default colours, point shape and graph style.

import Foundation

/// A coarse object family used by the appearance defaults.
enum AppearanceFamily: String, CaseIterable, Identifiable {
    case point
    case line
    case circle
    case region
    case measure

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .point:
            return String(localized: "Points")
        case .line:
            return String(localized: "Lines & Segments")
        case .circle:
            return String(localized: "Circles & Arcs")
        case .region:
            return String(localized: "Polygons")
        case .measure:
            return String(localized: "Measurements")
        }
    }

    /// Maps an object kind to the appearance family that supplies its default colour, or
    /// nil for kinds without one, such as captions and loci.
    static func family(for kind: ObjectKind) -> AppearanceFamily? {
        switch kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return .point
        case .segment, .ray, .line, .perpendicular, .parallel, .angleBisector,
             .construction, .vector, .functionPlot, .coordinateSystem:
            return .line
        case .graph(.derivative), .graph(.tangent):
            return .line
        case .circle, .circleRadius, .arcOnCircle, .arcThroughPoints:
            return .circle
        case .polygon, .graph(.integral):
            return .region
        case .measurement, .calculation, .angle, .parameter, .graph(.table), .table:
            return .measure
        default:
            return nil
        }
    }
}

/// Default object colours, point shape and graph line style. Settings applies
/// changes to the open sketch immediately and uses them for newly created
/// objects.
struct AppearancePreferences: Codable, Hashable {
    /// Family defaults: blue points, ink lines, violet circles, teal regions and
    /// rose measurements, so a new sketch distinguishes kinds at a glance.
    var pointColor: RGBA = .accent
    var lineColor: RGBA = .ink
    var circleColor: RGBA = .violet
    var regionColor: RGBA = .teal
    var measureColor: RGBA = .rose
    /// Marker shape for newly created points.
    var pointShape: PointShape = .filled
    /// Stroke width for newly created graphs, in points.
    var graphLineWidth: Double = LineWeight.regular.width
    /// Dash style for newly created graphs.
    var graphDash: DashStyle = .solid

    /// Creates the default palette, where each family has its own colour.
    init() {}

    /// Builds the palette from stored JSON, defaulting any family that was not saved to
    /// its family colour so an older preferences blob still decodes.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppearancePreferences()
        pointColor = try c.decodeIfPresent(RGBA.self, forKey: .pointColor) ?? defaults.pointColor
        lineColor = try c.decodeIfPresent(RGBA.self, forKey: .lineColor) ?? defaults.lineColor
        circleColor = try c.decodeIfPresent(RGBA.self, forKey: .circleColor) ?? defaults.circleColor
        regionColor = try c.decodeIfPresent(RGBA.self, forKey: .regionColor) ?? defaults.regionColor
        measureColor = try c.decodeIfPresent(RGBA.self, forKey: .measureColor) ?? defaults.measureColor
        pointShape = try c.decodeIfPresent(PointShape.self, forKey: .pointShape) ?? .filled
        graphLineWidth = try c.decodeIfPresent(Double.self, forKey: .graphLineWidth)
            ?? LineWeight.regular.width
        graphDash = try c.decodeIfPresent(DashStyle.self, forKey: .graphDash) ?? .solid
    }

    /// Returns these preferences with every family still holding the old
    /// all-black default replaced by that family's new default colour. A family
    /// set to any other colour is left alone. Used once when preferences saved
    /// before the family palette were stored with explicit black values.
    func replacingLegacyBlackDefaults() -> AppearancePreferences {
        var updated = self
        if pointColor == .black {
            updated.pointColor = .accent
        }
        if lineColor == .black {
            updated.lineColor = .ink
        }
        if circleColor == .black {
            updated.circleColor = .violet
        }
        if regionColor == .black {
            updated.regionColor = .teal
        }
        if measureColor == .black {
            updated.measureColor = .rose
        }
        return updated
    }

    /// Returns the default colour stored for a family.
    func color(for family: AppearanceFamily) -> RGBA {
        switch family {
        case .point:
            return pointColor
        case .line:
            return lineColor
        case .circle:
            return circleColor
        case .region:
            return regionColor
        case .measure:
            return measureColor
        }
    }

    /// Replaces the default colour for one family, leaving the other families alone.
    mutating func setColor(_ color: RGBA, for family: AppearanceFamily) {
        switch family {
        case .point:
            pointColor = color
        case .line:
            lineColor = color
        case .circle:
            circleColor = color
        case .region:
            regionColor = color
        case .measure:
            measureColor = color
        }
    }
}
