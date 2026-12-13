// The measurements a sketch object can display.

import Foundation

enum MeasureKind: String, Codable, CaseIterable, Identifiable {
    case distance
    case length
    case perimeter
    case circumference
    case angle
    case arcAngle
    case arcLength
    case area
    case radius
    case ratio
    case coordinates
    case abscissa
    case ordinate
    case polarDistance
    case polarDirection
    case coordinateDistance
    case equation
    case slope
    var id: String {
        rawValue
    }
    var title: String {
        switch self {
        case .distance:
            return String(localized: "Distance")
        case .length:
            return String(localized: "Length")
        case .perimeter:
            return String(localized: "Perimeter")
        case .circumference:
            return String(localized: "Circumference")
        case .angle:
            return String(localized: "Angle")
        case .arcAngle:
            return String(localized: "Arc Angle")
        case .arcLength:
            return String(localized: "Arc Length")
        case .area:
            return String(localized: "Area")
        case .radius:
            return String(localized: "Radius")
        case .ratio:
            return String(localized: "Ratio")
        case .coordinates:
            return String(localized: "Coordinates")
        case .abscissa:
            return String(localized: "Abscissa")
        case .ordinate:
            return String(localized: "Ordinate")
        case .polarDistance:
            return String(localized: "Polar Distance")
        case .polarDirection:
            return String(localized: "Polar Direction")
        case .coordinateDistance:
            return String(localized: "Coordinate Distance")
        case .equation:
            return String(localized: "Equation")
        case .slope:
            return String(localized: "Slope")
        }
    }
}
