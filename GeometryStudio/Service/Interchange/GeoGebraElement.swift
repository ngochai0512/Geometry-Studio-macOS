// The element and command records read from a GeoGebra construction, before they
// are mapped onto this app's object model.

import Foundation

/// One `<element>` of the construction: its identity, geometry and display
/// attributes, as written in the file.
struct GeoGebraElement {
    var label: String
    var type: String
    /// Whether the object is drawn at all; auxiliary objects are helpers.
    var show = true
    var showLabel = false
    /// Whether the file stated visibility, so a merge knows when to read the other
    /// section's copy instead.
    var hasShow = false
    var color: RGBA?
    /// Polygon fill opacity, 0–1.
    var fillAlpha: Double = 0
    /// GeoGebra line thickness, 1–13.
    var lineThickness: Double?
    /// 0 solid, 1 dashed, 2 dotted, 3 dash-dot.
    var lineType: Int?
    var pointSize: Double?
    /// 0 filled, 1 cross, 2 hollow, 3 plus, 4 diamond, 5/6 triangle, 7/8 square.
    var pointStyle: Int?
    var isFixed = false
    var isAuxiliary = false
    var hasFix = false
    var hasAuxiliary = false
    /// Point coordinates, or the `(a, b)` coefficients of a straight object.
    var coords: Vec2?
    var coordsZ: Double = 1
    var startPoint: Vec2?
    var endPoint: Vec2?
    /// A conic's 3×3 matrix in row order: A0 A1 A2 B0 B1 B2 C0 C1 C2.
    var matrix: [Double]?
    var value: Double?
    var text: String?
    var expression: String?
    var sliderMinimum: Double?
    var sliderMaximum: Double?

    /// Reads one element node, returning nil when it has no label or type.
    static func parse(_ node: GeoGebraNode) -> GeoGebraElement? {
        guard let label = node.attribute("label"),
              let type = node.attribute("type") else {
            return nil
        }
        var element = GeoGebraElement(label: label, type: type)

        // Visibility and label mode.
        if let show = node.firstChild("show") {
            element.show = show.attribute("object").map { $0 == "true" } ?? true
            element.showLabel = show.attribute("label").map { $0 == "true" } ?? false
            element.hasShow = true
        }
        if let fixed = node.firstChild("fix") {
            element.isFixed = fixed.attribute("val") == "true"
            element.hasFix = true
        }
        if let auxiliary = node.firstChild("auxiliary") {
            element.isAuxiliary = auxiliary.attribute("val") == "true"
            element.hasAuxiliary = true
        }

        // Colour and stroke.
        if let color = node.firstChild("objColor") {
            element.color = parseColor(color)
            element.fillAlpha = clampUnit(color.number("alpha") ?? 0)
        }
        if let line = node.firstChild("lineStyle") {
            element.lineThickness = line.number("thickness")
            element.lineType = line.number("type").map { Int($0) }
        }
        if let size = node.firstChild("pointSize") {
            element.pointSize = size.number("val")
        }
        if let style = node.firstChild("pointStyle") {
            element.pointStyle = style.number("val").map { Int($0) }
        }

        // Geometry.
        if let coords = node.firstChild("coords") {
            element.coords = Vec2(coords.number("x") ?? 0, coords.number("y") ?? 0)
            element.coordsZ = coords.number("z") ?? 1
        }
        if let start = node.firstChild("startPoint") {
            element.startPoint = Vec2(start.number("x") ?? 0, start.number("y") ?? 0)
        }
        if let end = node.firstChild("endPoint") {
            element.endPoint = Vec2(end.number("x") ?? 0, end.number("y") ?? 0)
        }
        if let matrix = node.firstChild("matrix") {
            let keys = ["A0", "A1", "A2", "B0", "B1", "B2", "C0", "C1", "C2"]
            let values = keys.compactMap { matrix.number($0) }
            if values.count == keys.count {
                element.matrix = values
            }
        }

        // Value, text and slider bounds.
        if let value = node.firstChild("value") {
            element.value = value.number("val")
            element.text = value.attribute("val")
        }
        if let expression = node.firstDescendant("expression") {
            element.expression = expression.attribute("exp")
        }
        if let slider = node.firstChild("slider") {
            element.sliderMinimum = slider.number("min")
            element.sliderMaximum = slider.number("max")
        }
        return element
    }

    /// Reads an `<objColor>` element, treating channels above 1 as 0–255 values and
    /// keeping alpha on the 0–1 scale.
    private static func parseColor(_ node: GeoGebraNode) -> RGBA {
        let red = node.number("r") ?? 0
        let green = node.number("g") ?? 0
        let blue = node.number("b") ?? 0
        // The documented channels are 0–255; accept 0–1 too so hand-written files
        // and older exports still read.
        let scale: Double = max(red, green, blue) > 1 ? 255 : 1
        return RGBA(red / scale, green / scale, blue / scale)
    }

    /// Clamps a raw alpha to the 0–1 range, dividing 0–255 values first.
    private static func clampUnit(_ raw: Double) -> Double {
        let value = raw > 1 ? raw / 255 : raw
        return min(max(value, 0), 1)
    }
}

/// One `<command>`: the GeoGebra command that defines an object and the labels it
/// reads and produces.
struct GeoGebraCommand {
    var name: String
    var inputs: [String]
    var outputs: [String]
    /// Which output this object is, so a command that returns two intersections
    /// gives each its own index.
    var outputIndex: Int = 0

    /// Reads every command under `construction` and indexes them by output label.
    /// GeoGebra writes parents before children, so the first command naming a label
    /// is the one that defines it.
    static func index(_ construction: GeoGebraNode) -> [String: GeoGebraCommand] {
        var commands: [String: GeoGebraCommand] = [:]
        for node in construction.childElements("command") {
            guard let name = node.attribute("name") else {
                continue
            }
            let inputs = orderedLabels(node, element: "input")
            let outputs = orderedLabels(node, element: "output")
            for (index, label) in outputs.enumerated() {
                commands[label] = GeoGebraCommand(name: name, inputs: inputs,
                                                  outputs: outputs, outputIndex: index)
            }
        }
        return commands
    }

    /// Reads `a0`, `a1`, … attributes in numeric order, so `a10` sorts after `a2`.
    private static func orderedLabels(_ node: GeoGebraNode, element: String) -> [String] {
        node.childElements(element)
            .compactMap { child in
                child.attributes
                    .filter { $0.key.hasPrefix("a") }
                    .compactMap { key, value -> (Int, String)? in
                        guard let index = Int(key.dropFirst()) else {
                            return nil
                        }
                        return (index, value)
                    }
                    .min { $0.0 < $1.0 }
                    .map(\.1)
            }
    }
}
