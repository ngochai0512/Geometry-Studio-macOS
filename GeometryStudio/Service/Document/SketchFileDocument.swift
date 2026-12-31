// The observable document SwiftUI reads and writes, the .gso archive codec and
// the GeoGebra construction bridge.

import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Errors raised while opening the app's own archive.
enum SketchArchiveError: LocalizedError, Equatable {
    case foreignDocument
    case unrecognisedArchive
    case notASketch

    var errorDescription: String? {
        switch self {
        case .foreignDocument:
            return String(localized: "This archive belongs to another app.")
        case .unrecognisedArchive:
            return String(localized: "This archive is neither a Geometry Studio sketch nor a GeoGebra construction.")
        case .notASketch:
            return String(localized: "This file is not a Geometry Studio sketch or a GeoGebra construction.")
        }
    }
}

/// Errors raised while saving a document.
enum SketchSaveError: LocalizedError {
    case lossyConstruction([String])

    var errorDescription: String? {
        switch self {
        case .lossyConstruction(let warnings):
            let shown = warnings.prefix(3).joined(separator: " ")
            return String(format: String(localized: "GeoGebra cannot represent every object in this sketch. %@ Save as .gso to keep them, or use File > Export GeoGebra… for a warned lossy copy."),
                          shown)
        }
    }
}

/// The observable document SwiftUI opens, saves and autosaves. `SketchModel`
/// owns the live editing state; this type is the on-disk shape it syncs to.
@Observable
final class SketchFileDocument: Document {
    static let readableContentTypes: [UTType] = [
        .geometryStudioArchive,
        .geoGebraArchive
    ]
    /// The save panel and new-document action prefer the format chosen in Settings.
    /// Only the two supported containers are listed, in preference order.
    static var writableContentTypes: [UTType] {
        switch AppPreferences.defaultDocumentFormat() {
        case .geometryStudio:
            return [.geometryStudioArchive, .geoGebraArchive]
        case .geoGebra:
            return [.geoGebraArchive, .geometryStudioArchive]
        }
    }

    /// The content type the next new document should use.
    static var defaultContentType: UTType {
        writableContentTypes.first ?? .geometryStudioArchive
    }

    var sketch: SketchDocument
    /// Not persisted. Set when a damaged file was partly recovered on load so
    /// the window can tell the user once.
    var recoveryNote: String?
    /// Not persisted. Set when a construction was imported and some objects could
    /// not be represented, so the window can say what was skipped.
    var importNote: String?
    /// Not persisted. Set when a load repaired duplicate IDs, invalid values or
    /// stale references, so the window can say what changed.
    var repairNote: String?
    /// Not persisted. The sketch the cached preview was rendered from, so an
    /// unchanged sketch reuses the render instead of re-rendering per autosave.
    private var cachedPreviewSketch: SketchDocument?
    /// Not persisted. The last rendered preview PNG, paired with
    /// `cachedPreviewSketch`.
    private var cachedPreviewPNG: Data?

