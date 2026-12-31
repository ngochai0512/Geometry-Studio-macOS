// GeoGebra XML, label allocation and value formatting for the exporter.

import Foundation

extension GeoGebraExporter {
    // MARK: - XML

    /// Builds the whole `geogebra.xml` document, repeating the elements in the
    /// kernel and construction sections as the format does.
    static func documentXML(title: String, settings: CanvasSettings,
                                    elements: [String], commands: [String]) -> String {
        var lines: [String] = []
        lines.append("<?xml version=\"1.0\" encoding=\"utf-8\"?>")
        lines.append("<geogebra format=\"5.0\" version=\"5.0.0.0\" app=\"classic\" platform=\"w\">")
        lines.append("<euclidianView>")
        lines.append("<viewNumber viewNo=\"1\"/>")
        lines.append("<size width=\"900\" height=\"700\"/>")
        lines.append("<coordSystem xZero=\"450\" yZero=\"350\" scale=\"\(number(settings.scale))\""
                     + " yscale=\"\(number(settings.scale))\"/>")
        lines.append("<evSettings axes=\"\(settings.axes)\" grid=\"\(settings.grid)\""
                     + " gridIsBold=\"\(settings.gridBold)\" pointCapturing=\"3\""
                     + " labelingStyle=\"0\"/>")
        lines.append("<axis id=\"0\" show=\"\(settings.axes)\"/>")
        lines.append("<axis id=\"1\" show=\"\(settings.axes)\"/>")
        lines.append("</euclidianView>")
        lines.append("<kernel>")
        lines.append("<coords x=\"0\" y=\"0\" z=\"1\"/>")
        lines.append("<angleUnit unit=\"\(settings.angleUnit == .radians ? "radian" : "degree")\"/>")
        lines.append(contentsOf: elements)
        lines.append("</kernel>")
        lines.append("<construction title=\"\(escape(title))\" author=\"\" date=\"\">")
        lines.append(contentsOf: elements)
        lines.append(contentsOf: commands)
        lines.append("</construction>")
        lines.append("</geogebra>")
        return lines.joined(separator: "\n")
    }

    /// Builds one `<element>` with its display attributes and geometry.
    static func elementXML(object: SketchObject, label: String,
                                   spec: ElementSpec) -> String {
        var lines: [String] = []
        lines.append("<element type=\"\(spec.type)\" label=\"\(escape(label))\">")
        lines.append("<show object=\"\(object.visible)\" label=\"\(object.showLabel)\"/>")
        let color = object.style.color
        lines.append("<objColor r=\"\(channel(color.r))\" g=\"\(channel(color.g))\""
                     + " b=\"\(channel(color.b))\" alpha=\"\(number(object.style.fillOpacity))\"/>")
        lines.append("<layer val=\"0\"/>")
        lines.append("<labelMode val=\"0\"/>")
        lines.append("<lineStyle thickness=\"\(thickness(object.style.lineWidth))\""
                     + " type=\"\(lineType(object.style.dash))\" typeHidden=\"1\"/>")
        if spec.isPoint {
            lines.append("<pointSize val=\"\(pointSize(object.style.pointSize))\"/>")
            lines.append("<pointStyle val=\"\(pointStyle(object.style.pointShape))\"/>")
        }
        if let coords = spec.coords {
            lines.append("<coords x=\"\(number(coords.x))\" y=\"\(number(coords.y))\""
                         + " z=\"\(number(coords.z))\"/>")
        }
        if let start = spec.start {
            lines.append("<startPoint x=\"\(number(start.x))\" y=\"\(number(start.y))\" z=\"1\"/>")
        }
        if let end = spec.end {
            lines.append("<endPoint x=\"\(number(end.x))\" y=\"\(number(end.y))\" z=\"1\"/>")
        }
        if let matrix = spec.matrix {
            lines.append("<matrix A0=\"\(number(matrix[0]))\" A1=\"\(number(matrix[1]))\""
                         + " A2=\"\(number(matrix[2]))\" B0=\"\(number(matrix[3]))\""
                         + " B1=\"\(number(matrix[4]))\" B2=\"\(number(matrix[5]))\""
                         + " C0=\"\(number(matrix[6]))\" C1=\"\(number(matrix[7]))\""
                         + " C2=\"\(number(matrix[8]))\"/>")
        }
        if let value = spec.value {
            lines.append("<value val=\"\(number(value))\"/>")
        }
        if let text = spec.text {
            lines.append("<value val=\"\(escape(text))\"/>")
        }
        if let expression = spec.expression {
            lines.append("<expression exp=\"\(escape(expression))\"/>")
        }
        if let slider = spec.slider {
            lines.append("<slider min=\"\(number(slider.minimum))\""
                         + " max=\"\(number(slider.maximum))\" absolute=\"true\"/>")
        }
        lines.append("<fix val=\"\(object.isLocked)\"/>")
        lines.append("</element>")
        return lines.joined(separator: "\n")
    }

