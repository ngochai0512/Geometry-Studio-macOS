// Axis label formatting and text helpers shared by the grid and export.

import Foundation

extension GridMetrics {
    // MARK: - labels

    /// Formats one axis value in display units. Plain decimals are used for
    /// ordinary magnitudes; values at or beyond `scientificUpperThreshold` or
    /// below `scientificLowerThreshold` use scientific notation such as
    /// `5·10⁴` or `1.5·10⁵`, with Unicode superscripts.
    static func formatLabel(_ value: Double) -> String {
        guard value.isFinite else {
            return "0"
        }
        let magnitude = abs(value)
        if magnitude == 0 {
            return "0"
        }
        if magnitude >= scientificUpperThreshold || magnitude < scientificLowerThreshold {
            return scientific(value)
        }
        return plain(value)
    }

    /// Converts a world value to the number shown beside the axis, dividing by
    /// the display unit's world size first.
    static func formatLabel(worldValue: Double, worldUnitsPerDisplayUnit: Double) -> String {
        let unit = worldUnitsPerDisplayUnit.isFinite && worldUnitsPerDisplayUnit > 0
            ? worldUnitsPerDisplayUnit : 1
        return formatLabel(worldValue / unit)
    }

    /// Returns a plain decimal with trailing zeros removed, never `-0`.
    static func plain(_ value: Double) -> String {
        var text = String(format: "%.10f", value)
        if text.contains(".") {
            while text.hasSuffix("0") {
                text.removeLast()
            }
            if text.hasSuffix(".") {
                text.removeLast()
            }
        }
        return text == "-0" ? "0" : text
    }

    /// Returns a mantissa and a superscript power of ten, e.g. `1.5·10⁵`.
    static func scientific(_ value: Double) -> String {
        let negative = value < 0
        let magnitude = abs(value)
        var exponent = Int(floor(log10(magnitude)))
        var mantissa = magnitude / pow(10, Double(exponent))
        // Rounding a mantissa of 9.99… to 10 rolls into the next power.
        if abs(mantissa.rounded()) >= 10 {
            exponent += 1
            mantissa = 1
        }
        var text = String(format: "%.2f", mantissa)
        if text.contains(".") {
            while text.hasSuffix("0") {
                text.removeLast()
            }
            if text.hasSuffix(".") {
                text.removeLast()
            }
        }
        let sign = negative ? "-" : ""
        return "\(sign)\(text)·10\(superscript(exponent))"
    }

    /// Maps an integer exponent to Unicode superscript characters.
    static func superscript(_ exponent: Int) -> String {
        let digits: [Character: Character] = [
            "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴",
            "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
            "-": "⁻"
        ]
        return String(String(exponent).compactMap { digits[$0] })
    }

    // MARK: - legacy text helpers

    /// Formats an axis or scale-bar label for ordinary magnitudes: whole numbers
    /// drop the decimal, everything else keeps up to two places. Values outside
    /// the scientific thresholds route through `formatLabel`.
    static func cleanNumber(_ value: Double) -> String {
        guard value.isFinite else {
            return "0"
        }
        if abs(value) >= scientificUpperThreshold || (value != 0 && abs(value) < scientificLowerThreshold) {
            return formatLabel(value)
        }
        let rounded = (value * 100).rounded() / 100
        if abs(rounded - rounded.rounded()) < 1e-9 {
            return String(Int(rounded.rounded()))
        }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text == "-0" ? "0" : text
    }
}
