// Tests for the GeoGebra interchange: the ZIP container, the XML importer and the
// exporter's round trip.

import Foundation
import Testing
@testable import GeometryStudio

@Suite("GeoGebra interchange")
struct GeoGebraTests {
    /// A construction with points, a segment, a circle, a midpoint, a polygon, an
    /// angle and a caption, plus one object this build cannot represent.
    private var sampleXML: String {
        """
        <?xml version="1.0" encoding="utf-8"?>
        <geogebra format="5.0" version="5.0.0.0" app="classic" platform="w">
        <euclidianView>
        <evSettings axes="true" grid="false"/>
        <coordSystem xZero="0" yZero="0" scale="50" yscale="50"/>
        </euclidianView>
        <kernel>
        <element type="point" label="A">
        <show object="true" label="true"/>
        <objColor r="21" g="101" b="192" alpha="0.0"/>
        <pointSize val="5"/>
        <pointStyle val="0"/>
        <coords x="1" y="2" z="1"/>
        </element>
        <element type="point" label="B">
        <show object="true" label="true"/>
        <coords x="5" y="2" z="1"/>
        </element>
        </kernel>
        <construction title="Import Test">
        <element type="point" label="A"/>
        <element type="point" label="B"/>
        <element type="segment" label="f"/>
        <element type="conic" label="c"/>
        <element type="point" label="M"/>
        <element type="polygon" label="poly1"/>
        <element type="angle" label="alpha"/>
        <element type="text" label="text1"><value val="Hello"/></element>
        <element type="locus" label="loc1"/>
        <command name="Segment"><input a0="A"/><input a1="B"/><output a0="f"/></command>
        <command name="Circle"><input a0="A"/><input a1="B"/><output a0="c"/></command>
        <command name="Midpoint"><input a0="A"/><input a1="B"/><output a0="M"/></command>
        <command name="Polygon"><input a0="A"/><input a1="B"/><input a2="M"/><output a0="poly1"/></command>
        <command name="Angle"><input a0="A"/><input a1="M"/><input a2="B"/><output a0="alpha"/></command>
        </construction>
        </geogebra>
        """
    }

    /// Imports the sample and checks the object graph, geometry, style and view
    /// settings the importer is meant to preserve.
    @Test("a construction imports with its dependencies and style")
    func importSample() throws {
        let result = try GeoGebraFile.read(Data(sampleXML.utf8))
        let objects = result.document.objects

        #expect(result.document.title == "Import Test")
        #expect(objects.count == 8)
        #expect(result.document.settings.scale == 50)
        #expect(result.document.settings.axes)
        #expect(!result.document.settings.grid)
        // The unrepresentable locus is reported, not dropped silently.
        #expect(result.warnings.count == 1)

        let pointA = try #require(objects.first { $0.label == "A" })
        let pointB = try #require(objects.first { $0.label == "B" })
        #expect(pointA.position == Vec2(1, 2))
        #expect(pointB.position == Vec2(5, 2))
        #expect(pointA.showLabel)
        #expect(abs(pointA.style.color.r - 21.0 / 255) < 1e-7)
        #expect(abs(pointA.style.color.g - 101.0 / 255) < 1e-7)
        #expect(abs(pointA.style.color.b - 192.0 / 255) < 1e-7)

        // Each command becomes the object kind it names, wired to the same parents.
        guard case .segment(let a, let b)? = objects.first(where: { $0.label == "f" })?.kind else {
            Issue.record("the segment did not import")
            return
        }
        #expect(a == pointA.id)
        #expect(b == pointB.id)

        guard case .circle(let center, let through)? = objects.first(where: { $0.label == "c" })?.kind else {
            Issue.record("the circle did not import")
            return
        }
        #expect(center == pointA.id)
        #expect(through == pointB.id)

        guard case .midpoint? = objects.first(where: { $0.label == "M" })?.kind else {
            Issue.record("the midpoint did not import")
            return
        }
        guard case .polygon(let vertices)? = objects.first(where: { $0.label == "poly1" })?.kind else {
            Issue.record("the polygon did not import")
            return
        }
        #expect(vertices.count == 3)
        guard case .angle? = objects.first(where: { $0.label == "alpha" })?.kind else {
            Issue.record("the angle did not import")
            return
        }
        guard case .caption(let text)? = objects.first(where: { $0.label == "text1" })?.kind else {
            Issue.record("the caption did not import")
            return
        }
        #expect(text == "Hello")
    }

    /// Verifies a construction read from an archive is the same as one read from the
    /// bare XML, so the ZIP layer is transparent.
    @Test("an archived construction reads like bare XML")
    func archiveRoundTrip() throws {
        let archive = ZipArchive.archive(entries: [
            ZipArchive.Entry(name: "geogebra.xml", data: Data(sampleXML.utf8))
        ])
        #expect(GeoGebraFile.looksLikeGeoGebra(archive))
        let result = try GeoGebraFile.read(archive)
        #expect(result.document.objects.count == 8)
    }

