// Coordinate system kinds: Cartesian and polar.

import Foundation

enum CoordinateKind: String, Codable, CaseIterable, Identifiable {
    case cartesian
    case polar

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .cartesian:
            return String(localized: "Cartesian")
        case .polar:
            return String(localized: "Polar")
        }
    }
}
