// Canvas settings and the versioned SketchDocument with its migration ladder.

import Foundation

enum DocumentError: LocalizedError, Equatable {
    /// A sketch written by a newer build. Refuse it instead of dropping keys
    /// this build does not understand and then overwriting them on save.
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return String(format: String(localized: "This sketch uses document revision %lld. This version of Geometry Studio reads revision %lld."),
                          version, SketchDocument.currentVersion)
        }
    }
}

/// The family of grid the canvas draws and snaps to.
enum GridType: String, Codable, CaseIterable, Identifiable {
    case orthogonal
    case orthogonalDense
    case triangular
    case polar
    case isometric

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .orthogonal:
            return String(localized: "Orthogonal")
        case .orthogonalDense:
            return String(localized: "Orthogonal (dense)")
        case .triangular:
            return String(localized: "Triangular")
        case .polar:
            return String(localized: "Polar")
        case .isometric:
            return String(localized: "Isometric")
        }
    }
}

struct CanvasSettings: Codable, Hashable {
    /// The angle increments the canvas can snap drawing directions to.
    static let angleSnapChoices: [Double] = [0, 5, 15, 30, 45, 90]

    var grid: Bool = true
    var gridType: GridType = .orthogonal
    var gridColor: RGBA = RGBA(hex: 0x1C1C1F)
    var gridBold: Bool = false
    var backgroundColor: RGBA = RGBA(1, 1, 1)
    /// The remembered Custom colour and Paper tint, kept when another preset
    /// takes over the canvas background.
    var customBackground: RGBA = RGBA(1, 1, 1)
    var paperBackground: RGBA = RGBA(0.97, 0.95, 0.90)
    var theme: CanvasTheme = .automatic
    var useMetalRenderer: Bool = false
    var axes: Bool = true
    var axesLabels: Bool = true
    var axesLabelStyle: AxisLabelStyle = AxisLabelStyle()
    var snap: Bool = false
    /// Clicking near an existing point reuses it instead of creating a second
    /// point, and the point wins over grid snapping.
    var snapToPoints: Bool = true
    /// Whether smart snapping may target intersections of paths.
    var snapToIntersections: Bool = true
    var showLabels: Bool = true
    /// Whether new points are named A, B, C… as they are created. Off by
    /// default, so a drawing stays unnamed until the user fills in a name.
    var autoNamePoints: Bool = false
    /// Whether the inspector shows a segment's editable length.
    var showLengths: Bool = true
    /// Guides that align a new point with existing points, midpoints,
    /// intersections, parallels and perpendiculars.
    var smartGuides: Bool = true
    /// How many recent samples each trace keeps.
    var traceLength: Int = 800
    /// Whether older trace samples fade out toward the tail.
    var traceFade: Bool = true
    /// Degrees between snapped drawing directions; zero turns angle snapping off.
    var angleSnap: Double = 0
    // New sketches start in centimetres by product decision. The original
    // defaulted to inches; the other observed defaults remain.
    var lengthUnit: LengthUnit = .cm
    var angleUnit: AngleUnit = .degrees
    var precision: Int = 2
    var scale: Double = SketchMetrics.pixelsPerCentimetre
    var center: Vec2 = Vec2(0, 0)

    /// Creates the settings a new sketch starts from: orthogonal grid, centimetres,
    /// hundredths of a unit and degrees.
    init() {}