    /// Verifies the app's own `.gso` container is not mistaken for a GeoGebra
    /// construction, because both are ZIP archives.
    @Test("a native archive is not a construction")
    func nativeArchiveIsNotAConstruction() {
        let archive = ZipArchive.archive(entries: [
            ZipArchive.Entry(name: SketchArchive.documentEntryName,
                             data: Data("{}".utf8))
        ])
        #expect(!GeoGebraFile.looksLikeGeoGebra(archive))
    }

    /// Verifies the ZIP writer and reader agree on names, sizes and bytes for both
    /// compressible and incompressible payloads.
    @Test("the ZIP container round-trips entries")
    func zipRoundTrip() throws {
        let entries = [
            ZipArchive.Entry(name: "geogebra.xml", data: Data(String(repeating: "<a/>", count: 200).utf8)),
            ZipArchive.Entry(name: "notes.txt", data: Data((0..<256).map { UInt8($0 % 251) }))
        ]
        let archive = ZipArchive.archive(entries: entries)
        let read = try ZipArchive.entries(in: archive)
        #expect(read.count == 2)
        #expect(read[0].name == "geogebra.xml")
        #expect(read[0].data == entries[0].data)
        #expect(read[1].data == entries[1].data)
    }

    /// Verifies a sketch survives export and re-import with its points, segment,
    /// circle and midpoint intact.
    @Test("a sketch survives an export and import")
    func exportRoundTrip() throws {
        var document = SketchDocument()
        var a = SketchObject(kind: .freePoint)
        a.label = "A"
        a.position = Vec2(-2, 0)
        var b = SketchObject(kind: .freePoint)
        b.label = "B"
        b.position = Vec2(2, 0)
        var segment = SketchObject(kind: .segment(a: a.id, b: b.id))
        segment.label = "f"
        var circle = SketchObject(kind: .circle(center: a.id, through: b.id))
        circle.label = "c"
        var midpoint = SketchObject(kind: .midpoint(a: a.id, b: b.id))
        midpoint.label = "M"
        document.objects = [a, b, segment, circle, midpoint]

        let exported = GeoGebraExporter.export(document)
        #expect(exported.warnings.isEmpty)

        let imported = try GeoGebraFile.read(exported.data)
        let objects = imported.document.objects
        #expect(objects.count == 5)
        let pointA = try #require(objects.first { $0.label == "A" })
        let pointB = try #require(objects.first { $0.label == "B" })
        #expect(pointA.position == Vec2(-2, 0))
        #expect(pointB.position == Vec2(2, 0))

        guard case .circle(let center, let through)? = objects.first(where: { $0.label == "c" })?.kind else {
            Issue.record("the circle did not survive")
            return
        }
        #expect(center == pointA.id)
        #expect(through == pointB.id)
        guard case .midpoint? = objects.first(where: { $0.label == "M" })?.kind else {
            Issue.record("the midpoint did not survive")
            return
        }
    }

    /// Verifies an object with no equivalent is reported by the exporter instead of
    /// being written as frozen geometry.
    @Test("the exporter reports kinds it cannot write")
    func exportReportsUnsupported() {
        var document = SketchDocument()
        let graph = SketchObject(kind: .graph(.derivative("x^2")))
        document.objects = [graph]
        let exported = GeoGebraExporter.export(document)
        #expect(exported.warnings.count == 1)
    }

    /// Verifies a measurement and a function plot import as live objects, and that
    /// the measurement evaluates to the distance between its points.
    @Test("measurements and function plots import as live objects")
    func importMeasurementAndFunction() throws {
        let xml = """
        <geogebra format="5.0">
        <construction title="Measure">
        <element type="point" label="A"><coords x="0" y="0" z="1"/></element>
        <element type="point" label="B"><coords x="3" y="4" z="1"/></element>
        <element type="numeric" label="d"/>
        <element type="function" label="f"><expression exp="x^2"/></element>
        <command name="Distance"><input a0="A"/><input a1="B"/><output a0="d"/></command>
        </construction>
        </geogebra>
        """
        let result = try GeoGebraFile.read(Data(xml.utf8))
        #expect(result.document.objects.count == 4)
        #expect(result.warnings.isEmpty)

        let measurement = try #require(result.document.objects.first { $0.label == "d" })
        guard case .measurement(let kind, let refs) = measurement.kind else {
            Issue.record("the distance did not import as a measurement")
            return
        }
        #expect(kind == .distance)
        #expect(refs.count == 2)

        let function = try #require(result.document.objects.first { $0.label == "f" })
        guard case .functionPlot(let expression) = function.kind else {
            Issue.record("the function did not import")
            return
        }
        #expect(expression == "x^2")

        // The measurement resolves through the evaluator to 5.
        var evaluator = GeometryEval(objects: result.document.objects,
                                     settings: result.document.settings)
        let value = evaluator.evaluate(measurement.id).value
        #expect(abs((value ?? 0) - 5) < 1e-7)
    }

