// The GeoGebra interchange entry point: recognise the archive, read it into a
// sketch and write a sketch back out.

import Foundation

enum GeoGebraFile {
    enum Failure: LocalizedError, Equatable {
        case missingConstruction
        case notAConstruction

        var errorDescription: String? {
            switch self {
            case .missingConstruction:
                return String(localized: "The archive does not contain a construction file.")
            case .notAConstruction:
                return String(localized: "This file is not a GeoGebra construction.")
            }
        }
    }

    /// Whether the bytes could be a construction: a ZIP archive holding an XML
    /// construction file, or XML whose root element is `geogebra`. Other ZIPs,
    /// including this app's own `.gso` archive, fail this test.
    static func looksLikeGeoGebra(_ data: Data) -> Bool {
        if ZipArchive.isArchive(data) {
            guard let entries = try? ZipArchive.index(in: data) else {
                return false
            }
            return entries.contains { isConstructionEntry($0.name) }
        }
        let head = String(decoding: data.prefix(4096), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
        return head.hasPrefix("<") && head.contains("<geogebra")
    }

    /// Whether one archive entry is the construction XML this format reads.
    static func isConstructionEntry(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower == "geogebra.xml" || lower.hasSuffix(".xml")
    }

    /// Reads a construction from archive bytes, either a ZIP holding `geogebra.xml`
    /// or the XML file on its own.
    static func read(_ data: Data) throws -> GeoGebraImportResult {
        // Unpack the construction file when the bytes are an archive.
        let xmlData: Data
        if ZipArchive.isArchive(data) {
            let entries = try ZipArchive.entries(in: data)
            guard let entry = entries.first(where: { isConstructionEntry($0.name) }) else {
                throw Failure.missingConstruction
            }
            xmlData = entry.data
        } else {
            xmlData = data
        }
        // Parse and map the construction.
        let root = try GeoGebraXML.parse(xmlData)
        guard root.name == "geogebra" else {
            throw Failure.notAConstruction
        }
        return GeoGebraImporter(root: root).run()
    }

    /// Writes a sketch as a construction archive.
    static func write(_ document: SketchDocument) -> GeoGebraExportResult {
        GeoGebraExporter.export(document)
    }
}