    /// Builds settings from a saved sketch, reading every key with its default so an
    /// older or partial file still decodes. Scale is clamped to 12–420 points per unit,
    /// a non-finite centre falls back to the origin, and an unknown angle snap turns off.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        grid = try c.decodeIfPresent(Bool.self, forKey: .grid) ?? true
        gridType = try c.decodeIfPresent(GridType.self, forKey: .gridType) ?? .orthogonal
        gridColor = try c.decodeIfPresent(RGBA.self, forKey: .gridColor) ?? RGBA(hex: 0x1C1C1F)
        gridBold = try c.decodeIfPresent(Bool.self, forKey: .gridBold) ?? false
        backgroundColor = try c.decodeIfPresent(RGBA.self, forKey: .backgroundColor) ?? RGBA(1, 1, 1)
        customBackground = try c.decodeIfPresent(RGBA.self, forKey: .customBackground)
            ?? backgroundColor
        paperBackground = try c.decodeIfPresent(RGBA.self, forKey: .paperBackground)
            ?? backgroundColor
        theme = try c.decodeIfPresent(CanvasTheme.self, forKey: .theme) ?? .automatic
        useMetalRenderer = try c.decodeIfPresent(Bool.self, forKey: .useMetalRenderer) ?? false
        axes = try c.decodeIfPresent(Bool.self, forKey: .axes) ?? true
        axesLabels = try c.decodeIfPresent(Bool.self, forKey: .axesLabels) ?? true
        axesLabelStyle = try c.decodeIfPresent(AxisLabelStyle.self, forKey: .axesLabelStyle)
            ?? AxisLabelStyle()
        snap = try c.decodeIfPresent(Bool.self, forKey: .snap) ?? false
        snapToPoints = try c.decodeIfPresent(Bool.self, forKey: .snapToPoints) ?? true
        snapToIntersections = try c.decodeIfPresent(Bool.self, forKey: .snapToIntersections) ?? true
        showLabels = try c.decodeIfPresent(Bool.self, forKey: .showLabels) ?? true
        // Older sketches predate unnamed points, so they keep automatic lettering.
        autoNamePoints = try c.decodeIfPresent(Bool.self, forKey: .autoNamePoints) ?? true
        showLengths = try c.decodeIfPresent(Bool.self, forKey: .showLengths) ?? true
        smartGuides = try c.decodeIfPresent(Bool.self, forKey: .smartGuides) ?? true
        let storedTraceLength = try c.decodeIfPresent(Int.self, forKey: .traceLength) ?? 800
        traceLength = min(max(storedTraceLength, 100), 3000)
        traceFade = try c.decodeIfPresent(Bool.self, forKey: .traceFade) ?? true
        let storedAngleSnap = try c.decodeIfPresent(Double.self, forKey: .angleSnap) ?? 0
        angleSnap = CanvasSettings.angleSnapChoices.contains(storedAngleSnap) ? storedAngleSnap : 0
        lengthUnit = try c.decodeIfPresent(LengthUnit.self, forKey: .lengthUnit) ?? .cm
        angleUnit = try c.decodeIfPresent(AngleUnit.self, forKey: .angleUnit) ?? .degrees
        precision = try c.decodeIfPresent(Int.self, forKey: .precision) ?? 2
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? SketchMetrics.pixelsPerCentimetre
        if !scale.isFinite || scale <= 0 {
            scale = SketchMetrics.pixelsPerCentimetre
        } else {
            scale = min(max(scale, GridMetrics.minimumScale), GridMetrics.maximumScale)
        }
        center = try c.decodeIfPresent(Vec2.self, forKey: .center) ?? Vec2(0, 0)
        if !center.x.isFinite || !center.y.isFinite {
            center = Vec2(0, 0)
        }
        // Keep a saved pan inside the same Double-safe window the live model uses.
        let maximumOffset = GridMetrics.maximumPanPoints / max(scale, GridMetrics.minimumScale)
        center = Vec2(min(max(center.x, -maximumOffset), maximumOffset),
                      min(max(center.y, -maximumOffset), maximumOffset))
    }
}

/// A saved construction that can be replayed on new input points.
///
/// The template excludes the free points that become inputs; their ids are
/// replaced by placeholder ids in every template parent reference.
struct CustomTool: Codable, Hashable, Identifiable {
    /// What the user must select for one tool input.
    enum InputKind: String, Codable {
        case point
        case path
    }

    /// One parameter of the tool: a placeholder id and the expected selection.
    struct Input: Codable, Hashable {
        var id: UUID = UUID()
        var name: String
        var kind: InputKind = .point
    }