    /// Builds one `<command>` with its ordered inputs and output.
    static func commandXML(name: String, inputs: [String], output: String) -> String {
        var lines: [String] = []
        lines.append("<command name=\"\(escape(name))\">")
        for (index, input) in inputs.enumerated() {
            lines.append("<input a\(index)=\"\(escape(input))\"/>")
        }
        lines.append("<output a0=\"\(escape(output))\"/>")
        lines.append("</command>")
        return lines.joined(separator: "\n")
    }

    // MARK: - Labels

    /// Picks a unique GeoGebra identifier for every object, keeping the user's own
    /// label when it is already valid.
    static func makeLabels(_ objects: [SketchObject]) -> [UUID: String] {
        var used: Set<String> = []
        var labels: [UUID: String] = [:]
        var pointIndex = 0
        var otherIndex = 0
        for object in objects {
            let candidate = object.label
            if isValidLabel(candidate), !used.contains(candidate) {
                used.insert(candidate)
                labels[object.id] = candidate
                continue
            }
            let name = nextLabel(point: object.isPointLike, pointIndex: &pointIndex,
                                 otherIndex: &otherIndex, used: &used)
            labels[object.id] = name
        }
        return labels
    }

    /// Whether `label` is an identifier a construction file accepts.
    static func isValidLabel(_ label: String) -> Bool {
        guard let first = label.first, first.isLetter, first.isASCII else {
            return false
        }
        guard label.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else {
            return false
        }
        return !reservedLabels.contains(label)
    }

    /// Names a construction reserves for coordinates, constants and axes.
    private static let reservedLabels: Set<String> = ["x", "y", "z", "e", "pi"]

    /// Returns the next free generated name: A, B, … for points and a, b, … for
    /// everything else, with a numeric suffix after the alphabet.
    static func nextLabel(point: Bool, pointIndex: inout Int,
                                  otherIndex: inout Int, used: inout Set<String>) -> String {
        while true {
            let index = point ? pointIndex : otherIndex
            let base = point ? UInt8(65 + index % 26) : UInt8(97 + index % 26)
            let letter = String(UnicodeScalar(base))
            let name = index < 26 ? letter : letter + String(index / 26)
            if point {
                pointIndex += 1
            } else {
                otherIndex += 1
            }
            if !used.contains(name) {
                used.insert(name)
                return name
            }
        }
    }

    // MARK: - Formatting

    /// Formats a number for XML: locale independent, and never a non-finite token.
    static func number(_ value: Double) -> String {
        guard value.isFinite else {
            return "0"
        }
        return String(value)
    }

    /// Formats a colour channel as the 0–255 integer the file stores.
    static func channel(_ value: Double) -> Int {
        Int((min(max(value, 0), 1) * 255).rounded())
    }

    /// Maps a stroke width onto the 1–13 thickness scale.
    static func thickness(_ width: Double) -> Int {
        if width < (LineWeight.hairline.width + LineWeight.thin.width) / 2 {
            return 1
        }
        if width < (LineWeight.thin.width + LineWeight.regular.width) / 2 {
            return 2
        }
        if width < (LineWeight.regular.width + LineWeight.bold.width) / 2 {
            return 3
        }
        if width < (LineWeight.bold.width + LineWeight.heavy.width) / 2 {
            return 5
        }
        return 8
    }

    /// Maps a dash style onto the file's line-type code.
    static func lineType(_ dash: DashStyle) -> Int {
        switch dash {
        case .solid:
            return 0
        case .dashed:
            return 1
        case .dotted:
            return 2
        }
    }

    /// Converts a point radius to the 1–9 marker size scale.
    static func pointSize(_ size: Double) -> Int {
        min(max(Int(((size - 2) / 0.5).rounded()), 1), 9)
    }

    /// Maps a marker shape onto the file's point-style code.
    static func pointStyle(_ shape: PointShape) -> Int {
        switch shape {
        case .filled:
            return 0
        case .cross:
            return 1
        case .hollow:
            return 2
        case .plus:
            return 3
        case .diamond:
            return 4
        case .triangle:
            return 5
        case .square:
            return 7
        case .star, .pentagon, .hexagon:
            return 0
        }
    }

    /// Escapes text for an XML attribute or body.
    static func escape(_ value: String) -> String {
        var result = value.replacingOccurrences(of: "&", with: "&amp;")
        result = result.replacingOccurrences(of: "<", with: "&lt;")
        result = result.replacingOccurrences(of: ">", with: "&gt;")
        result = result.replacingOccurrences(of: "\"", with: "&quot;")
        result = result.replacingOccurrences(of: "\n", with: "&#10;")
        return result
    }
}
