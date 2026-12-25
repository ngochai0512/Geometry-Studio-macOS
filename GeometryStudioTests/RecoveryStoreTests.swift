// Tests for crash-recovery checkpoints and their freshness rule.

import Foundation
import Testing
@testable import GeometryStudio

@Suite("Recovery checkpoints")
struct RecoveryStoreTests {
    /// A fixed checklist for the freshness rule: nothing here touches the file
    /// system, so the decision is tested without a document on disk.
    private func checkpoint(at date: Date, objects: Int = 1) -> RecoveryCheckpoint {
        var sketch = SketchDocument()
        sketch.title = "Recovered"
        sketch.objects = (0..<objects).map { index in
            var object = SketchObject(kind: .freePoint)
            object.position = Vec2(Double(index), 0)
            return object
        }
        return RecoveryCheckpoint(savedAt: date, title: sketch.title, sketch: sketch)
    }

    /// Verifies a checkpoint older than the file on disk is not offered, which is
    /// how a normal save suppresses an already-handled recovery.
    @Test("a checkpoint older than the saved file is not offered")
    func olderThanFileIsStale() {
        let saved = Date(timeIntervalSinceReferenceDate: 1_000)
        let newerFile = Date(timeIntervalSinceReferenceDate: 1_100)
        #expect(!RecoveryStore.shouldOffer(checkpoint(at: saved), fileModified: newerFile))
    }

    /// Verifies a checkpoint written after the file's last save is offered, and
    /// that a missing file (a moved or deleted sketch) always qualifies.
    @Test("a newer checkpoint, or one with no file, is offered")
    func newerOrMissingIsOffered() {
        let saved = Date(timeIntervalSinceReferenceDate: 1_100)
        let olderFile = Date(timeIntervalSinceReferenceDate: 1_000)
        #expect(RecoveryStore.shouldOffer(checkpoint(at: saved), fileModified: olderFile))
        #expect(RecoveryStore.shouldOffer(checkpoint(at: saved), fileModified: nil))
    }

    /// Verifies a checkpoint identical to the open sketch is never offered, even
    /// when it is newer than the file, so reopening a file cannot prompt with
    /// the very content already on screen.
    @Test("a checkpoint matching the open sketch is not offered")
    func identicalSketchIsNotOffered() {
        let recovered = checkpoint(at: Date(timeIntervalSinceReferenceDate: 1_100))
        #expect(!RecoveryStore.shouldOffer(recovered,
                                           fileModified: nil,
                                           current: recovered.sketch))
        var changed = recovered.sketch
        changed.title = "Edited"
        #expect(RecoveryStore.shouldOffer(recovered,
                                          fileModified: nil,
                                          current: changed))
    }

    /// Verifies identity keys are stable for the same path or untitled id, and
    /// distinct for different paths and different untitled windows. A per-process
    /// hash would break the first property; sharing one untitled key would make
    /// two unsaved windows overwrite each other's checkpoint.
    @Test("identity keys are stable and distinct")
    func identityKeys() {
        let first = DocumentIdentity(fileURL: URL(filePath: "/tmp/one.gso"), untitledID: UUID())
        let same = DocumentIdentity(fileURL: URL(filePath: "/tmp/one.gso"), untitledID: UUID())
        let other = DocumentIdentity(fileURL: URL(filePath: "/tmp/two.gso"), untitledID: UUID())
        let untitledA = UUID()
        let untitledB = UUID()

        #expect(first.key == same.key)
        #expect(first.key != other.key)
        #expect(DocumentIdentity(fileURL: nil, untitledID: untitledA).key == "untitled-\(untitledA.uuidString.lowercased())")
        #expect(DocumentIdentity(fileURL: nil, untitledID: untitledA) == .untitled(untitledA))
        #expect(DocumentIdentity(fileURL: nil, untitledID: untitledA).key
                != DocumentIdentity(fileURL: nil, untitledID: untitledB).key)
    }

    /// Verifies a checkpoint round-trips through its JSON form with the sketch,
    /// title and timestamp intact.
    @Test("a checkpoint round-trips through JSON")
    func checkpointRoundTrip() throws {
        let original = checkpoint(at: Date(timeIntervalSinceReferenceDate: 123_456.75), objects: 3)

        let decoded = try RecoveryCheckpoint.decoded(from: original.encoded())

        #expect(decoded.title == original.title)
        #expect(decoded.sketch == original.sketch)
        #expect(abs(decoded.savedAt.timeIntervalSince(original.savedAt)) < 1e-3)
    }

    /// Verifies bytes that are not a checkpoint are refused rather than decoding
    /// into a misleading empty recovery.
    @Test("damaged checkpoint bytes are refused")
    func damagedCheckpointThrows() {
        #expect(throws: (any Error).self) {
            _ = try RecoveryCheckpoint.decoded(from: Data("not a checkpoint".utf8))
        }
    }
}