    /// Creates a document around a sketch, carrying the one-shot notes left by a partly
    /// damaged file, an import that skipped objects, or a load-time repair.
    init(sketch: SketchDocument = SketchDocument(), recoveryNote: String? = nil,
         importNote: String? = nil, repairNote: String? = nil) {
        self.sketch = sketch
        self.recoveryNote = recoveryNote
        self.importNote = importNote
        self.repairNote = repairNote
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
    /// the app's `.gso` archive, or a construction archive for `.ggb`.
    func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<SketchSnapshot> {
        // The writer closure receives the previous wrapper, not the configuration,
        // so read the chosen file type here.
        let contentType = configuration.contentType
        // Write the construction when the panel chose that type; fall back to the
        // extension so a system declaration for `.ggb` cannot misroute the write.
        let writesConstruction = contentType == .geoGebraArchive
            || contentType.preferredFilenameExtension?.lowercased() == "ggb"
        return FileWrapperDocumentWriter(configuration) { snapshot, _ in
            if writesConstruction {
                // A Save As must not silently drop objects: the explicit export
                // path is the one that writes a lossy copy and reports skips.
                let result = GeoGebraFile.write(snapshot.sketch)
                guard result.warnings.isEmpty else {
                    throw SketchSaveError.lossyConstruction(result.warnings)
                }
                return FileWrapper(regularFileWithContents: result.data)
            }
            return FileWrapper(regularFileWithContents: try SketchArchive.encode(snapshot.sketch,
                                                                                 previewPNG: snapshot.previewPNG))
        }
    }

    /// Packages the sketch and the one-shot notes as the value the writer encodes. Runs
    /// on the main actor, where SwiftUI mutates the document. A native save also
    /// renders the stored preview Quick Look shows; a construction save carries
    /// none and skips the render.
    @MainActor
    func snapshot(contentType: UTType) async throws -> sending SketchSnapshot {
        // Mirror the writer's routing: constructions are written when the panel
        // chose that type or the `.ggb` extension, and they store no preview.
        let writesConstruction = contentType == .geoGebraArchive
            || contentType.preferredFilenameExtension?.lowercased() == "ggb"
        return SketchSnapshot(sketch: sketch,
                              recoveryNote: recoveryNote,
                              importNote: importNote,
                              repairNote: repairNote,
                              previewPNG: writesConstruction ? nil : previewPNG())
    }

    /// Renders the stored preview for the current sketch, reusing the cached
    /// render while the sketch is unchanged. A failed render caches nothing,
    /// so the next save retries and the archive simply has no preview meanwhile.
    @MainActor
    private func previewPNG() -> Data? {
        if let cachedPreviewSketch, cachedPreviewSketch == sketch {
            return cachedPreviewPNG
        }
        guard let rendered = SketchRenderOutput.png(for: sketch,
                                                    fitting: SketchExportMetrics.previewSize,
                                                    scale: SketchExportMetrics.previewScale) else {
            return nil
        }
        cachedPreviewSketch = sketch
        cachedPreviewPNG = rendered
        return rendered
    }

    /// Adopts a snapshot from the reader, replacing the sketch and the one-shot notes.
    /// The previous snapshot is unused because the document keeps no history.
    @MainActor
    func apply(snapshot: sending SketchSnapshot, previous: sending SketchSnapshot?) async throws {
        sketch = snapshot.sketch
        recoveryNote = snapshot.recoveryNote
        importNote = snapshot.importNote
        repairNote = snapshot.repairNote
    }
}

/// The value the reader decodes and the writer encodes. Split from the
/// document so the codec is testable without a SwiftUI read configuration,
/// which has no public initializer.
struct SketchSnapshot {
    var sketch: SketchDocument
    var recoveryNote: String? = nil
    var importNote: String? = nil
    var repairNote: String? = nil
    /// PNG bytes for the archive's preview entry, rendered on a native save
    /// and nil for constructions and freshly decoded snapshots.
    var previewPNG: Data? = nil

    /// Decodes a snapshot from file bytes. A `.gso` archive is the app's own
    /// document; a ZIP or XML construction is imported; anything else is refused.
    static func decode(from data: Data) throws -> SketchSnapshot {
        // Native sketches and construction archives are both ZIP containers,
        // so inspect the central directory before expanding anything.
        if ZipArchive.isArchive(data) {
            let entries = try ZipArchive.index(in: data)
            if entries.contains(where: { $0.name == SketchArchive.documentEntryName }) {
                let contents = try SketchArchive.decode(from: data)
                return finalized(contents.sketch, recoveryNote: contents.recoveryNote)
            }
            if entries.contains(where: { GeoGebraFile.isConstructionEntry($0.name) }) {
                let result = try GeoGebraFile.read(data)
                return SketchSnapshot(sketch: result.document,
                                      importNote: importNote(for: result.warnings))
            }
            throw SketchArchiveError.unrecognisedArchive
        }
        // A bare XML construction is still readable.
        if GeoGebraFile.looksLikeGeoGebra(data) {
            let result = try GeoGebraFile.read(data)
            return SketchSnapshot(sketch: result.document,
                                  importNote: importNote(for: result.warnings))
        }
        throw SketchArchiveError.notASketch
    }

