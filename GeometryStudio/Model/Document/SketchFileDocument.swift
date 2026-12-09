// The observable document SwiftUI reads and writes, plus the snapshot codec for the
// app's JSON and for GeoGebra constructions.

import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The observable document SwiftUI opens, saves and autosaves. `SketchModel`
/// owns the live editing state; this type is the on-disk shape it syncs to.
@Observable
final class SketchFileDocument: Document {
    static let readableContentTypes: [UTType] = [
        .geometryStudioSketch,
        .geoGebraArchive,
        .json
    ]
    static let writableContentTypes: [UTType] = [
        .geometryStudioSketch,
        .geoGebraArchive
    ]

    var sketch: SketchDocument
    /// Not persisted. Set when a damaged file was partly recovered on load so
    /// the window can tell the user once.
    var recoveryNote: String?
    /// Not persisted. Set when a construction was imported and some objects could
    /// not be represented, so the window can say what was skipped.
    var importNote: String?

    /// Creates a document around a sketch, carrying the one-shot notes left by a partly
    /// damaged file or by an import that skipped objects.
    init(sketch: SketchDocument = SketchDocument(), recoveryNote: String? = nil,
         importNote: String? = nil) {
        self.sketch = sketch
        self.recoveryNote = recoveryNote
        self.importNote = importNote
    }

    /// Builds the reader that turns file bytes into a snapshot, reporting a wrapper without
    /// regular file contents as a corrupt file.
    func reader(configuration: sending ReadConfiguration) -> sending FileWrapperDocumentReader<SketchSnapshot> {
        FileWrapperDocumentReader(configuration) { fileWrapper in
            guard let data = fileWrapper.regularFileContents else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return try SketchSnapshot.decode(from: data)
        }
    }

    /// Builds the writer that encodes a snapshot into the file type the panel chose:
    /// the app's JSON for `.gsp`, a construction archive for `.ggb`.
    func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<SketchSnapshot> {
        // The writer closure receives the previous wrapper, not the configuration,
        // so read the chosen file type here.
        let contentType = configuration.contentType
        // Write the archive when the panel chose the construction type; fall back to
        // the extension so a system declaration for `.ggb` cannot misroute the write.
        let writesArchive = contentType == .geoGebraArchive
            || contentType.preferredFilenameExtension?.lowercased() == "ggb"
        return FileWrapperDocumentWriter(configuration) { snapshot, _ in
            if writesArchive {
                return FileWrapper(regularFileWithContents: GeoGebraFile.write(snapshot.sketch).data)
            }
            return FileWrapper(regularFileWithContents: try snapshot.encodedData())
        }
    }

    /// Packages the sketch and the one-shot notes as the value the writer encodes. Runs
    /// on the main actor, where SwiftUI mutates the document.
    @MainActor
    func snapshot(contentType: UTType) async throws -> sending SketchSnapshot {
        SketchSnapshot(sketch: sketch, recoveryNote: recoveryNote, importNote: importNote)
    }

    /// Adopts a snapshot from the reader, replacing the sketch and the one-shot notes.
    /// The previous snapshot is unused because the document keeps no history.
    @MainActor
    func apply(snapshot: sending SketchSnapshot, previous: sending SketchSnapshot?) async throws {
        sketch = snapshot.sketch
        recoveryNote = snapshot.recoveryNote
        importNote = snapshot.importNote
    }
}

/// The value the reader decodes and the writer encodes. Split from the
/// document so the codec is testable without a SwiftUI read configuration,
/// which has no public initializer.
struct SketchSnapshot {
    var sketch: SketchDocument
    var recoveryNote: String?
    var importNote: String?

    /// Decodes a sketch from file bytes. A GeoGebra archive is imported; the app's
    /// own JSON falls back to salvage when the full decode fails for any reason other
    /// than an unsupported revision.
    static func decode(from data: Data) throws -> SketchSnapshot {
        // Import a construction instead of decoding JSON.
        if GeoGebraFile.looksLikeGeoGebra(data) {
            let result = try GeoGebraFile.read(data)
            return SketchSnapshot(sketch: result.document,
                                  importNote: importNote(for: result.warnings))
        }
        // Take the strict decode when the whole file is sound.
        do {
            let sketch = try JSONDecoder().decode(SketchDocument.self, from: data)
            return SketchSnapshot(sketch: sketch)
        } catch let error as DocumentError {
            // A newer revision is refused, never salvaged.
            throw error
        } catch {
            // Recover what still parses from a damaged file.
            guard let result = SketchDocument.salvage(from: data) else {
                throw error
            }
            let note = "Geometry Studio recovered \(result.recovered) of \(result.total) objects "
                + "from a damaged file. Save a copy before making changes."
            return SketchSnapshot(sketch: result.document, recoveryNote: note)
        }
    }

    /// Encodes the sketch as pretty-printed, sorted-key JSON, the `.gsp` on-disk shape.
    func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(sketch)
    }

    /// Turns the importer's skipped-object list into the one note the window shows.
    /// Nil when everything imported, and capped so the alert stays readable.
    private static func importNote(for warnings: [String]) -> String? {
        guard !warnings.isEmpty else {
            return nil
        }
        let count = warnings.count
        let heading = count == 1
            ? "One object could not be imported and was skipped."
            : "\(count) objects could not be imported and were skipped."
        let shown = warnings.prefix(4).joined(separator: " ")
        let rest = count > 4 ? " …and \(count - 4) more." : ""
        return "\(heading) \(shown)\(rest)"
    }
}
