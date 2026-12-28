// The starter triangle sample, its template library and the welcome-sheet hand-off.

import Foundation

// MARK: - Starter sample

/// The one built-in sample offered by the welcome sheet. It is deliberately
/// not a browsable gallery; a new sketch still starts blank by default.
enum SketchTemplate {
    case triangle

    /// Builds the starter sketch: the sample's objects on the given canvas settings,
    /// titled "Triangle Sketch".
    func document(settings: CanvasSettings) -> SketchDocument {
        var document = SketchDocument()
        document.settings = settings
        document.title = String(localized: "Triangle Sketch")
        document.objects = SketchTemplate.triangleObjects()
        return document
    }

    /// Builds the triangle sample: three labelled points, the filled polygon, its sides,
    /// three midpoints with the dashed midsegment, and a caption. Objects carry ascending
    /// `order` values so drawing and labels stay stable.
    private static func triangleObjects() -> [SketchObject] {
        /// Builds a labelled free point at a world position, coloured with the point default.
        func point(_ label: String, _ x: Double, _ y: Double, _ order: Int) -> SketchObject {
            var object = SketchObject(kind: .freePoint)
            object.label = label
            object.position = Vec2(x, y)
            object.order = order
            object.style.color = AppPreferences.appearance().color(for: .point)
            return object
        }
        /// Builds a segment between two objects, coloured with the line default.
        func segment(_ a: SketchObject, _ b: SketchObject, _ order: Int) -> SketchObject {
            var object = SketchObject(kind: .segment(a: a.id, b: b.id))
            object.order = order
            object.style.color = AppPreferences.appearance().color(for: .line)
            return object
        }
        /// Builds a labelled midpoint of two objects, coloured with the point default.
        func midpoint(_ a: SketchObject, _ b: SketchObject, _ label: String, _ order: Int) -> SketchObject {
            var object = SketchObject(kind: .midpoint(a: a.id, b: b.id))
            object.label = label
            object.order = order
            object.style.color = AppPreferences.appearance().color(for: .point)
            return object
        }

        // Place the three vertices and the polygon they enclose.
        let a = point("A", -5, -3, 1)
        let b = point("B", 5, -3, 2)
        let c = point("C", 1, 4, 3)
        var polygon = SketchObject(kind: .polygon(vertices: [a.id, b.id, c.id]))
        polygon.order = 4
        polygon.style.color = .accent
        polygon.style.fillOpacity = 0.07
        let ab = segment(a, b, 5)
        let bc = segment(b, c, 6)
        let ca = segment(c, a, 7)
        // Add the midpoints and the dashed midsegment that follows them.
        let d = midpoint(a, b, "D", 8)
        let e = midpoint(b, c, "E", 9)
        let f = midpoint(c, a, "F", 10)
        var de = segment(d, e, 11)
        de.style.dash = .dashed
        de.style.color = .secondaryInk
        // Close the sample with a caption explaining what to drag.
        let captionText = String(localized: "Drag A, B or C — the midsegment follows.")
        let caption = SketchObject(kind: .caption(captionText))
        var note = caption
        note.position = Vec2(-9, 7)
        note.order = 12
        note.style.color = .secondaryInk
        return [a, b, c, polygon, ab, bc, ca, d, e, f, de, note]
    }
}

/// A one-shot carrier for the starter sample chosen in the welcome sheet.
/// `DocumentGroup` builds the new document synchronously after the sheet calls
/// `newDocument`, so the choice only has to survive that call. Both the sheet
/// and the document builder run on the main actor, which is why this state is
/// isolated there rather than shared unsafely.
@MainActor
enum TemplateLibrary {
    static var pending: SketchTemplate?
}
