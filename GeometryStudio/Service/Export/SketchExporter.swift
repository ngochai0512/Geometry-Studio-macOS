// Save panel, remembered choices, Finder notification and share items.

import AppKit
import CoreTransferable
import UniformTypeIdentifiers

/// Drives File ▸ Export: one save panel per format, then writes the file.
/// The last directory and format are remembered, and the result is posted so
/// the window can show a toast with Show in Finder instead of a status line.
@MainActor
enum SketchExporter {
    private static let directoryKey = "export.lastDirectory"
    private static let formatKey = "export.lastFormat"

    /// Runs File ▸ Export for `format`, asking for a destination and writing it.
    static func export(_ format: SketchExportFormat, model: SketchModel) {
        run(format, model: model)
    }

    /// Repeats the last format, so a second export needs one panel, not a menu choice.
    static func exportAgain(model: SketchModel) {
        let raw = UserDefaults.standard.string(forKey: formatKey)
        let format = raw.flatMap(SketchExportFormat.init(rawValue:)) ?? .pdf
        run(format, model: model)
    }

    /// Shows the save panel for `format`, writes the file, then posts `.exportFinished`
    /// with the URL or a failure message and remembers the directory and format.
    private static func run(_ format: SketchExportFormat, model: SketchModel) {
        // Configure the panel: allowed type, suggested name, last directory.
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = "\(suggestedName(for: model)).\(format.fileExtension)"
        if let directory = UserDefaults.standard.url(forKey: directoryKey) {
            panel.directoryURL = directory
        }

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        // Render the document; report a nil render as a toast.
        guard let data = data(for: format, model: model) else {
            let message = Strings.Status.couldNotExport(format.title)
            model.statusMessage = message
            post(model: model, message: message)
            return
        }
        // Write atomically, then remember the destination and announce it.
        do {
            try data.write(to: url, options: .atomic)
            model.statusMessage = Strings.Status.exported(url.lastPathComponent)
            UserDefaults.standard.set(url.deletingLastPathComponent(), forKey: directoryKey)
            UserDefaults.standard.set(format.rawValue, forKey: formatKey)
            NotificationCenter.default.post(name: .exportFinished, object: model,
                                            userInfo: ["url": url])
        } catch {
            // The panel already validated the path; a failure here is a write
            // error, and the toast is the app's non-modal channel.
            let message = Strings.Status.couldNotSave(url.lastPathComponent)
            model.statusMessage = message
            post(model: model, message: message)
        }
    }

    /// Posts `.exportFinished` with a failure message instead of a file URL.
    private static func post(model: SketchModel, message: String) {
        NotificationCenter.default.post(name: .exportFinished, object: model,
                                        userInfo: ["message": message])
    }

    /// Renders `format` at the shared export canvas size.
    /// PDF and PNG use `SketchRenderOutput`; SVG exports a fitted snapshot so the
    /// vector page matches the printed one.
    private static func data(for format: SketchExportFormat, model: SketchModel) -> Data? {
        let size = SketchExportMetrics.size
        switch format {
        case .pdf:
            return SketchRenderOutput.pdf(for: model.document, fitting: size)
        case .png:
            return SketchRenderOutput.png(for: model.document, fitting: size)
        case .svg:
            let snapshot = SketchRenderOutput.snapshot(of: model.document, fitting: size)
            let svg = SVGExporter(objects: snapshot.objects,
                                  settings: snapshot.settings,
                                  size: size,
                                  title: model.document.title).svg()
            return svg.data(using: .utf8)
        }
    }

    /// Runs File ▸ Export ▸ GeoGebra: asks for a destination and writes the
    /// construction archive, naming any objects the writer had to skip.
    static func exportGeoGebra(model: SketchModel) {
        // Configure the panel like the image exports, but for the archive type.
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.geoGebraArchive]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = "\(suggestedName(for: model)).ggb"
        if let directory = UserDefaults.standard.url(forKey: directoryKey) {
            panel.directoryURL = directory
        }

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        // Build and write the archive, with the live viewport as the view window.
        let result = GeoGebraFile.write(model.documentWithViewport)
        do {
            try result.data.write(to: url, options: .atomic)
        } catch {
            // The panel already validated the path; a failure here is a write error.
            let message = Strings.Status.couldNotSave(url.lastPathComponent)
            model.statusMessage = message
            post(model: model, message: message)
            return
        }

        // Announce the file, carrying what could not be represented when anything was.
        UserDefaults.standard.set(url.deletingLastPathComponent(), forKey: directoryKey)
        model.statusMessage = Strings.Status.exported(url.lastPathComponent)
        var userInfo: [String: Any] = ["url": url]
        if !result.warnings.isEmpty {
            userInfo["warning"] = result.warnings.prefix(3).joined(separator: " ")
        }
        NotificationCenter.default.post(name: .exportFinished, object: model,
                                        userInfo: userInfo)
    }

    /// Derives a safe file name from the document title.
    /// Replaces `/` and `:` with `-`, and falls back to "Sketch" when the title is empty.
    static func suggestedName(for model: SketchModel) -> String {
        let title = model.document.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        return cleaned.isEmpty ? "Sketch" : cleaned
    }
}

/// Lazily rendered exports for ShareLink. Building one is cheap; the PDF or PNG
/// is rendered and written to a temporary file only when the share sheet asks.
enum SketchShareError: Error {
    case renderFailed
    case writeFailed
}

struct SketchPDFShare: Transferable {
    let document: SketchDocument
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { item in
            let url = try await writeTemporaryExport(named: item.name,
                                                     pathExtension: "pdf") {
                SketchRenderOutput.pdf(for: item.document,
                                       fitting: SketchExportMetrics.size)
            }
            return SentTransferredFile(url)
        }
    }
}

struct SketchSVGShare: Transferable {
    let document: SketchDocument
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .svg) { item in
            let url = try await writeTemporaryExport(named: item.name,
                                                     pathExtension: "svg") {
                let snapshot = SketchRenderOutput.snapshot(of: item.document,
                                                           fitting: SketchExportMetrics.size)
                let svg = SVGExporter(objects: snapshot.objects,
                                      settings: snapshot.settings,
                                      size: SketchExportMetrics.size,
                                      title: snapshot.document.title).svg()
                return svg.data(using: .utf8)
            }
            return SentTransferredFile(url)
        }
    }
}

struct SketchPNGShare: Transferable {
    let document: SketchDocument
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { item in
            let url = try await writeTemporaryExport(named: item.name,
                                                     pathExtension: "png") {
                SketchRenderOutput.png(for: item.document,
                                       fitting: SketchExportMetrics.size)
            }
            return SentTransferredFile(url)
        }
    }
}

/// Renders an export on the main actor and writes it to a fresh temporary
/// folder for the share sheet. Throws `renderFailed` when the renderer returns
/// nil and `writeFailed` on a file-system error; each call gets its own folder,
/// so repeated shares cannot collide.
private func writeTemporaryExport(
    named name: String,
    pathExtension: String,
    data: @escaping @MainActor () -> Data?
) async throws -> URL {
    let rendered = await MainActor.run { data() }
    guard let rendered else {
        throw SketchShareError.renderFailed
    }
    let base = name.isEmpty ? "Sketch" : name
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "GeometryStudioShare-\(UUID().uuidString)",
                   directoryHint: .isDirectory)
    let url = directory.appending(path: "\(base).\(pathExtension)")
    do {
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        try rendered.write(to: url, options: .atomic)
    } catch {
        throw SketchShareError.writeFailed
    }
    return url
}
