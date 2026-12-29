// Tests for document coding, settings defaults and unit conversion.

import Foundation
import Testing
@testable import GeometryStudio

@MainActor
@Suite("Document and units")
struct DocumentTests {
    /// Verifies a fresh `CanvasSettings` starts in centimetres, hundredths and degrees,
    /// with new points unnamed.
    @Test("new sketches default to centimetres, hundredths and degrees")
    func observedDefaults() {
        let settings = CanvasSettings()
        #expect(settings.lengthUnit == .cm)
        #expect(settings.precision == 2)
        #expect(settings.angleUnit == .degrees)
        #expect(!settings.autoNamePoints)
        #expect(settings.traceLength == 800)
        #expect(settings.traceFade)
        #expect(!settings.axesArrows)
        #expect(settings.axesTicks)
        #expect(AngleUnit.allCases == [.degrees, .radians])
    }

    /// Verifies unit factors follow the 72-point inch: an inch is 2.54 cm and a pixel 2.54/72.
    @Test("unit factors follow the 72-point inch")
    func unitFactors() {
        #expect(LengthUnit.cm.perUnit == 1)
        #expect(abs(LengthUnit.inches.perUnit - 2.54) < 1e-12)
        #expect(abs(LengthUnit.pixels.perUnit - 2.54 / 72) < 1e-12)
        #expect(abs(SketchMetrics.pixelsPerCentimetre - 72 / 2.54) < 1e-12)
    }

    /// Verifies a document survives a JSON round trip with its objects, settings and title intact,
    /// and decodes at `SketchDocument.currentVersion`.
    @Test("a document round-trips through JSON")
    func roundTrip() throws {
        // Build a document with a distinctive value in every setting.
        var document = SketchDocument()
        var object = SketchObject(kind: .freePoint)
        object.position = Vec2(1.5, -2)
        document.objects = [object]
        document.settings.precision = 4
        document.settings.lengthUnit = .cm
        document.settings.gridType = .triangular
        document.settings.gridColor = RGBA(hex: 0xE6E6EB)
        document.settings.gridBold = true
        document.settings.backgroundColor = RGBA(0.1, 0.2, 0.3, 0.5)
        document.settings.axesLabels = false
        document.settings.axesTicks = false
        document.settings.axesArrows = true
        let labelStyle = AxisLabelStyle(bold: false, serif: true)
        document.settings.axesLabelStyle = labelStyle
        document.title = "Round Trip"

        let data = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)