    var id: UUID = UUID()
    var name: String
    var inputs: [Input] = []
    /// Construction steps, in draw order, without the input points.
    var template: [SketchObject] = []
    /// Template object ids selected after the tool runs.
    var outputs: [UUID] = []
}

struct SketchDocument: Codable, Equatable {
    /// The stable marker written into every native document.
    static let formatIdentifier = "com.geometrystudio.gso"
    /// The on-disk schema revision. Older builds wrote no version key at all,
    /// which decodes as revision 0. Bump this when a migration is required.
    static let currentVersion = 1

    var format: String = SketchDocument.formatIdentifier
    var version: Int = SketchDocument.currentVersion
    var objects: [SketchObject] = []
    var settings: CanvasSettings = CanvasSettings()
    var marks: TransformMarks = TransformMarks()
    var title: String = String(localized: "Untitled Sketch")
    /// User tools saved with this sketch; older files decode as empty.
    var customTools: [CustomTool] = []

    /// Creates an empty sketch at `currentVersion`: default settings, no marks and the
    /// title "Untitled Sketch".
    init() {}

    /// Builds a sketch from saved JSON, reading each section with its default and then
    /// running the migration ladder. A revision newer than `currentVersion` throws rather
    /// than losing keys this build cannot preserve.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Refuse a file written by a newer build.
        let storedVersion = try c.decodeIfPresent(Int.self, forKey: .version) ?? 0
        guard storedVersion <= SketchDocument.currentVersion else {
            throw DocumentError.unsupportedVersion(storedVersion)
        }
        // Read every section, then bring the revision up to date.
        format = try c.decodeIfPresent(String.self, forKey: .format)
            ?? SketchDocument.formatIdentifier
        version = storedVersion
        objects = try c.decodeIfPresent([SketchObject].self, forKey: .objects) ?? []
        settings = try c.decodeIfPresent(CanvasSettings.self, forKey: .settings) ?? CanvasSettings()
        marks = try c.decodeIfPresent(TransformMarks.self, forKey: .marks) ?? TransformMarks()
        title = try c.decodeIfPresent(String.self, forKey: .title)
            ?? String(localized: "Untitled Sketch")
        customTools = try c.decodeIfPresent([CustomTool].self, forKey: .customTools) ?? []
        try migrateToCurrent()
    }

    /// Walks the revision ladder one step at a time until `version` reaches
    /// `currentVersion`. Revision 0 differs from 1 only by the version key; an unknown
    /// revision jumps straight to the current one.
    private mutating func migrateToCurrent() throws {
        while version < SketchDocument.currentVersion {
            switch version {
            case 0:
                version = 1
            default:
                version = SketchDocument.currentVersion
            }
        }
    }
}

struct SalvageResult {
    var document: SketchDocument
    var recovered: Int
    var total: Int
}

