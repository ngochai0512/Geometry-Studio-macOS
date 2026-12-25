// Crash-recovery checkpoints for sketches that have unsaved changes.

import Foundation

/// A snapshot written while a sketch is being edited, so an abnormal exit does
/// not lose the work since the last save. It carries the whole document, so a
/// recovery restores settings, marks and tools as well as the objects.
struct RecoveryCheckpoint: Codable, Equatable {
    /// When the checkpoint was written.
    var savedAt: Date
    /// The sketch title at that moment, for the recovery prompt.
    var title: String
    /// The document as it stood when the checkpoint was written.
    var sketch: SketchDocument
}

extension RecoveryCheckpoint {
    /// Encodes the checkpoint as sorted-key JSON, the same shape the recovery
    /// file on disk holds.
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// Decodes a checkpoint written by `encoded()`, or throws when the bytes
    /// are not a checkpoint this build can read.
    static func decoded(from data: Data) throws -> RecoveryCheckpoint {
        try JSONDecoder().decode(RecoveryCheckpoint.self, from: data)
    }
}

/// Identifies which checkpoint belongs to which document. A saved window is
/// keyed by its file; an unsaved window carries its own id, so several untitled
/// windows never overwrite each other's checkpoints.
enum DocumentIdentity: Hashable {
    case file(URL)
    case untitled(UUID)

    /// Creates the identity for a document configuration's URL, or from the
    /// window's persisted id while it has never been saved.
    init(fileURL: URL?, untitledID: UUID) {
        if let fileURL {
            self = .file(fileURL)
        } else {
            self = .untitled(untitledID)
        }
    }

    /// The stem of this identity's checkpoint file. A file identity hashes its
    /// standardized path with FNV-1a, because Swift's `Hasher` is seeded per
    /// process and would name a different file on every launch. An untitled
    /// window uses its stable id, so two unsaved windows never share a file.
    var key: String {
        switch self {
        case .untitled(let id):
            return "untitled-\(id.uuidString.lowercased())"
        case .file(let url):
            return Self.fnv1a(url.standardizedFileURL.path)
        }
    }

    /// A 64-bit FNV-1a hash rendered as hex, stable across launches and builds.
    private static func fnv1a(_ text: String) -> String {
        var value: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            value ^= UInt64(byte)
            value = value &* 0x0000_0100_0000_01B3
        }
        return String(value, radix: 16)
    }
}

/// Reads and writes recovery checkpoints in Application Support. Checkpoints
/// live outside the document, so a crash cannot damage the saved sketch, and
/// they are cleared when the app exits normally.
enum RecoveryStore {
    /// The folder holding every checkpoint, created on the first write.
    static func defaultDirectory() -> URL {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(filePath: NSHomeDirectory())
                .appending(path: "Library/Application Support", directoryHint: .isDirectory)
        return base
            .appending(path: "Geometry Studio", directoryHint: .isDirectory)
            .appending(path: "Recovery", directoryHint: .isDirectory)
    }

    /// The checkpoint file for one document identity.
    static func checkpointURL(for identity: DocumentIdentity,
                              in directory: URL) -> URL {
        directory.appending(path: "\(identity.key).json")
    }

    /// Writes a checkpoint atomically, replacing the previous one for this
    /// document.
    static func save(_ checkpoint: RecoveryCheckpoint,
                     for identity: DocumentIdentity,
                     in directory: URL = defaultDirectory()) throws {
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        try checkpoint.encoded().write(to: checkpointURL(for: identity, in: directory),
                                       options: .atomic)
    }

    /// Reads the checkpoint for one document, or nil when there is none or it
    /// cannot be decoded. A damaged checkpoint is ignored rather than shown as
    /// a recovery the app cannot trust.
    static func load(for identity: DocumentIdentity,
                     in directory: URL = defaultDirectory()) -> RecoveryCheckpoint? {
        guard let data = try? Data(contentsOf: checkpointURL(for: identity, in: directory)) else {
            return nil
        }
        return try? RecoveryCheckpoint.decoded(from: data)
    }

    /// Removes the checkpoint for one document, after it was recovered or
    /// deliberately discarded.
    static func discard(for identity: DocumentIdentity,
                        in directory: URL = defaultDirectory()) {
        try? FileManager.default.removeItem(at: checkpointURL(for: identity, in: directory))
    }

    /// Removes every checkpoint, called on a normal exit so only an abnormal
    /// one leaves work to recover.
    static func discardAll(in directory: URL = defaultDirectory()) {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Whether a checkpoint is worth offering: only when the file has not been
    /// saved since the checkpoint was written, and the checkpoint differs from
    /// the sketch the window already holds. Without `fileModified`, as for an
    /// untitled window, any differing checkpoint qualifies.
    static func shouldOffer(_ checkpoint: RecoveryCheckpoint,
                            fileModified: Date?,
                            current: SketchDocument? = nil) -> Bool {
        if let current, checkpoint.sketch == current {
            return false
        }
        guard let fileModified else {
            return true
        }
        return checkpoint.savedAt > fileModified
    }
}