        // Every value must come back unchanged.
        #expect(decoded.title == "Round Trip")
        #expect(decoded.objects.count == 1)
        #expect(decoded.objects.first?.position == Vec2(1.5, -2))
        #expect(decoded.settings.precision == 4)
        #expect(decoded.settings.lengthUnit == .cm)
        #expect(decoded.settings.gridType == .triangular)
        #expect(decoded.settings.gridColor == RGBA(hex: 0xE6E6EB))
        #expect(decoded.settings.gridBold)
        #expect(decoded.settings.backgroundColor == RGBA(0.1, 0.2, 0.3, 0.5))
        #expect(!decoded.settings.axesLabels)
        #expect(!decoded.settings.axesTicks)
        #expect(decoded.settings.axesArrows)
        #expect(decoded.settings.axesLabelStyle == labelStyle)
        #expect(decoded.version == SketchDocument.currentVersion)
    }

    /// Verifies transform marks survive a round trip, and a file without the `marks` key decodes
    /// with no marks.
    @Test("transform marks round-trip and older files default to none")
    func transformMarksRoundTrip() throws {
        // Set every kind of mark against real point ids.
        var document = SketchDocument()
        let a = SketchObject(kind: .freePoint)
        let b = SketchObject(kind: .freePoint)
        let c = SketchObject(kind: .freePoint)
        document.objects = [a, b, c]
        document.marks.mirror = a.id
        document.marks.center = b.id
        document.marks.angle = AngleMark(a: a.id, vertex: b.id, c: c.id)
        document.marks.ratio = RatioMark(first: a.id, second: b.id)
        document.marks.vector = VectorMark(from: a.id, to: c.id)

        let data = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)

        #expect(decoded.marks == document.marks)

        // Drop the key as an older file would, then decode it again.
        var root = try #require(jsonObject(from: data))
        root.removeValue(forKey: "marks")
        let legacy = try JSONSerialization.data(withJSONObject: root)
        let old = try JSONDecoder().decode(SketchDocument.self, from: legacy)

        #expect(old.marks.isEmpty)
    }

    /// Verifies the Tier 2 kinds round-trip unchanged: parameter, construction, vector, coordinate
    /// system and graph.
    @Test("new Tier 2 object kinds round-trip")
    func tierTwoKindsRoundTrip() throws {
        var document = SketchDocument()
        let a = SketchObject(kind: .freePoint)
        let b = SketchObject(kind: .freePoint)
        let parameter = SketchObject(kind: .parameter(value: 2.5, minimum: 0, maximum: 10))
        let bisector = SketchObject(kind: .construction(.perpendicularBisector(a: a.id, b: b.id)))
        let vector = SketchObject(kind: .vector(.fromPoints(from: a.id, to: b.id)))
        let system = SketchObject(kind: .coordinateSystem(kind: .polar, origin: a.id,
                                                           step: 2.54, unit: .inches))
        let graph = SketchObject(kind: .graph(.derivative("x^2")))
        document.objects = [a, b, parameter, bisector, vector, system, graph]

        let data = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)

        #expect(decoded.objects == document.objects)
    }

    /// Verifies a measurement table keeps its driver and columns through a
    /// round trip.
    @Test("a measurement table round-trips")
    func tableRoundTrip() throws {
        var document = SketchDocument()
        let driver = SketchObject(kind: .freePoint)
        let distance = SketchObject(kind: .measurement(.distance, refs: [driver.id, driver.id]))
        let table = SketchObject(kind: .table(driver: driver.id, measures: [distance.id]))
        document.objects = [driver, distance, table]

        let data = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)

        #expect(decoded.objects == document.objects)
    }

    /// Verifies a radius circle keeps its radius and its sector fill through a round trip.
    @Test("new object kinds preserve their added data")
    func newObjectKindsRoundTrip() throws {
        var document = SketchDocument()
        let center = SketchObject(kind: .freePoint)
        var circle = SketchObject(kind: .circleRadius(center: center.id, radius: 4))
        circle.arcFill = .sector
        document.objects = [center, circle]

        let data = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)

        #expect(decoded.objects.count == 2)
        guard case .circleRadius(_, let radius)? = decoded.objects.last?.kind else {
            Issue.record("expected a radius circle")
            return
        }
        #expect(abs(radius - 4) < 1e-12)
        #expect(decoded.objects.last?.arcFill == .sector)
    }

    /// Verifies a sketch survives the `.gso` archive codec with no recovery note.
    @Test("a sketch snapshot round-trips through its archive codec")
    func fileDocumentRoundTrip() throws {
        var document = SketchDocument()
        document.title = "Saved"
        var object = SketchObject(kind: .freePoint)
        object.position = Vec2(-1, 3)
        document.objects = [object]
        let file = SketchSnapshot(sketch: document)

        let data = try SketchArchive.encode(file.sketch)
        let read = try SketchSnapshot.decode(from: data)

        #expect(read.sketch == document)
        #expect(read.recoveryNote == nil)
        #expect(read.repairNote == nil)
    }

    /// Verifies the archive writer is deterministic: encoding the same sketch twice
    /// produces the same bytes, including the fixed ZIP timestamp.
    @Test("the archive codec writes deterministic bytes")
    func archiveIsDeterministic() throws {
        var document = SketchDocument()
        document.objects = [SketchObject(kind: .freePoint)]
        let first = try SketchArchive.encode(document)
        let second = try SketchArchive.encode(document)
        #expect(first == second)
    }

    /// Verifies a stored preview rides along as its own entry: the sketch still
    /// decodes, the preview reads back byte for byte, and encoding stays
    /// deterministic with the preview included.
    @Test("a stored preview survives alongside the document entry")
    func previewEntryRoundTrips() throws {
        var document = SketchDocument()
        document.title = "Previewed"
        document.objects = [SketchObject(kind: .freePoint)]
        let png = Data("fake-png-bytes".utf8)

        let data = try SketchArchive.encode(document, previewPNG: png)
        let again = try SketchArchive.encode(document, previewPNG: png)

        #expect(data == again)
        #expect(try SketchSnapshot.decode(from: data).sketch == document)
        #expect(try SketchArchive.previewPNG(in: data) == png)
        #expect(try ZipArchive.index(in: data).map(\.name)
            == [SketchArchive.documentEntryName, SketchArchive.previewEntryName])
    }

    /// Verifies an archive written without a preview reports none, so sketches
    /// saved before previews existed stay preview-less rather than failing.
    @Test("an archive without a preview reports none")
    func missingPreviewIsNil() throws {
        var document = SketchDocument()
        document.objects = [SketchObject(kind: .freePoint)]

        let data = try SketchArchive.encode(document)

        #expect(try SketchArchive.previewPNG(in: data) == nil)
    }

    /// Verifies an archive without a `document.json` entry is refused rather than
    /// mistaken for a construction.
    @Test("an archive without a document entry is refused")
    func foreignArchiveIsRefused() {
        let archive = ZipArchive.archive(entries: [
            ZipArchive.Entry(name: "notes.txt", data: Data("hello".utf8))
        ])
        #expect(throws: SketchArchiveError.self) {
            _ = try SketchSnapshot.decode(from: archive)
        }
    }

    /// Verifies `SketchModel.blankDocument()` starts empty and titled "Untitled Sketch".
    @Test("a new document starts blank")
    func newDocumentIsBlank() {
        let document = SketchModel.blankDocument()

        #expect(document.objects.isEmpty)
        #expect(document.title == "Untitled Sketch")
    }

    /// Verifies a file with one unreadable object loads the rest and reports a recovery note.
    @Test("a damaged document loads what still decodes and leaves a note")
    func fileDocumentSalvage() throws {
        // Build a document, then break the second object's kind.
        var document = SketchDocument()
        document.title = "Damaged"
        document.objects = [
            SketchObject(kind: .freePoint),
            SketchObject(kind: .freePoint)
        ]
        var root = try #require(jsonObject(from: JSONEncoder().encode(document)))
        var objects = try #require(root["objects"] as? [[String: Any]])
        objects[1]["kind"] = "not a kind"
        root["objects"] = objects
        let json = try JSONSerialization.data(withJSONObject: root)
        let data = try ZipArchive.checkedArchive(entries: [
            ZipArchive.Entry(name: SketchArchive.documentEntryName, data: json)
        ])

        // The readable object and the title survive; the note records the damage.
        let read = try SketchSnapshot.decode(from: data)

        #expect(read.sketch.objects.count == 1)
        #expect(read.sketch.title == "Damaged")
        #expect(read.recoveryNote != nil)
    }

    /// Verifies duplicate object IDs are replaced before evaluation, so a
    /// hand-edited archive cannot trap the geometry dictionary.
    @Test("duplicate object IDs are repaired on load")
    func duplicateIDsAreRepaired() throws {
        var document = SketchDocument()
        var first = SketchObject(kind: .freePoint)
        var second = SketchObject(kind: .freePoint)
        second.id = first.id
        first.position = Vec2(1, 2)
        second.position = Vec2(3, 4)
        document.objects = [first, second]

        let data = try SketchArchive.encode(document)
        let read = try SketchSnapshot.decode(from: data)

        #expect(read.sketch.objects.count == 2)
        #expect(Set(read.sketch.objects.map(\.id)).count == 2)
        #expect(read.repairNote != nil)

        // The evaluator now builds without trapping.
        var evaluator = GeometryEval(objects: read.sketch.objects,
                                     settings: read.sketch.settings)
        for object in read.sketch.objects {
            _ = evaluator.evaluate(object.id)
        }
    }

    /// Verifies a mark that names a missing object is cleared, while the object that
    /// remains is kept.
    @Test("stale marks are cleared on load")
    func staleMarksAreCleared() throws {
        var document = SketchDocument()
        document.objects = [SketchObject(kind: .freePoint)]
        document.marks.mirror = UUID()

        let data = try SketchArchive.encode(document)
        let read = try SketchSnapshot.decode(from: data)

        #expect(read.sketch.marks.mirror == nil)
        #expect(read.sketch.objects.count == 1)
        #expect(read.repairNote != nil)
    }

    /// Verifies the graph style defaults round-trip and older blobs fall back to
    /// a regular solid line.
    @Test("graph style preferences round-trip and default to regular solid")
    func graphStylePreference() throws {
        var appearance = AppearancePreferences()
        appearance.graphLineWidth = LineWeight.bold.width
        appearance.graphDash = .dashed
        let data = try JSONEncoder().encode(appearance)
        let decoded = try JSONDecoder().decode(AppearancePreferences.self, from: data)
        #expect(decoded.graphLineWidth == LineWeight.bold.width)
        #expect(decoded.graphDash == .dashed)

        let legacy = try JSONDecoder().decode(AppearancePreferences.self,
                                              from: Data("{}".utf8))
        #expect(legacy.graphLineWidth == LineWeight.regular.width)
        #expect(legacy.graphDash == .solid)
    }

    /// Verifies a new graph takes the graph thickness and dash, while a segment
    /// keeps the regular solid line.
    @Test("new graphs take the configured thickness and dash")
    func graphDefaults() {
        var appearance = AppearancePreferences()
        appearance.graphLineWidth = LineWeight.heavy.width
        appearance.graphDash = .dotted

        let model = SketchModel()
        let graph = model.defaultObjectStyle(for: .functionPlot("x^2"),
                                             appearance: appearance)
        #expect(graph.lineWidth == LineWeight.heavy.width)
        #expect(graph.dash == .dotted)

        let segment = model.defaultObjectStyle(for: .segment(a: UUID(), b: UUID()),
                                              appearance: appearance)
        #expect(segment.lineWidth == LineWeight.regular.width)
        #expect(segment.dash == .solid)
    }

    /// Verifies the graph style command restyles plots and derivatives, and
    /// leaves a segment's line alone.
    @Test("applying a graph style restyles only graphs")
    func applyGraphStyle() {
        let model = SketchModel()
        var plot = SketchObject(kind: .functionPlot("x^2"))
        plot.style.lineWidth = LineWeight.thin.width
        let derivative = SketchObject(kind: .graph(.derivative("x^2")))
        let segment = SketchObject(kind: .segment(a: UUID(), b: UUID()))
        model.objects = [plot, derivative, segment]

        model.applyGraphStyle(lineWidth: LineWeight.heavy.width, dash: .dotted)

        #expect(model.objects[0].style.lineWidth == LineWeight.heavy.width)
        #expect(model.objects[0].style.dash == .dotted)
        #expect(model.objects[1].style.lineWidth == LineWeight.heavy.width)
        #expect(model.objects[1].style.dash == .dotted)
        #expect(model.objects[2].style.lineWidth == LineWeight.regular.width)
        #expect(model.objects[2].style.dash == .solid)
    }

    /// Verifies applying canvas defaults copies every document-owned setting
    /// while keeping the sketch's own zoom and pan.
    @Test("applying canvas defaults updates every canvas setting")
    func applyCanvasDefaultsCoversEveryField() {
        let model = SketchModel()
        var updated = CanvasSettings()
        updated.grid = false
        updated.gridType = .polar
        updated.gridColor = .orange
        updated.gridBold = true
        updated.backgroundColor = .rose
        updated.customBackground = .teal
        updated.paperBackground = .violet
        updated.theme = .custom
        updated.axes = false
        updated.axesLabels = false
        updated.axesTicks = false
        updated.axesArrows = true
        updated.axesLabelStyle.bold = true
        updated.axesLabelStyle.serif = true
        updated.snap = true
        updated.snapToPoints = false
        updated.snapToIntersections = false
        updated.showLabels = false
        updated.autoNamePoints = true
        updated.showLengths = false
        updated.smartGuides = false
        updated.traceLength = 1200
        updated.traceFade = false
        updated.angleSnap = 15
        updated.lengthUnit = .inches
        updated.angleUnit = .radians
        updated.precision = 4

        model.applyCanvasDefaults(updated)

        var expected = updated
        expected.scale = model.document.settings.scale
        expected.center = model.document.settings.center
        #expect(model.document.settings == expected)
    }

    /// Verifies the point-shape command restyles every point-like object and
    /// leaves paths alone.
    @Test("applying a point shape restyles only points")
    func applyPointShape() {
        let model = SketchModel()
        var point = SketchObject(kind: .freePoint)
        point.style.pointShape = .filled
        var midpoint = SketchObject(kind: .midpoint(a: UUID(), b: UUID()))
        midpoint.style.pointShape = .filled
        let segment = SketchObject(kind: .segment(a: UUID(), b: UUID()))
        model.objects = [point, midpoint, segment]

        model.applyPointShape(.triangle)

        #expect(model.objects[0].style.pointShape == .triangle)
        #expect(model.objects[1].style.pointShape == .triangle)
        #expect(model.objects[2].style.pointShape == .filled)
    }

    /// Verifies a family colour change restyles only that family.
    @Test("applying a family colour restyles only that family")
    func applyFamilyColor() {
        let model = SketchModel()
        var point = SketchObject(kind: .freePoint)
        point.style.color = .accent
        var segment = SketchObject(kind: .segment(a: UUID(), b: UUID()))
        segment.style.color = .ink
        var circle = SketchObject(kind: .circle(center: UUID(), through: UUID()))
        circle.style.color = .violet
        model.objects = [point, segment, circle]

        model.applyFamilyColor(.orange, for: .line)

        #expect(model.objects[0].style.color == .accent)
        #expect(model.objects[1].style.color == .orange)
        #expect(model.objects[2].style.color == .violet)
    }

    /// Verifies an unversioned document decodes as revision 0 and migrates to the current
    /// revision with its title intact.
    @Test("an unversioned sketch is revision 0 and migrates")
    func unversionedMigrates() throws {
        // Encode a current document, then decode a copy with no revision key.
        var document = SketchDocument()
        document.title = "Legacy"
        var root = try #require(jsonObject(from: JSONEncoder().encode(document)))
        root.removeValue(forKey: "version")
        let legacy = try JSONSerialization.data(withJSONObject: root)

        let decoded = try JSONDecoder().decode(SketchDocument.self, from: legacy)

        #expect(decoded.version == SketchDocument.currentVersion)
        #expect(decoded.title == "Legacy")
    }

    /// Verifies a sketch missing newer settings keys falls back to documented defaults:
    /// centimetres, degrees, an orthogonal grid and the 72-point inch scale.
    @Test("a sketch missing newer keys uses defaults")
    func missingKeysUseDefaults() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "title": "Old Sketch",
            "objects": [],
            "settings": ["precision": 4, "lengthUnit": "cm"]
        ])

        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)

        #expect(decoded.title == "Old Sketch")
        #expect(decoded.settings.precision == 4)
        #expect(decoded.settings.lengthUnit == .cm)
        #expect(decoded.settings.grid)
        #expect(decoded.settings.axes)
        #expect(decoded.settings.showLabels)
        #expect(decoded.settings.angleUnit == .degrees)
        #expect(decoded.settings.gridType == .orthogonal)
        #expect(decoded.settings.gridColor == RGBA(hex: 0x1C1C1F))
        #expect(!decoded.settings.gridBold)
        #expect(decoded.settings.backgroundColor == RGBA(1, 1, 1))
        #expect(decoded.settings.axesLabels)
        #expect(decoded.settings.axesTicks)
        #expect(!decoded.settings.axesArrows)
        #expect(decoded.settings.axesLabelStyle == AxisLabelStyle())
        #expect(decoded.settings.scale == SketchMetrics.pixelsPerCentimetre)
        #expect(decoded.settings.smartGuides)
        #expect(decoded.settings.angleSnap == 0)
        // Older sketches predate unnamed points, so they keep automatic lettering.
        #expect(decoded.settings.autoNamePoints)
        #expect(decoded.settings.traceLength == 800)
        #expect(decoded.settings.traceFade)
    }

    /// Verifies sketches saved while the GPU renderer existed still open after
    /// its setting was removed; the unknown key is ignored.
    @Test("a legacy renderer setting is ignored")
    func legacyRendererSettingIgnored() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "title": "Legacy Renderer",
            "objects": [],
            "settings": ["useMetalRenderer": true]
        ])
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)
        #expect(decoded.title == "Legacy Renderer")
        #expect(decoded.settings.axes)
    }

    /// Verifies the retired directed-degrees angle unit decodes as degrees so
    /// older sketches keep opening, while the picker offers only degrees and
    /// radians.
    @Test("legacy directed degrees decode as degrees")
    func legacyDirectedDegrees() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "objects": [],
            "settings": ["angleUnit": "directedDegrees"]
        ])
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)
        #expect(decoded.settings.angleUnit == .degrees)
        #expect(AngleUnit.allCases == [.degrees, .radians])
    }

    /// Verifies the triangle template wires six point-like objects and one three-vertex polygon.
    @Test("the triangle template wires its objects together")
    func triangleTemplate() throws {
        let document = SketchTemplate.triangle.document(settings: CanvasSettings())

        #expect(document.objects.count == 12)
        #expect(document.objects.filter(\.isPointLike).count == 6)
        let polygon = try #require(document.objects.first(where: {
            if case .polygon = $0.kind {
                return true
            }
            return false
        }))
        guard case .polygon(let vertices) = polygon.kind else {
            Issue.record("expected a polygon")
            return
        }
        #expect(vertices.count == 3)
    }

    /// Verifies an object missing `style`, `showLabel` and `isLocked` decodes with defaults:
    /// a 1.5 pt line width, a filled point, a visible label and unlocked state.
    @Test("an object missing newer keys uses defaults")
    func objectMissingKeysUsesDefaults() throws {
        var object = SketchObject(kind: .freePoint)
        object.label = "A"
        var raw = try #require(jsonObject(from: JSONEncoder().encode(object)))
        raw.removeValue(forKey: "style")
        raw.removeValue(forKey: "showLabel")
        raw.removeValue(forKey: "isLocked")
        let data = try JSONSerialization.data(withJSONObject: raw)

        let decoded = try JSONDecoder().decode(SketchObject.self, from: data)

        #expect(decoded.label == "A")
        #expect(decoded.showLabel)
        #expect(!decoded.isLocked)
        #expect(decoded.style.lineWidth == 1.5)
        #expect(decoded.style.pointShape == .filled)
    }

    /// Verifies a revision from a newer build is refused with `DocumentError.unsupportedVersion`,
    /// not silently truncated.
    @Test("a newer document revision is refused, not silently truncated")
    func futureVersionRejected() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "version": 99,
            "title": "From The Future",
            "objects": []
        ])

        #expect(throws: DocumentError.unsupportedVersion(99)) {
            _ = try JSONDecoder().decode(SketchDocument.self, from: data)
        }
    }

    /// Verifies `SketchDocument.salvage` keeps the objects that still decode and reports the
    /// recovered count.
    @Test("salvage keeps the objects that still decode")
    func salvageReadableObjects() throws {
        // Build a two-object document and break the second.
        var document = SketchDocument()
        document.title = "Damaged"
        let a = SketchObject(kind: .freePoint)
        let b = SketchObject(kind: .midpoint(a: a.id, b: a.id))
        document.objects = [a, b]
        var root = try #require(jsonObject(from: JSONEncoder().encode(document)))
        var objects = try #require(root["objects"] as? [[String: Any]])
        objects[1]["kind"] = "not a kind"
        root["objects"] = objects
        let damaged = try JSONSerialization.data(withJSONObject: root)

        // One of the two objects is recovered, and the title rides along.
        let result = try #require(SketchDocument.salvage(from: damaged))

        #expect(result.recovered == 1)
        #expect(result.total == 2)
        #expect(result.document.objects.first?.id == a.id)
        #expect(result.document.title == "Damaged")
    }

    /// Reads JSON data as a top-level dictionary so a test can edit or drop keys, or nil when the
    /// data is not an object.
    private func jsonObject(from data: Data) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