extension SketchDocument {
    /// Recovers whatever still decodes from a damaged sketch, or returns nil when nothing
    /// survives. Each object decodes on its own, so one bad object costs only itself;
    /// title, settings and marks are kept when they still parse.
    static func salvage(from data: Data) -> SalvageResult? {
        // Read the raw tree so a single bad object cannot fail the whole file.
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        // A salvage must not downgrade a newer file or accept another format.
        let storedVersion: Int
        if let raw = root["version"] {
            guard let value = raw as? Int else {
                return nil
            }
            storedVersion = value
        } else {
            storedVersion = 0
        }
        guard storedVersion <= SketchDocument.currentVersion else {
            return nil
        }
        if let format = root["format"] as? String,
           format != SketchDocument.formatIdentifier {
            return nil
        }
        let rawObjects = root["objects"] as? [Any] ?? []
        let decoder = JSONDecoder()
        var recovered: [SketchObject] = []
        // Decode each object on its own and keep the ones that parse.
        for raw in rawObjects {
            guard JSONSerialization.isValidJSONObject(raw),
                  let objectData = try? JSONSerialization.data(withJSONObject: raw),
                  let object = try? decoder.decode(SketchObject.self, from: objectData) else {
                continue
            }
            recovered.append(object)
        }
        guard !recovered.isEmpty else {
            return nil
        }

        // Rebuild a fresh document from the parts that survived.
        var document = SketchDocument()
        document.objects = recovered
        if let title = root["title"] as? String {
            document.title = title
        }
        if let rawSettings = root["settings"] as? [String: Any],
           let settingsData = try? JSONSerialization.data(withJSONObject: rawSettings),
           let settings = try? decoder.decode(CanvasSettings.self, from: settingsData) {
            document.settings = settings
        }
        if let rawMarks = root["marks"] as? [String: Any],
           let marksData = try? JSONSerialization.data(withJSONObject: rawMarks),
           let marks = try? decoder.decode(TransformMarks.self, from: marksData) {
            document.marks = marks
        }
        if let rawTools = root["customTools"] as? [Any],
           let toolsData = try? JSONSerialization.data(withJSONObject: rawTools),
           let tools = try? decoder.decode([CustomTool].self, from: toolsData) {
            document.customTools = tools
        }
        return SalvageResult(document: document, recovered: recovered.count,
                             total: rawObjects.count)
    }
}

// MARK: - Load-time repair

/// What a load-time repair found or changed, so the window can explain it once.
struct DocumentRepair: Equatable {
    var duplicateIDs = 0
    var danglingReferences = 0
    var repairedValues = 0
    var droppedToolOutputs = 0

    var isEmpty: Bool {
        duplicateIDs == 0
            && danglingReferences == 0
            && repairedValues == 0
            && droppedToolOutputs == 0
    }

    /// One plain-language sentence listing everything the check found.
    var summary: String {
        var parts: [String] = []
        if duplicateIDs == 1 {
            parts.append(String(localized: "1 duplicate object ID was replaced"))
        } else if duplicateIDs > 1 {
            parts.append(String(format: String(localized: "%lld duplicate object IDs were replaced"),
                                duplicateIDs))
        }
        if danglingReferences == 1 {
            parts.append(String(localized: "1 reference points at a missing object"))
        } else if danglingReferences > 1 {
            parts.append(String(format: String(localized: "%lld references point at missing objects"),
                                danglingReferences))
        }
        if repairedValues == 1 {
            parts.append(String(localized: "1 invalid value was reset"))
        } else if repairedValues > 1 {
            parts.append(String(format: String(localized: "%lld invalid values were reset"),
                                repairedValues))
        }
        if droppedToolOutputs == 1 {
            parts.append(String(localized: "1 stale custom-tool output was removed"))
        } else if droppedToolOutputs > 1 {
            parts.append(String(format: String(localized: "%lld stale custom-tool outputs were removed"),
                                droppedToolOutputs))
        }
        return String(format: String(localized: "Geometry Studio checked this sketch: %@."),
                      parts.joined(separator: "; "))
    }
}

extension SketchDocument {
    /// Repairs problems a hand-edited or partly damaged document can contain:
    /// duplicate IDs, non-finite numbers, stale marks and tool outputs. Dangling
    /// parent references are counted but kept, because deleting a user's object
    /// is worse than drawing nothing for it.
    mutating func repair() -> DocumentRepair {
        var report = DocumentRepair()

        // Replace duplicate IDs, keeping the first object that claimed each id.
        var seen: Set<UUID> = []
        for index in objects.indices {
            if !seen.insert(objects[index].id).inserted {
                objects[index].id = UUID()
                report.duplicateIDs += 1
            }
        }

        // Repair values and count references that still point nowhere.
        let ids = Set(objects.map(\.id))
        for index in objects.indices {
            report.danglingReferences += objects[index].kind.referencedIDs
                .filter { !ids.contains($0) }
                .count
            report.repairedValues += objects[index].repairValues()
        }

        // A mark that names a missing object would make the next transform fail.
        report.repairedValues += marks.repair(against: ids)

        // Tool outputs must name objects inside their own template.
        for index in customTools.indices {
            let templateIDs = Set(customTools[index].template.map(\.id))
            let before = customTools[index].outputs.count
            customTools[index].outputs.removeAll { !templateIDs.contains($0) }
            report.droppedToolOutputs += before - customTools[index].outputs.count
        }
        return report
    }
}

