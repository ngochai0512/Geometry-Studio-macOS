// The drawing tools and their titles, symbols and shortcuts.

import SwiftUI

enum SketchTool: String, CaseIterable, Identifiable {
    case select
    case pan
    case point
    case segment
    case ray
    case line
    case circle
    case polygon
    case angle
    case text
    var id: String {
        rawValue
    }
    var title: String {
        switch self {
        case .select:
            return String(localized: "Select")
        case .pan:
            return String(localized: "Pan")
        case .point:
            return String(localized: "Point")
        case .segment:
            return String(localized: "Segment")
        case .ray:
            return String(localized: "Ray")
        case .line:
            return String(localized: "Line")
        case .circle:
            return String(localized: "Circle")
        case .polygon:
            return String(localized: "Polygon")
        case .angle:
            return String(localized: "Angle")
        case .text:
            return String(localized: "Text")
        }
    }
    /// Asset-catalog image name for tools with custom artwork; nil uses `symbol`.
    var assetName: String? {
        switch self {
        case .point:
            return "ToolPoint"
        case .segment:
            return "ToolSegment"
        case .ray:
            return "ToolRay"
        default:
            return nil
        }
    }
    var symbol: String {
        switch self {
        case .select:
            return "cursorarrow"
        case .pan:
            return "hand.raised"
        case .point:
            return "dot.square"
        case .segment:
            return "line.diagonal"
        case .ray:
            return "arrow.up.right"
        case .line:
            return "line.diagonal"
        case .circle:
            return "circle"
        case .polygon:
            return "pentagon"
        case .angle:
            return "angle"
        case .text:
            return "textformat"
        }
    }
    var shortcut: KeyEquivalent {
        switch self {
        case .select:
            return "v"
        case .pan:
            return "h"
        case .point:
            return "p"
        case .segment:
            return "s"
        case .ray:
            return "r"
        case .line:
            return "l"
        case .circle:
            return "c"
        case .polygon:
            return "g"
        case .angle:
            return "a"
        case .text:
            return "t"
        }
    }
    var hint: String {
        switch self {
        case .select:
            return String(localized: "Click to select. Drag a point or a construction to move it. Shift-click adds to the selection.")
        case .pan:
            return String(localized: "Drag the canvas to move the view. Scroll or pinch to zoom.")
        case .point:
            return String(localized: "Click empty space for a free point, or click a line or circle to attach a point to it.")
        case .segment:
            return String(localized: "Click two points to draw a segment.")
        case .ray:
            return String(localized: "Click a start point, then a point the ray passes through.")
        case .line:
            return String(localized: "Click two points to draw an infinite line.")
        case .circle:
            return String(localized: "Click the center, then a point on the circle.")
        case .polygon:
            return String(localized: "Click the vertices. Click the first point again or press Return to close.")
        case .angle:
            return String(localized: "Click three points: first side, vertex, second side.")
        case .text:
            return String(localized: "Click the canvas to add a caption.")
        }
    }
}
