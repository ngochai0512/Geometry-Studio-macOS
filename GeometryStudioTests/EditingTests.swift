// Tests for editing commands and measurement text.

import Foundation
import Testing
@testable import GeometryStudio

@MainActor
@Suite("Editing and measurement")
struct EditingTests {
    /// Adds a free point at the given world position and returns its id, silent so no undo
    /// checkpoint is recorded.
    private func point(_ model: SketchModel, _ x: Double, _ y: Double) -> UUID {
        model.add(kind: .freePoint, position: Vec2(x, y), silent: true)
    }

    /// Returns the first measurement object in the model, or nil when there is none.
    private func measurement(_ model: SketchModel) -> SketchObject? {
        model.objects.first { object in
            if case .measurement = object.kind {
                return true
            }
            return false
        }
    }

    /// Verifies a point near a segment midpoint snaps to it and reports a midpoint guide.
    @Test("smart guides snap to a segment midpoint")
    func smartGuideMidpoint() {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 4, 0)
        model.add(kind: .segment(a: a, b: b), silent: true)

        let result = model.smartSnappedPoint(Vec2(2.03, 0.02), tolerance: 0.1)

        #expect(result.point.distance(to: Vec2(2, 0)) < 1e-9)
        #expect(result.guides.contains { $0.kind == .midpoint })
    }

    /// Verifies 15° angle snapping turns the direction about the anchor and keeps its length.
    @Test("angle snapping rounds the drawing direction around the anchor")
    func angleSnap() {
        var settings = CanvasSettings()
        settings.angleSnap = 15
        settings.smartGuides = false
        let model = SketchModel()
        model.settings = settings

        let snapped = model.angleSnappedPoint(Vec2(10, 6), anchor: .zero)

        #expect(abs(snapped.angle - .pi / 6) < 1e-9)
        #expect(abs(snapped.length - hypot(10, 6)) < 1e-9)
    }

    /// Verifies duplicating a point produces one copy with a fresh, non-empty label.
    @Test("duplicating a named point gives it a fresh label")
    func duplicatePointLabel() {
        let model = SketchModel()
        let a = model.add(kind: .freePoint, label: "A",
                          position: Vec2(0, 0), silent: true)
        model.selection = [a]

        let copies = model.duplicateSelection()
        guard let copy = copies.first.flatMap({ model.objectByID($0) }) else {
            Issue.record("expected a duplicated point")
            return
        }
        #expect(copies.count == 1)
        #expect(!copy.label.isEmpty)
        #expect(copy.label != "A")
    }

    /// Verifies duplicating a segment also copies its endpoints and rewires the copy to them.
    @Test("duplicating a segment rewires it to copied endpoints")
    func duplicateSegmentWiring() {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 3, 0)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        model.selection = [segment]

        let copies = model.duplicateSelection()
        #expect(copies.count == 3)

        var copiedSegment: SketchObject?
        // The copied segment must point only at the new endpoints, never the originals.
        for id in copies {
            guard let object = model.objectByID(id),
                  case .segment(let first, let second) = object.kind else {
                continue
            }
            copiedSegment = object
            #expect(first != a && first != b)
            #expect(second != a && second != b)
            #expect(copies.contains(first))
            #expect(copies.contains(second))
        }
        #expect(copiedSegment != nil)
    }

    /// Verifies a locked object refuses a new label and stays locked.
    @Test("a locked object keeps its label")
    func lockedLabelCannotChange() {
        let model = SketchModel()
        let a = model.add(kind: .freePoint, label: "A",
                          position: Vec2(0, 0), silent: true)
        model.selection = [a]
        model.toggleLockSelection()

        model.setLabelText(a, "Z")

        #expect(model.objectByID(a)?.label == "A")
        #expect(model.objectByID(a)?.isLocked == true)
    }

    /// Verifies new points are unnamed by default and that naming one later turns
    /// its label on.
    @Test("a new point stays unnamed until it is named")
    func unnamedPointGetsNamedLater() {
        let model = SketchModel()
        let a = point(model, 1, 2)

        #expect(model.objectByID(a)?.label.isEmpty == true)
        #expect(model.objectByID(a)?.showLabel == true)

        model.setLabelText(a, "C")

        #expect(model.objectByID(a)?.label == "C")
        #expect(model.objectByID(a)?.showLabel == true)
    }

    /// Verifies the automatic lettering preference names new points again.
    @Test("automatic naming gives a new point the next letter")
    func automaticNaming() {
        let model = SketchModel()
        model.settings.autoNamePoints = true
        let a = point(model, 0, 0)

        #expect(model.objectByID(a)?.label == "A")
    }

    /// Verifies derived points follow the same naming policy as free points.
    @Test("a constructed midpoint is unnamed when naming is off")
    func unnamedMidpoint() {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 4, 2)
        let midpoint = model.add(kind: .midpoint(a: a, b: b), silent: true)

        #expect(model.objectByID(midpoint)?.label.isEmpty == true)
    }

    /// Verifies a caption's `{{name}}` token follows the measurement it names.
    @Test("hot text embeds a live measurement value")
    func hotTextFollowsMeasurement() throws {
        let model = SketchModel()
        model.settings.autoNamePoints = true
        let a = model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        let b = model.add(kind: .freePoint, position: Vec2(3, 4), silent: true)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        model.add(kind: .measurement(.length, refs: [segment]), silent: true)

        var evaluator = model.evaluator()
        let name = try #require(evaluator.hotTextNames().first)
        #expect(name.hasPrefix("m AB #"))
        let caption = model.add(kind: .caption("Side AB is {{\(name)}}."),
                                position: .zero, silent: true)

        evaluator = model.evaluator()
        let before = try #require(evaluator.evaluate(caption).text)
        #expect(before.contains("5.00 cm"))

        model.dragPoint(b, to: Vec2(6, 8))
        evaluator = model.evaluator()
        let after = try #require(evaluator.evaluate(caption).text)
        #expect(after.contains("10.00 cm"))
        #expect(!after.contains("5.00 cm"))
    }

    /// Verifies an unknown hot-text token stays as typed and names come from cards.
    @Test("an unknown hot text token stays as typed")
    func hotTextUnknownToken() throws {
        let model = SketchModel()
        let caption = model.add(kind: .caption("Keep {{nope}}"),
                                position: .zero, silent: true)
        var evaluator = model.evaluator()

        #expect(evaluator.evaluate(caption).text == "Keep {{nope}}")
        #expect(evaluator.hotTextNames().isEmpty)
    }

    /// Verifies a two-part coordinate reading embeds both components rather than
    /// splitting at its second equals sign.
    @Test("hot text keeps both parts of a coordinate distance")
    func hotTextCoordinateDistance() throws {
        let model = SketchModel()
        model.settings.autoNamePoints = true
        let a = model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        let b = model.add(kind: .freePoint, position: Vec2(3, 4), silent: true)
        model.add(kind: .measurement(.coordinateDistance, refs: [a, b]), silent: true)

        var evaluator = model.evaluator()
        let name = try #require(evaluator.hotTextNames().first)
        let caption = model.add(kind: .caption("Δ = {{\(name)}}"),
                                position: .zero, silent: true)

        evaluator = model.evaluator()
        let text = try #require(evaluator.evaluate(caption).text)
        #expect(!name.contains(","))
        #expect(text.contains(", Δy = "))
    }

    /// Verifies a trace trims itself to the sketch's configured length.
    @Test("a trace keeps only its configured sample count")
    func traceLengthLimit() throws {
        let model = SketchModel()
        model.settings.traceLength = 40
        let point = model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        model.tracedIDs.insert(point)
        let index = try #require(model.index(of: point))

        for step in 0..<120 {
            model.objects[index].position = Vec2(Double(step) * 0.5, 0)
            model.recordTraceSamples()
        }

        #expect(model.tracePaths[point]?.count == 40)
    }

    /// Verifies a selected triangle exposes three handles, and a 2× scale doubles each handle's
    /// distance from the selection centre.
    @Test("a selected polygon exposes its free vertices as transform handles")
    func polygonTransformHandles() {
        // Build and select a triangle whose vertices are free points.
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 2, 0)
        let c = point(model, 0, 2)
        let polygon = model.add(kind: .polygon(vertices: [a, b, c]), silent: true)
        model.selection = [polygon]

        #expect(model.canTransformSelection)
        guard let bounds = model.movableSelectionBounds() else {
            Issue.record("expected selection bounds")
            return
        }
        let base = model.movableSelectionPositions()
        #expect(base.count == 3)

        // Scale the handles about the selection centre and check the radius doubled.
        model.applyMovableSelection(base, around: bounds.center, scale: 2, rotation: 0)

        guard let before = base[a], let after = model.objectByID(a)?.position else {
            Issue.record("expected point A to move")
            return
        }
        #expect(abs((after - bounds.center).length
                    - (before - bounds.center).length * 2) < 1e-9)
    }

    /// Verifies a coordinates measurement follows the selected system's step and unit, so the
    /// (3, 4) point reads about (1.18,1.57) and returns 3 cm.
    @Test("coordinates honor a selected coordinate system")
    func coordinateSystemMeasurement() {
        // Add an origin, a point, and a cartesian system stepped in inches.
        let model = SketchModel()
        let origin = point(model, 0, 0)
        let p = point(model, 3, 4)
        let system = model.add(kind: .coordinateSystem(kind: .cartesian,
                                                       origin: origin,
                                                       step: 2.54,
                                                       unit: .inches),
                               silent: true)
        model.selection = [p, system]

        model.measure(.coordinates)

        // Read the measurement back through the evaluator.
        guard let measurement = measurement(model) else {
            Issue.record("expected a coordinates measurement")
            return
        }
        var evaluator = model.evaluator()
        let result = evaluator.evaluate(measurement.id)
        #expect(result.text?.contains("(1.18,1.57)") == true)
        #expect(result.text?.contains(" in") == false)
        #expect(abs((result.value ?? 0) - 3) < 1e-9)
    }

    /// Verifies finding roots selects a point on the plot whose y is zero and stays tied to it.
    @Test("function roots are tied to the function plot")
    func functionRootsTrackPlot() {
        let model = SketchModel()
        let plot = model.add(kind: .functionPlot("x"), silent: true)
        model.selection = [plot]

        model.findFunctionRoots()

        guard let rootID = model.selection.first,
              let root = model.objectByID(rootID),
              case .pointOnPath(let path, _) = root.kind else {
            Issue.record("expected a root point on the plot")
            return
        }
        #expect(path == plot)
        var evaluator = model.evaluator()
        guard let position = evaluator.evaluate(rootID).point else {
            Issue.record("expected the root to evaluate")
            return
        }
        #expect(abs(position.y) < 1e-6)
    }

    /// Verifies a constructed point on a plot lands under the cursor and evaluates on the curve.
    @Test("point on object follows a function plot")
    func pointOnFunctionPlot() {
        let model = SketchModel()
        let plot = model.add(kind: .functionPlot("x^2"), silent: true)
        model.selection = [plot]
        model.hoverWorld = Vec2(2, 0)

        model.constructPointOnPath()

        guard let pointID = model.selection.first else {
            Issue.record("expected a point on the function")
            return
        }
        var evaluator = model.evaluator()
        guard let position = evaluator.evaluate(pointID).point else {
            Issue.record("expected the point to evaluate")
            return
        }
        #expect(abs(position.x - 2) < 1e-9)
        #expect(abs(position.y - 4) < 1e-9)
    }

    /// Verifies selection totals count a shared polygon edge once: perimeter 12 and area 6 for the
    /// 3-4-5 triangle with its three segments.
    @Test("selection totals do not count polygon edges twice")
    func selectionTotals() {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 4, 0)
        let c = point(model, 0, 3)
        let polygon = model.add(kind: .polygon(vertices: [a, b, c]), silent: true)
        let ab = model.add(kind: .segment(a: a, b: b), silent: true)
        let bc = model.add(kind: .segment(a: b, b: c), silent: true)
        let ca = model.add(kind: .segment(a: c, b: a), silent: true)
        model.selection = [polygon, ab, bc, ca]

        guard let metrics = model.selectionMetrics() else {
            Issue.record("expected selection metrics")
            return
        }
        #expect(abs(metrics.perimeter - 12) < 1e-9)
        #expect(abs(metrics.area - 6) < 1e-9)
    }

    /// Verifies moving a segment translates both endpoints, and that the evaluated path follows.
    @Test("moving a segment translates both endpoints")
    func moveSegment() {
        // Hold the movable endpoints, then shift them by (1, 2).
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 3, 0)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        let base = model.movablePositions(for: segment)

        #expect(base.count == 2)
        model.translateMovablePoints(base, by: Vec2(1, 2))

        guard let first = model.objectByID(a)?.position,
              let second = model.objectByID(b)?.position else {
            Issue.record("expected both endpoints")
            return
        }
        #expect(first.distance(to: Vec2(1, 2)) < 1e-9)
        #expect(second.distance(to: Vec2(4, 2)) < 1e-9)

        // The stored endpoints moved, so the evaluated path must move with them.
        var evaluator = model.evaluator()
        guard case .segment(let pa, let pb)? = evaluator.evaluate(segment).path else {
            Issue.record("expected the segment to follow")
            return
        }
        #expect(pa.distance(to: Vec2(1, 2)) < 1e-9)
        #expect(pb.distance(to: Vec2(4, 2)) < 1e-9)
    }

    /// Verifies a locked segment offers no movable positions and cannot move.
    @Test("a locked object exposes no move positions")
    func lockedObjectDoesNotMove() {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 3, 0)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        model.selection = [segment]
        model.toggleLockSelection()

        #expect(!model.canMoveObject(segment))
        #expect(model.movablePositions(for: segment).isEmpty)
    }

    /// Verifies each object kind classifies into one appearance family, with lines and regions
    /// recoloured and points keeping their default colour.
    @Test("appearance defaults classify object families")
    func appearanceFamilies() {
        var appearance = AppearancePreferences()
        appearance.setColor(.orange, for: .line)
        appearance.setColor(.violet, for: .region)

        // Every kind must classify into exactly one family, with line and region recoloured.
        #expect(AppearanceFamily.family(for: .freePoint) == .point)
        #expect(AppearanceFamily.family(for: .segment(a: UUID(), b: UUID())) == .line)
        #expect(AppearanceFamily.family(for: .circle(center: UUID(), through: UUID())) == .circle)
        #expect(AppearanceFamily.family(for: .polygon(vertices: [])) == .region)
        #expect(AppearanceFamily.family(for: .measurement(.length, refs: [])) == .measure)
        #expect(appearance.color(for: .line) == .orange)
        #expect(appearance.color(for: .region) == .violet)
        #expect(appearance.color(for: .point) == .accent)
        #expect(!RGBA.gridPalette.contains { $0.0.hasPrefix("#") })
    }

    /// Verifies every family starts with its own default colour, and that a legacy
    /// preferences value with black families adopts the family palette while a
    /// chosen colour is kept.
    @Test("default colours distinguish families and legacy black adopts them")
    func defaultColorsAndLegacyMigration() {
        let defaults = AppearancePreferences()
        #expect(defaults.pointColor == .accent)
        #expect(defaults.lineColor == .ink)
        #expect(defaults.circleColor == .violet)
        #expect(defaults.regionColor == .teal)
        #expect(defaults.measureColor == .rose)
        let familyColors: Set<RGBA> = [defaults.pointColor, defaults.lineColor,
                                       defaults.circleColor, defaults.regionColor,
                                       defaults.measureColor]
        #expect(familyColors.count == 5)

        var legacy = AppearancePreferences()
        legacy.pointColor = .black
        legacy.lineColor = .black
        legacy.circleColor = .orange
        legacy.regionColor = .black
        legacy.measureColor = .black
        let migrated = legacy.replacingLegacyBlackDefaults()
        #expect(migrated.pointColor == .accent)
        #expect(migrated.lineColor == .ink)
        #expect(migrated.circleColor == .orange)
        #expect(migrated.regionColor == .teal)
        #expect(migrated.measureColor == .rose)
    }

    /// Verifies the dark canvas lifts the default family colours and dark user colours
    /// to readable contrast against the canvas and its cards while keeping their hue,
    /// and that a light canvas leaves colours that already read well alone.
    @Test("dark canvas keeps object colours readable")
    func darkCanvasColorContrast() {
        let dark = CanvasSettings().palette(systemDark: true)
        #expect(dark.isDark)
        let defaults = AppearancePreferences()
        for family in AppearanceFamily.allCases {
            let drawn = dark.resolve(defaults.color(for: family))
            #expect(drawn.contrastRatio(against: dark.background) >= CanvasPalette.minimumContrast)
            #expect(drawn.contrastRatio(against: dark.card) >= CanvasPalette.minimumContrast)
        }
        // Neutral near-black becomes the ink token; a dark saturated colour is brightened
        // rather than stripped to white.
        #expect(dark.resolve(.black) == dark.ink)
        let navy = RGBA(0.05, 0.10, 0.45)
        let liftedNavy = dark.resolve(navy)
        #expect(liftedNavy.contrastRatio(against: dark.card) >= CanvasPalette.minimumContrast)
        #expect(liftedNavy.b > liftedNavy.r)
        #expect(dark.resolve(.secondaryInk).contrastRatio(against: dark.card)
            >= CanvasPalette.minimumContrast)

        let light = CanvasSettings().palette(systemDark: false)
        #expect(!light.isDark)
        #expect(light.resolve(.rose) == .rose)
        #expect(light.resolve(.ink) == .ink)
        #expect(light.resolve(RGBA(1, 1, 1)) == light.ink)
    }

    /// Verifies the light canvas darkens the default family colours and any pale
    /// user colour until they clear the contrast target, without changing hues that
    /// already read well on white.
    @Test("light canvas keeps object colours readable")
    func lightCanvasColorContrast() {
        let light = CanvasSettings().palette(systemDark: false)
        #expect(!light.isDark)
        let defaults = AppearancePreferences()
        for family in AppearanceFamily.allCases {
            let drawn = light.resolve(defaults.color(for: family))
            #expect(drawn.contrastRatio(against: light.background) >= CanvasPalette.minimumContrast)
            #expect(drawn.contrastRatio(against: light.card) >= CanvasPalette.minimumContrast)
        }
        // Orange is too pale on white, so it darkens but stays orange; a colour that
        // already reads well stays untouched.
        let orange = light.resolve(.orange)
        #expect(orange.contrastRatio(against: light.background) >= CanvasPalette.minimumContrast)
        #expect(orange.r > orange.g && orange.g > orange.b)
        #expect(orange != RGBA.orange)
        #expect(light.resolve(.rose) == .rose)
    }

    /// Verifies undo history walks back to an empty sketch and forward again across two
    /// checkpoints.
    @Test("undo history travels back and forward")
    func historyTravel() {
        // Record two checkpoints with one point added after each.
        let model = SketchModel()
        let manager = UndoManager()
        model.undoManager = manager

        model.checkpoint("Add A")
        model.add(kind: .freePoint, position: Vec2(0, 0), silent: true)
        model.checkpoint("Add B")
        model.add(kind: .freePoint, position: Vec2(1, 0), silent: true)

        #expect(model.undoHistory.count == 2)
        #expect(model.undoHistoryIndex == 2)

        // Walk back to the start, then forward to the end.
        model.travelHistory(to: 0)
        #expect(model.objects.isEmpty)
        #expect(model.undoHistoryIndex == 0)

        model.travelHistory(to: 2)
        #expect(model.objects.count == 2)
        #expect(model.undoHistoryIndex == 2)
    }

    /// Verifies a saved midpoint tool rebuilds itself on new points and selects
    /// the replayed output.
    @Test("a custom tool replays a construction on new points")
    func customToolReplays() throws {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 2, 0)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        let midpoint = model.add(kind: .midpoint(a: a, b: b), silent: true)
        model.selection = [a, b, segment, midpoint]

        #expect(model.canCreateCustomTool)
        #expect(model.createCustomTool(named: "Midpoint"))
        let tool = try #require(model.customTools.first)
        #expect(tool.inputs.count == 2)
        #expect(tool.outputs.contains(midpoint))

        // Replay on two new points; the midpoint must follow them.
        let c = point(model, 5, 0)
        let d = point(model, 5, 4)
        model.selection = [c, d]
        #expect(model.canApplyCustomTool(tool))
        #expect(model.applyCustomTool(tool.id))

        let replay = try #require(model.objects.first { object in
            if case .midpoint(let p, let q) = object.kind {
                return p == c && q == d
            }
            return false
        })
        let position = try #require(model.evaluated(replay.id).point)
        #expect(position.distance(to: Vec2(5, 2)) < 1e-9)
        #expect(model.selection.contains(replay.id))
    }

    /// Verifies the tool captures the selected step's parents automatically, and
    /// still needs both a free input and a construction step.
    @Test("a custom tool captures its construction")
    func customToolCapturesParents() throws {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 2, 0)
        let midpoint = model.add(kind: .midpoint(a: a, b: b), silent: true)
        model.selection = [midpoint]
        #expect(model.canCreateCustomTool)
        #expect(model.createCustomTool(named: "Half"))
        let tool = try #require(model.customTools.first)
        #expect(tool.inputs.count == 2)
        #expect(tool.outputs == [midpoint])

        // Points alone have no construction step.
        let bare = SketchModel()
        let c = point(bare, 0, 0)
        let d = point(bare, 1, 0)
        bare.selection = [c, d]
        #expect(!bare.canCreateCustomTool)
        #expect(!bare.createCustomTool(named: "Empty"))
        #expect(bare.customTools.isEmpty)
    }

    /// Verifies tools persist with the sketch and older files decode with none.
    @Test("custom tools round-trip with the document")
    func customToolsRoundTrip() throws {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 2, 2)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        model.selection = [a, b, segment]
        #expect(model.createCustomTool(named: "Segment"))

        let data = try JSONEncoder().encode(model.document)
        let decoded = try JSONDecoder().decode(SketchDocument.self, from: data)
        #expect(decoded.customTools == model.document.customTools)

        // A file written before tools existed has no key; it decodes as empty.
        let legacy = try JSONSerialization.data(withJSONObject: [
            "version": SketchDocument.currentVersion,
            "title": "Legacy",
            "objects": []
        ])
        let old = try JSONDecoder().decode(SketchDocument.self, from: legacy)
        #expect(old.customTools.isEmpty)
    }

    /// Verifies the table command takes an explicitly selected driver and
    /// measurement, adds one table, and selects it.
    @Test("the table command uses the selected driver and measurement")
    func measurementTableCommand() throws {
        let model = SketchModel()
        let a = point(model, 0, 0)
        let b = point(model, 10, 0)
        let segment = model.add(kind: .segment(a: a, b: b), silent: true)
        let driver = model.add(kind: .pointOnPath(path: segment, param: 0.5), silent: true)
        let distance = model.add(kind: .measurement(.distance, refs: [driver, a]),
                                 silent: true)

        model.selection = [driver, distance]
        #expect(model.canAddMeasurementTable)
        model.addMeasurementTable()

        let table = try #require(model.selectedObjects.first)
        guard case .table(let tableDriver, let measures) = table.kind else {
            Issue.record("expected a measurement table")
            return
        }
        #expect(tableDriver == driver)
        #expect(measures == [distance])
        #expect(model.objects.count == 6)
    }
}
