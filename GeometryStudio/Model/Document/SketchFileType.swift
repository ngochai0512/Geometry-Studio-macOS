// The exported gsp document type.

import UniformTypeIdentifiers

extension UTType {
    /// Matches the exported declaration in `App/Info.plist`. Declaring it in
    /// code keeps the open and save panels filtering by `.gsp` even when the
    /// executable runs unbundled under `swift run`.
    static let geometryStudioSketch = UTType(exportedAs: "com.geometrystudio.gsp",
                                             conformingTo: .json)

    /// A GeoGebra construction archive. When the system has no declaration for the
    /// extension this is a dynamic type, which still filters the panels by `.ggb`.
    static let geoGebraArchive = UTType(filenameExtension: "ggb")
        ?? UTType(importedAs: "org.geogebra.ggb", conformingTo: .zip)
}
