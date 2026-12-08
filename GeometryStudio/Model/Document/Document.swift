// Canvas settings and the versioned SketchDocument with its migration ladder.

import Foundation

enum DocumentError: LocalizedError, Equatable {
    /// A sketch written by a newer build. Refuse it instead of dropping keys
    /// this build does not understand and then overwriting them on save.
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return "This sketch uses document revision \(version). This version of Geometry Studio reads revision \(SketchDocument.currentVersion)."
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
            return "Orthogonal"
        case .orthogonalDense:
            return "Orthogonal (dense)"
        case .triangular:
            return "Triangular"
        case .polar:
            return "Polar"
        case .isometric:
            return "Isometric"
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
    /// The on-disk schema revision. Older builds wrote no version key at all,
    /// which decodes as revision 0. Bump this when a migration is required.
    static let currentVersion = 1

    var version: Int = SketchDocument.currentVersion
    var objects: [SketchObject] = []
    var settings: CanvasSettings = CanvasSettings()
    var marks: TransformMarks = TransformMarks()
    var title: String = "Untitled Sketch"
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
        version = storedVersion
        objects = try c.decodeIfPresent([SketchObject].self, forKey: .objects) ?? []
        settings = try c.decodeIfPresent(CanvasSettings.self, forKey: .settings) ?? CanvasSettings()
        marks = try c.decodeIfPresent(TransformMarks.self, forKey: .marks) ?? TransformMarks()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Untitled Sketch"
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
        document.title = "Triangle Sketch"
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
        let caption = SketchObject(kind: .caption("Drag A, B or C — the midsegment follows."))
        var note = caption
        note.position = Vec2(-9, 7)
        note.order = 12
        note.style.color = .secondaryInk
        return [a, b, c, polygon, ab, bc, ca, d, e, f, de, note]
    }
}

/// A one-shot carrier for the starter sample chosen in the welcome sheet.
/// `DocumentGroup` builds the new document synchronously after the sheet calls
/// `newDocument`, so the choice only has to survive that call.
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