private extension SketchObject {
    /// Resets values the geometry cannot evaluate, returning how many changed.
    mutating func repairValues() -> Int {
        var fixes = 0

        // Positions and drag offsets must be finite.
        if let current = position,
           !current.x.isFinite || !current.y.isFinite {
            position = .zero
            fixes += 1
        }
        if !offset.x.isFinite || !offset.y.isFinite {
            offset = .zero
            fixes += 1
        }

        // Style values must stay inside the inspector's range.
        if !style.lineWidth.isFinite || style.lineWidth <= 0 {
            style.lineWidth = LineWeight.regular.width
            fixes += 1
        }
        if !style.pointSize.isFinite || style.pointSize <= 0 {
            style.pointSize = 5.5
            fixes += 1
        }
        if !style.fillOpacity.isFinite {
            style.fillOpacity = 0.12
            fixes += 1
        } else {
            let clamped = min(max(style.fillOpacity, 0), 1)
            if clamped != style.fillOpacity {
                style.fillOpacity = clamped
                fixes += 1
            }
        }
        if style.tickCount < 0 || style.tickCount > 3 {
            style.tickCount = min(max(style.tickCount, 0), 3)
            fixes += 1
        }

        // Kind-specific numbers.
        switch kind {
        case .freePoint, .midpoint, .segment, .ray, .line, .perpendicular,
             .parallel, .angleBisector, .circle, .arcOnCircle, .arcThroughPoints,
             .polygon, .angle, .measurement, .calculation, .caption, .functionPlot,
             .locus, .vector, .table:
            break

        case .pointOnPath(let path, let param):
            if !param.isFinite {
                kind = .pointOnPath(path: path, param: 0)
                fixes += 1
            }

        case .intersection(let a, let b, let index):
            if index < 0 {
                kind = .intersection(a: a, b: b, index: 0)
                fixes += 1
            }

        case .circleRadius(let center, let radius):
            if !radius.isFinite || radius <= 0 {
                kind = .circleRadius(center: center, radius: 0.01)
                fixes += 1
            }

        case .parameter(let value, let minimum, let maximum):
            var newValue = value
            var low = minimum
            var high = maximum
            if !newValue.isFinite {
                newValue = 0
                fixes += 1
            }
            if !low.isFinite {
                low = 0
                fixes += 1
            }
            if !high.isFinite {
                high = 1
                fixes += 1
            }
            if low > high {
                swap(&low, &high)
                fixes += 1
            }
            let clamped = min(max(newValue, low), high)
            if clamped != newValue {
                newValue = clamped
                fixes += 1
            }
            if newValue != value || low != minimum || high != maximum {
                kind = .parameter(value: newValue, minimum: low, maximum: high)
            }

        case .transformed(let source, let storedSpec):
            var spec = storedSpec
            var changed = false
            if !spec.angle.isFinite {
                spec.angle = 90
                fixes += 1
                changed = true
            }
            if !spec.factor.isFinite {
                spec.factor = 2
                fixes += 1
                changed = true
            }
            if !spec.dx.isFinite {
                spec.dx = 1
                fixes += 1
                changed = true
            }
            if !spec.dy.isFinite {
                spec.dy = 0
                fixes += 1
                changed = true
            }
            if changed {
                kind = .transformed(source: source, spec: spec)
            }

        case .construction(let construction):
            switch construction {
            case .perpendicularBisector, .radicalAxis:
                break
            case .tangentPointToCircle(let point, let circle, let index):
                if index < 0 {
                    kind = .construction(.tangentPointToCircle(point: point,
                                                               circle: circle,
                                                               index: 0))
                    fixes += 1
                }
            case .tangentCircleToCircle(let a, let b, let index):
                if index < 0 {
                    kind = .construction(.tangentCircleToCircle(a: a, b: b, index: 0))
                    fixes += 1
                }
            }

        case .coordinateSystem(let kindValue, let origin, let step, let unit):
            if !step.isFinite || step <= 0 {
                kind = .coordinateSystem(kind: kindValue, origin: origin, step: 1, unit: unit)
                fixes += 1
            }

        case .graph(let feature):
            switch feature {
            case .derivative:
                break
            case .integral(let expression, let from, let to):
                let newFrom = from.isFinite ? from : 0
                let newTo = to.isFinite ? to : 0
                if newFrom != from || newTo != to {
                    kind = .graph(.integral(expression, from: newFrom, to: newTo))
                    fixes += 1
                }
            case .tangent(let expression, let x):
                if !x.isFinite {
                    kind = .graph(.tangent(expression, x: 0))
                    fixes += 1
                }
            case .table(let expression, let from, let to, let step):
                let newFrom = from.isFinite ? from : 0
                let newTo = to.isFinite ? to : 0
                let newStep = (step.isFinite && step != 0) ? step : 1
                if newFrom != from || newTo != to || newStep != step {
                    kind = .graph(.table(expression, from: newFrom, to: newTo, step: newStep))
                    fixes += 1
                }
            }
        }
        return fixes
    }
}