    /// Encodes the sketch as pretty-printed, sorted-key JSON. This is the
    /// `document.json` entry inside a `.gso` archive.
    func encodedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(sketch)
    }

    /// Runs the load-time repair pass and turns its findings into a one-shot note.
    private static func finalized(_ sketch: SketchDocument,
                                  recoveryNote: String?) -> SketchSnapshot {
        var sketch = sketch
        let repair = sketch.repair()
        return SketchSnapshot(sketch: sketch,
                              recoveryNote: recoveryNote,
                              repairNote: repair.isEmpty ? nil : repair.summary)
    }

    /// Turns the importer's skipped-object list into the one note the window shows.
    /// Nil when everything imported, and capped so the alert stays readable.
    private static func importNote(for warnings: [String]) -> String? {
        guard !warnings.isEmpty else {
            return nil
        }
        let count = warnings.count
        let heading = count == 1
            ? String(localized: "One object could not be imported and was skipped.")
            : String(format: String(localized: "%lld objects could not be imported and were skipped."),
                     count)
        let shown = warnings.prefix(4).joined(separator: " ")
        let rest = count > 4
            ? String(format: String(localized: " …and %lld more."), count - 4)
            : ""
        return "\(heading) \(shown)\(rest)"
    }
}

/// The app's native container: a deterministic ZIP archive holding a
/// `document.json` entry and, when one was rendered, a `preview.png` entry
/// for Quick Look. Pictures and page assets can be added as separate entries
/// without changing the document schema.
enum SketchArchive {
    static let documentEntryName = "document.json"
    /// The stored preview image Quick Look displays for the sketch.
    static let previewEntryName = "preview.png"

    /// What an archive decoded to, plus any one-shot recovery note.
    struct Contents {
        var sketch: SketchDocument
        var recoveryNote: String?
    }

    /// Packs a sketch into the native archive with no preview entry.
    static func encode(_ sketch: SketchDocument) throws -> Data {
        try encode(sketch, previewPNG: nil)
    }

    /// Packs a sketch into the native archive, including the preview entry
    /// when one is given. The document marker is stamped on the way out, so a
    /// hand-built document cannot write a foreign marker.
    static func encode(_ sketch: SketchDocument, previewPNG: Data?) throws -> Data {
        var sketch = sketch
        sketch.format = SketchDocument.formatIdentifier
        let json = try SketchSnapshot(sketch: sketch).encodedJSON()
        var entries = [ZipArchive.Entry(name: documentEntryName, data: json)]
        if let previewPNG {
            entries.append(ZipArchive.Entry(name: previewEntryName, data: previewPNG))
        }
        return try ZipArchive.checkedArchive(entries: entries)
    }

    /// Reads the stored preview PNG, or nil when the archive has none, as
    /// archives written before previews existed do. Loading a sketch never
    /// reads this entry, so a damaged preview cannot refuse the document.
    static func previewPNG(in data: Data) throws -> Data? {
        let index = try ZipArchive.index(in: data)
        guard index.contains(where: { $0.name == previewEntryName }) else {
            return nil
        }
        return try ZipArchive.entry(named: previewEntryName, in: data).data
    }

    /// Reads the native archive. A damaged `document.json` falls back to salvage
    /// object by object, and a revision from a newer build is refused.
    static func decode(from data: Data) throws -> Contents {
        let entry = try ZipArchive.entry(named: documentEntryName, in: data)
        let sketch: SketchDocument
        do {
            sketch = try JSONDecoder().decode(SketchDocument.self, from: entry.data)
        } catch let error as DocumentError {
            throw error
        } catch {
            guard let result = SketchDocument.salvage(from: entry.data) else {
                throw error
            }
            let note = String(
                format: String(localized: "Geometry Studio recovered %lld of %lld objects from a damaged document. Save a copy before making changes."),
                result.recovered, result.total
            )
            return Contents(sketch: result.document, recoveryNote: note)
        }
        guard sketch.format == SketchDocument.formatIdentifier else {
            throw SketchArchiveError.foreignDocument
        }
        return Contents(sketch: sketch, recoveryNote: nil)
    }
}