    /// Verifies the importer keeps the kernel's angle unit and does not hide an
    /// auxiliary object that the file says is shown.
    @Test("angle unit and auxiliary visibility survive import")
    func importMetrics() throws {
        let xml = """
        <geogebra><kernel><angleUnit unit="radian"/></kernel>
        <construction title="Metrics">
        <element type="point" label="A">
        <show object="true" label="false"/>
        <auxiliary val="true"/>
        <coords x="1" y="1" z="1"/>
        </element>
        </construction></geogebra>
        """
        let result = try GeoGebraFile.read(Data(xml.utf8))
        #expect(result.document.settings.angleUnit == .radians)
        #expect(result.document.objects.first?.visible == true)
    }

    /// Verifies a point at infinity is skipped and reported instead of being placed
    /// at a meaningless finite coordinate.
    @Test("a point at infinity is skipped")
    func importPointAtInfinity() throws {
        let xml = """
        <geogebra><construction title="Infinity">
        <element type="point" label="P"><coords x="1" y="1" z="0"/></element>
        </construction></geogebra>
        """
        let result = try GeoGebraFile.read(Data(xml.utf8))
        #expect(result.document.objects.isEmpty)
        #expect(result.warnings.count == 1)
    }

    /// Verifies a tangent of two circles is built as a circle-to-circle tangent, not
    /// as a tangent from a point.
    @Test("a tangent of two circles uses the circle construction")
    func importTangentOfCircles() throws {
        let xml = """
        <geogebra><construction title="Tangent">
        <element type="point" label="A"><coords x="0" y="0" z="1"/></element>
        <element type="point" label="B"><coords x="2" y="0" z="1"/></element>
        <element type="point" label="C"><coords x="5" y="0" z="1"/></element>
        <element type="conic" label="c1"/>
        <element type="conic" label="c2"/>
        <element type="line" label="t"/>
        <command name="Circle"><input a0="A"/><input a1="B"/><output a0="c1"/></command>
        <command name="Circle"><input a0="C"/><input a1="B"/><output a0="c2"/></command>
        <command name="Tangent"><input a0="c1"/><input a1="c2"/><output a0="t"/></command>
        </construction></geogebra>
        """
        let result = try GeoGebraFile.read(Data(xml.utf8))
        let tangent = try #require(result.document.objects.first { $0.label == "t" })
        let first = try #require(result.document.objects.first { $0.label == "c1" })
        let second = try #require(result.document.objects.first { $0.label == "c2" })
        guard case .construction(.tangentCircleToCircle(let a, let b, _)) = tangent.kind else {
            Issue.record("the tangent did not import as a circle-to-circle construction")
            return
        }
        #expect(a == first.id)
        #expect(b == second.id)
    }

    /// Verifies a measurement whose input cannot be measured is rejected with one
    /// message, while the same command on a valid input still imports.
    @Test("a measurement checks the kind of its input")
    func importMeasurementValidation() throws {
        let invalid = """
        <geogebra><construction title="Bad slope">
        <element type="point" label="P"><coords x="0" y="0" z="1"/></element>
        <element type="numeric" label="m"/>
        <command name="Slope"><input a0="P"/><output a0="m"/></command>
        </construction></geogebra>
        """
        let invalidResult = try GeoGebraFile.read(Data(invalid.utf8))
        #expect(invalidResult.document.objects.count == 1)
        #expect(invalidResult.warnings.count == 1)

        let valid = """
        <geogebra><construction title="Good slope">
        <element type="point" label="A"><coords x="0" y="0" z="1"/></element>
        <element type="point" label="B"><coords x="1" y="2" z="1"/></element>
        <element type="line" label="f"/>
        <element type="numeric" label="m"/>
        <command name="Line"><input a0="A"/><input a1="B"/><output a0="f"/></command>
        <command name="Slope"><input a0="f"/><output a0="m"/></command>
        </construction></geogebra>
        """
        let validResult = try GeoGebraFile.read(Data(valid.utf8))
        let slope = try #require(validResult.document.objects.first { $0.label == "m" })
        guard case .measurement(let kind, let refs) = slope.kind else {
            Issue.record("the slope did not import as a measurement")
            return
        }
        #expect(kind == .slope)
        #expect(refs.count == 1)
    }

    /// Verifies the app's own JSON is not mistaken for a construction.
    @Test("JSON sketches are not treated as constructions")
    func jsonIsNotAConstruction() throws {
        let data = try JSONEncoder().encode(SketchDocument())
        #expect(!GeoGebraFile.looksLikeGeoGebra(data))
    }
}