// MARK: - Starter sample

/// The one built-in sample offered by the welcome sheet. It is deliberately
/// not a browsable gallery; a new sketch still starts blank by default.
enum SketchTemplate {
    case triangle

    /// Builds the starter sketch: the sample's objects on the given canvas settings,
    /// titled "Triangle Sketch".
    func document(settings: CanvasSettings) -> SketchDocument {
        var document = SketchDocument()
        document.settings = settings
        document.title = String(localized: "Triangle Sketch")
        document.objects = SketchTemplate.triangleObjects()
        return document
    }

    /// Builds the triangle sample: three labelled points, the filled polygon, its sides,
    /// three midpoints with the dashed midsegment, and a caption. Objects carry ascending
    /// `order` values so drawing and labels stay stable.
    private static func triangleObjects() -> [SketchObject] {
        /// Builds a labelled free point at a world position, coloured with the point default.
        func point(_ label: String, _ x: Double, _ y: Double, _ order: Int) -> SketchObject {
            var object = SketchObject(kind: .freePoint)
            object.label = label
            object.position = Vec2(x, y)
            object.order = order
            object.style.color = AppPreferences.appearance().color(for: .point)
            return object
        }
        /// Builds a segment between two objects, coloured with the line default.
        func segment(_ a: SketchObject, _ b: SketchObject, _ order: Int) -> SketchObject {
            var object = SketchObject(kind: .segment(a: a.id, b: b.id))
            object.order = order
            object.style.color = AppPreferences.appearance().color(for: .line)
            return object
        }
        /// Builds a labelled midpoint of two objects, coloured with the point default.
        func midpoint(_ a: SketchObject, _ b: SketchObject, _ label: String, _ order: Int) -> SketchObject {
            var object = SketchObject(kind: .midpoint(a: a.id, b: b.id))
            object.label = label
            object.order = order
            object.style.color = AppPreferences.appearance().color(for: .point)
            return object
        }

        // Place the three vertices and the polygon they enclose.
        let a = point("A", -5, -3, 1)
        let b = point("B", 5, -3, 2)
        let c = point("C", 1, 4, 3)
        var polygon = SketchObject(kind: .polygon(vertices: [a.id, b.id, c.id]))
        polygon.order = 4
        polygon.style.color = .accent
        polygon.style.fillOpacity = 0.07
        let ab = segment(a, b, 5)
        let bc = segment(b, c, 6)
        let ca = segment(c, a, 7)
        // Add the midpoints and the dashed midsegment that follows them.
        let d = midpoint(a, b, "D", 8)
        let e = midpoint(b, c, "E", 9)
        let f = midpoint(c, a, "F", 10)
        var de = segment(d, e, 11)
        de.style.dash = .dashed
        de.style.color = .secondaryInk
        // Close the sample with a caption explaining what to drag.
        let captionText = String(localized: "Drag A, B or C — the midsegment follows.")
        let caption = SketchObject(kind: .caption(captionText))
        var note = caption
        note.position = Vec2(-9, 7)
        note.order = 12
        note.style.color = .secondaryInk
        return [a, b, c, polygon, ab, bc, ca, d, e, f, de, note]
    }
}

