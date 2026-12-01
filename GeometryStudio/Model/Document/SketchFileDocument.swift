// The observable document SwiftUI reads and writes, plus the JSON snapshot codec.

import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The observable document SwiftUI opens, saves and autosaves. `SketchModel`
/// owns the live editing state; this type is the on-disk shape it syncs to.
@Observable
final class SketchFileDocument: Document {
    static let readableContentTypes: [UTType] = [.geometryStudioSketch, .json]
    static let writableContentTypes: [UTType] = [.geometryStudioSketch]

    var sketch: SketchDocument
    /// Not persisted. Set when a damaged file was partly recovered on load so
    /// the window can tell the user once.
    var recoveryNote: String?

    /// Creates a document around a sketch, carrying the recovery note left by a partly
    /// damaged file.
    init(sketch: SketchDocument = SketchDocument(), recoveryNote: String? = nil) {
        self.sketch = sketch
        self.recoveryNote = recoveryNote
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

    /// Builds the writer that encodes a snapshot into one regular JSON file.
    func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<SketchSnapshot> {
        FileWrapperDocumentWriter(configuration) { snapshot, _ in
            FileWrapper(regularFileWithContents: try snapshot.encodedData())
        }
    }

    /// Packages the sketch and recovery note as the value the writer encodes. Runs on the
    /// main actor, where SwiftUI mutates the document.
    @MainActor
    func snapshot(contentType: UTType) async throws -> sending SketchSnapshot {
        SketchSnapshot(sketch: sketch, recoveryNote: recoveryNote)
    }

    /// Adopts a snapshot from the reader, replacing the sketch and the recovery note. The
    /// previous snapshot is unused because the document keeps no history.
    @MainActor
    func apply(snapshot: sending SketchSnapshot, previous: sending SketchSnapshot?) async throws {
        sketch = snapshot.sketch
        recoveryNote = snapshot.recoveryNote
    }
}

/// The value the reader decodes and the writer encodes. Split from the
/// document so the codec is testable without a SwiftUI read configuration,
/// which has no public initializer.
struct SketchSnapshot {
    var sketch: SketchDocument
    var recoveryNote: String?

    /// Decodes a sketch from file bytes, falling back to salvage when the full decode fails
    /// for any reason other than an unsupported revision. A recovered file carries a note
    /// saying how many objects survived, so the window can warn once.
    static func decode(from data: Data) throws -> SketchSnapshot {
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
}
