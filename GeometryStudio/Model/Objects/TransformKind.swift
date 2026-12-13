// The four plane transforms.

import Foundation

enum TransformKind: String, Codable, CaseIterable, Identifiable {
    case reflect
    case rotate
    case translate
    case dilate
    var id: String {
        rawValue
    }
    var title: String {
        switch self {
        case .reflect:
            return String(localized: "Reflect")
        case .rotate:
            return String(localized: "Rotate")
        case .translate:
            return String(localized: "Translate")
        case .dilate:
            return String(localized: "Dilate")
        }
    }
}