/// A one-shot carrier for the starter sample chosen in the welcome sheet.
/// `DocumentGroup` builds the new document synchronously after the sheet calls
/// `newDocument`, so the choice only has to survive that call. Both the sheet
/// and the document builder run on the main actor, which is why this state is
/// isolated there rather than shared unsafely.
@MainActor
enum TemplateLibrary {
    static var pending: SketchTemplate?
}

extension CanvasSettings {
    /// Builds the colour tokens the canvas draws with: ink chosen from the background
    /// luminance, warm tints for the paper theme, and a grid colour swapped for a neutral
    /// when it would vanish against the background.
    func palette(systemDark: Bool = false) -> CanvasPalette {
        // Resolve the theme and the background that wins.
        let base = theme.resolved(systemDark: systemDark)
        let paper = theme == .automatic ? base.background : backgroundColor
        let dark = paper.luminance < 0.45
        let warm = base == .paper
        // Pick ink tokens that read on that background.
        let ink = dark ? RGBA(0.92, 0.93, 0.95)
            : (warm ? RGBA(0.24, 0.20, 0.15) : RGBA.ink)
        let secondary = dark ? RGBA(0.68, 0.70, 0.76)
            : (warm ? RGBA(0.42, 0.36, 0.28) : RGBA.secondaryInk)
        // Keep the grid visible at both ends of the luminance range.
        var effectiveGrid = gridColor
        if dark, gridColor.luminance < 0.45 {
            effectiveGrid = RGBA(0.82, 0.84, 0.88, gridColor.a)
        } else if !dark, gridColor.luminance > 0.82 {
            effectiveGrid = RGBA(0.35, 0.36, 0.40, gridColor.a)
        }
        // Assemble the palette from the chosen tokens.
        return CanvasPalette(
            isDark: dark,
            background: paper,
            ink: ink,
            secondaryInk: secondary,
            halo: dark ? RGBA(0.10, 0.11, 0.14, 0.9) : RGBA(1, 1, 1, 0.9),
            card: dark ? RGBA(0.14, 0.15, 0.18, 0.94) : RGBA(1, 1, 1, 0.92),
            cardBorder: RGBA(ink.r, ink.g, ink.b, 0.14),
            axisLabel: dark ? RGBA(0.80, 0.82, 0.86, 0.85) : secondary,
            grid: effectiveGrid
        )
    }

    /// Returns the background the canvas paints: the stored colour, or the resolved theme
    /// background when the theme is automatic.
    func displayBackground(systemDark: Bool = false) -> RGBA {
        theme == .automatic ? theme.resolved(systemDark: systemDark).background : backgroundColor
    }

    /// The white-page token set used by print and export. It keeps the
    /// document's grid colour unless that colour would vanish on paper.
    var paperPalette: CanvasPalette {
        var result = palette()
        result.isDark = false
        result.background = RGBA(1, 1, 1)
        result.ink = .ink
        result.secondaryInk = .secondaryInk
        result.halo = RGBA(1, 1, 1, 0.9)
        result.card = RGBA(1, 1, 1, 0.92)
        result.cardBorder = RGBA(0.12, 0.13, 0.16, 0.14)
        result.axisLabel = .secondaryInk
        result.grid = gridColor.luminance > 0.82
            ? RGBA(0.35, 0.36, 0.40, gridColor.a)
            : gridColor
        return result
    }
}
