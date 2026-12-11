// The exported gso document type and the GeoGebra interchange type.

import UniformTypeIdentifiers

extension UTType {
    /// The app's native sketch: a ZIP archive holding `document.json`.
    /// Matches the exported declaration in `App/Info.plist`. Declaring it in
    /// code keeps the open and save panels filtering by `.gso` even when the
    /// executable runs unbundled under `swift run`.
    static let geometryStudioArchive = UTType(exportedAs: "com.geometrystudio.gso",
                                              conformingTo: .zip)

    /// A GeoGebra construction archive. Declared as an imported type in
    /// `App/Info.plist` so the save panel has a real display name instead of a
    /// dynamic `dyn.…` type.
    static let geoGebraArchive = UTType(importedAs: "org.geogebra.ggb",
                                         conformingTo: .zip)
}
