// New-sketch defaults and appearance preferences stored in UserDefaults.

import AppKit
import Foundation

/// A coarse object family used by the appearance defaults.
enum AppearanceFamily: String, CaseIterable, Identifiable {
    case point
    case line
    case circle
    case region
    case measure

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .point:
            return String(localized: "Points")
        case .line:
            return String(localized: "Lines & Segments")
        case .circle:
            return String(localized: "Circles & Arcs")
        case .region:
            return String(localized: "Polygons")
        case .measure:
            return String(localized: "Measurements")
        }
    }

    /// Maps an object kind to the appearance family that supplies its default colour, or
    /// nil for kinds without one, such as captions and loci.
    static func family(for kind: ObjectKind) -> AppearanceFamily? {
        switch kind {
        case .freePoint, .pointOnPath, .midpoint, .intersection:
            return .point
        case .segment, .ray, .line, .perpendicular, .parallel, .angleBisector,
             .construction, .vector, .functionPlot, .coordinateSystem:
            return .line
        case .graph(.derivative), .graph(.tangent):
            return .line
        case .circle, .circleRadius, .arcOnCircle, .arcThroughPoints:
            return .circle
        case .polygon, .graph(.integral):
            return .region
        case .measurement, .calculation, .angle, .parameter, .graph(.table), .table:
            return .measure
        default:
            return nil
        }
    }
}

/// Default object colours and graph line style for newly created geometry.
/// Existing objects keep their stored style, so changing these never restyles
/// an open sketch.
struct AppearancePreferences: Codable, Hashable {
    /// Family defaults: blue points, ink lines, violet circles, teal regions and
    /// rose measurements, so a new sketch distinguishes kinds at a glance.
    var pointColor: RGBA = .accent
    var lineColor: RGBA = .ink
    var circleColor: RGBA = .violet
    var regionColor: RGBA = .teal
    var measureColor: RGBA = .rose
    /// Marker shape for newly created points.
    var pointShape: PointShape = .filled
    /// Stroke width for newly created graphs, in points.
    var graphLineWidth: Double = LineWeight.regular.width
    /// Dash style for newly created graphs.
    var graphDash: DashStyle = .solid

    /// Creates the default palette, where each family has its own colour.
    init() {}

    /// Builds the palette from stored JSON, defaulting any family that was not saved to
    /// its family colour so an older preferences blob still decodes.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppearancePreferences()
        pointColor = try c.decodeIfPresent(RGBA.self, forKey: .pointColor) ?? defaults.pointColor
        lineColor = try c.decodeIfPresent(RGBA.self, forKey: .lineColor) ?? defaults.lineColor
        circleColor = try c.decodeIfPresent(RGBA.self, forKey: .circleColor) ?? defaults.circleColor
        regionColor = try c.decodeIfPresent(RGBA.self, forKey: .regionColor) ?? defaults.regionColor
        measureColor = try c.decodeIfPresent(RGBA.self, forKey: .measureColor) ?? defaults.measureColor
        pointShape = try c.decodeIfPresent(PointShape.self, forKey: .pointShape) ?? .filled
        graphLineWidth = try c.decodeIfPresent(Double.self, forKey: .graphLineWidth)
            ?? LineWeight.regular.width
        graphDash = try c.decodeIfPresent(DashStyle.self, forKey: .graphDash) ?? .solid
    }

    /// Returns these preferences with every family still holding the old
    /// all-black default replaced by that family's new default colour. A family
    /// set to any other colour is left alone. Used once when preferences saved
    /// before the family palette were stored with explicit black values.
    func replacingLegacyBlackDefaults() -> AppearancePreferences {
        var updated = self
        if pointColor == .black {
            updated.pointColor = .accent
        }
        if lineColor == .black {
            updated.lineColor = .ink
        }
        if circleColor == .black {
            updated.circleColor = .violet
        }
        if regionColor == .black {
            updated.regionColor = .teal
        }
        if measureColor == .black {
            updated.measureColor = .rose
        }
        return updated
    }

    /// Returns the default colour stored for a family.
    func color(for family: AppearanceFamily) -> RGBA {
        switch family {
        case .point:
            return pointColor
        case .line:
            return lineColor
        case .circle:
            return circleColor
        case .region:
            return regionColor
        case .measure:
            return measureColor
        }
    }

    /// Replaces the default colour for one family, leaving the other families alone.
    mutating func setColor(_ color: RGBA, for family: AppearanceFamily) {
        switch family {
        case .point:
            pointColor = color
        case .line:
            lineColor = color
        case .circle:
            circleColor = color
        case .region:
            regionColor = color
        case .measure:
            measureColor = color
        }
    }
}

/// The container new sketches use, and the first type the save panel offers.
enum DefaultDocumentFormat: String, CaseIterable, Identifiable {
    case geometryStudio
    case geoGebra

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .geometryStudio:
            return "Geometry Studio (.gso)"
        case .geoGebra:
            return "GeoGebra (.ggb)"
        }
    }

    /// A short sentence used under the Settings picker.
    var detail: String {
        switch self {
        case .geometryStudio:
            return String(localized: "A Geometry Studio archive with readable JSON inside.")
        case .geoGebra:
            return String(localized: "A GeoGebra construction. Some Geometry Studio objects cannot be carried.")
        }
    }
}

/// The app's language override. System follows the Mac's language list and
/// falls back to English when the app has no matching localization.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english
    case vietnamese

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .system:
            return String(localized: "System")
        case .english:
            return String(localized: "English")
        case .vietnamese:
            return String(localized: "Tiếng Việt")
        }
    }
}

/// How completion suggestions are presented in Script View.
enum ScriptSuggestionStyle: String, CaseIterable, Identifiable {
    case popup
    case ghost

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .popup:
            return String(localized: "Popup")
        case .ghost:
            return String(localized: "Inline ghost")
        }
    }
}

/// One key combination in a user-customizable script shortcut.
struct ScriptKeyChord: Codable, Equatable, Hashable, Sendable {
    let keyCode: UInt16
    /// Raw value of the command, option, control and shift flags only.
    let modifiers: UInt
    /// Readable key name captured when the binding was assigned.
    let label: String

    /// Creates a chord from a key code, filtered modifiers and display name.
    init(keyCode: UInt16, modifiers: UInt, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    /// Captures the key and modifiers of an AppKit key event.
    init?(event: NSEvent) {
        guard event.type == .keyDown else {
            return nil
        }
        keyCode = event.keyCode
        modifiers = Self.meaningfulModifiers(event.modifierFlags).rawValue
        label = Self.label(for: event)
    }

    /// Reports whether a key event matches this chord.
    func matches(_ event: NSEvent) -> Bool {
        event.keyCode == keyCode
            && Self.meaningfulModifiers(event.modifierFlags).rawValue == modifiers
    }

    /// Only command, option, control and shift participate in matching.
    static func meaningfulModifiers(_ flags: NSEvent.ModifierFlags) -> NSEvent.ModifierFlags {
        flags.intersection([.command, .option, .control, .shift])
    }

    /// Readable shortcut text, with modifiers before the key name.
    var display: String {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        var text = ""
        if flags.contains(.control) {
            text += "⌃"
        }
        if flags.contains(.option) {
            text += "⌥"
        }
        if flags.contains(.shift) {
            text += "⇧"
        }
        if flags.contains(.command) {
            text += "⌘"
        }
        return text + label
    }

    /// Returns a readable key name for a captured key event.
    private static func label(for event: NSEvent) -> String {
        switch event.keyCode {
        case 36:
            return "↩"
        case 48:
            return "⇥"
        case 49:
            return "Space"
        case 51:
            return "⌫"
        case 53:
            return "⎋"
        case 76:
            return "⌤"
        case 96:
            return "F5"
        case 97:
            return "F6"
        case 98:
            return "F7"
        case 99:
            return "F3"
        case 100:
            return "F8"
        case 101:
            return "F9"
        case 103:
            return "F11"
        case 109:
            return "F10"
        case 111:
            return "F12"
        case 115:
            return "↖"
        case 116:
            return "⇞"
        case 117:
            return "⌦"
        case 118:
            return "F4"
        case 119:
            return "↘"
        case 120:
            return "F2"
        case 121:
            return "⇟"
        case 122:
            return "F1"
        case 123:
            return "←"
        case 124:
            return "→"
        case 125:
            return "↓"
        case 126:
            return "↑"
        default:
            let characters = event.charactersIgnoringModifiers ?? ""
            return characters.isEmpty ? "Key \(event.keyCode)" : characters.uppercased()
        }
    }
}

/// Completion and snippet actions whose keys the user can remap.
enum ScriptKeyAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case triggerSuggestions
    case acceptList
    case acceptGhost
    case nextPlaceholder
    case previousPlaceholder
    case dismiss

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .triggerSuggestions:
            return String(localized: "Show suggestions")
        case .acceptList:
            return String(localized: "Accept in list")
        case .acceptGhost:
            return String(localized: "Accept ghost")
        case .nextPlaceholder:
            return String(localized: "Next placeholder")
        case .previousPlaceholder:
            return String(localized: "Previous placeholder")
        case .dismiss:
            return String(localized: "Dismiss or finish snippet")
        }
    }

    /// The built-in keys for each action before the user customizes them.
    static let defaultBindings: [ScriptKeyAction: [ScriptKeyChord]] = {
        let noModifiers: UInt = 0
        let control = NSEvent.ModifierFlags.control.rawValue
        let shift = NSEvent.ModifierFlags.shift.rawValue
        let tab = ScriptKeyChord(keyCode: 48, modifiers: noModifiers, label: "⇥")
        return [
            .triggerSuggestions: [
                ScriptKeyChord(keyCode: 49, modifiers: control, label: "Space"),
                ScriptKeyChord(keyCode: 96, modifiers: noModifiers, label: "F5")
            ],
            .acceptList: [
                ScriptKeyChord(keyCode: 36, modifiers: noModifiers, label: "↩"),
                tab
            ],
            .acceptGhost: [
                tab,
                ScriptKeyChord(keyCode: 124, modifiers: noModifiers, label: "→")
            ],
            .nextPlaceholder: [tab],
            .previousPlaceholder: [
                ScriptKeyChord(keyCode: 48, modifiers: shift, label: "⇥")
            ],
            .dismiss: [
                ScriptKeyChord(keyCode: 53, modifiers: noModifiers, label: "⎋")
            ]
        ]
    }()
}

/// Defaults for new sketches. A document keeps its own `CanvasSettings`, so
/// changing these never rewrites a sketch that is already open.
enum AppPreferences {
    static let currentDefaultsVersion = 2
    /// Version 2 gave each object family its own default colour instead of black.
    static let currentAppearanceVersion = 2

    enum Keys {
        static let defaultsVersion = "defaults.version"
        static let appearanceVersion = "appearance.defaultsVersion"
        static let lengthUnit = "newSketch.lengthUnit"
        static let angleUnit = "newSketch.angleUnit"
        static let precision = "newSketch.precision"
        static let grid = "newSketch.grid"
        static let gridType = "newSketch.gridType"
        static let gridColor = "newSketch.gridColor"
        static let gridBold = "newSketch.gridBold"
        static let backgroundColor = "newSketch.backgroundColor"
        static let customBackground = "newSketch.customBackground"
        static let paperBackground = "newSketch.paperBackground"
        static let theme = "newSketch.theme"
        static let useMetalRenderer = "newSketch.useMetalRenderer"
        static let axes = "newSketch.axes"
        static let axesLabels = "newSketch.axesLabels"
        static let axesLabelBold = "newSketch.axesLabelBold"
        static let axesLabelSerif = "newSketch.axesLabelSerif"
        static let snap = "newSketch.snap"
        static let snapToPoints = "newSketch.snapToPoints"
        static let snapToIntersections = "newSketch.snapToIntersections"
        static let showLabels = "newSketch.showLabels"
        static let autoNamePoints = "newSketch.autoNamePoints"
        static let showLengths = "newSketch.showLengths"
        static let smartGuides = "newSketch.smartGuides"
        static let traceLength = "newSketch.traceLength"
        static let traceFade = "newSketch.traceFade"
        static let angleSnap = "newSketch.angleSnap"
        static let appearance = "appearance.defaults"
        static let onboardingCompleted = "onboarding.completed"
        static let haptics = "interaction.haptics"
        static let defaultDocumentFormat = "documents.defaultFormat"
        static let lastDocumentPath = "documents.lastPath"
        static let language = "app.language"
        static let scriptingEnabled = "script.enabled"
        static let scriptSuggestionsEnabled = "script.suggestionsEnabled"
        static let scriptSuggestionStyle = "script.suggestionStyle"
        static let scriptKeyBindings = "script.keyBindings"
        static let scriptRecentCommands = "script.recentCommands"
        static let scriptDraftPrefix = "script.draft."
        static let scriptHintSeen = "script.hintSeen"
    }

    /// Builds the canvas settings a new sketch starts from, filling each preference from
    /// `defaults`. Precision clamps to 0–5 and angle snap to `CanvasSettings.angleSnapChoices`;
    /// a store written before defaults version 2 keeps the centimetre length unit.
    static func canvasSettings(from defaults: UserDefaults = .standard) -> CanvasSettings {
        var settings = CanvasSettings()
        // Read units and precision, ignoring a length unit saved before version 2.
        let version = defaults.integer(forKey: Keys.defaultsVersion)
        if version >= currentDefaultsVersion,
           let raw = defaults.string(forKey: Keys.lengthUnit),
           let unit = LengthUnit(rawValue: raw) {
            settings.lengthUnit = unit
        }
        if let raw = defaults.string(forKey: Keys.angleUnit),
           let unit = AngleUnit(rawValue: raw) {
            settings.angleUnit = unit
        }
        if defaults.object(forKey: Keys.precision) != nil {
            settings.precision = min(max(defaults.integer(forKey: Keys.precision), 0), 5)
        }
        // Read the grid and the background colours.
        if defaults.object(forKey: Keys.grid) != nil {
            settings.grid = defaults.bool(forKey: Keys.grid)
        }
        if let raw = defaults.string(forKey: Keys.gridType),
           let type = GridType(rawValue: raw) {
            settings.gridType = type
        }
        if let raw = defaults.string(forKey: Keys.gridColor),
           let color = RGBA(hexString: raw) {
            settings.gridColor = color
        }
        if defaults.object(forKey: Keys.gridBold) != nil {
            settings.gridBold = defaults.bool(forKey: Keys.gridBold)
        }
        if let data = defaults.data(forKey: Keys.backgroundColor),
           let color = try? JSONDecoder().decode(RGBA.self, from: data) {
            settings.backgroundColor = color
        }
        if let data = defaults.data(forKey: Keys.customBackground),
           let color = try? JSONDecoder().decode(RGBA.self, from: data) {
            settings.customBackground = color
        }
        if let data = defaults.data(forKey: Keys.paperBackground),
           let color = try? JSONDecoder().decode(RGBA.self, from: data) {
            settings.paperBackground = color
        }
        // Older defaults have only the effective background; remember it as
        // both tints until the user picks a new one.
        if defaults.data(forKey: Keys.customBackground) == nil {
            settings.customBackground = settings.backgroundColor
        }
        if defaults.data(forKey: Keys.paperBackground) == nil {
            settings.paperBackground = settings.backgroundColor
        }
        // Read the theme, renderer and axes options.
        if let raw = defaults.string(forKey: Keys.theme),
           let theme = CanvasTheme(rawValue: raw) {
            settings.theme = theme
        }
        if defaults.object(forKey: Keys.useMetalRenderer) != nil {
            settings.useMetalRenderer = defaults.bool(forKey: Keys.useMetalRenderer)
        }
        if defaults.object(forKey: Keys.axes) != nil {
            settings.axes = defaults.bool(forKey: Keys.axes)
        }
        if defaults.object(forKey: Keys.axesLabels) != nil {
            settings.axesLabels = defaults.bool(forKey: Keys.axesLabels)
        }
        if defaults.object(forKey: Keys.axesLabelBold) != nil {
            settings.axesLabelStyle.bold = defaults.bool(forKey: Keys.axesLabelBold)
        }
        if defaults.object(forKey: Keys.axesLabelSerif) != nil {
            settings.axesLabelStyle.serif = defaults.bool(forKey: Keys.axesLabelSerif)
        }
        // Read the snapping, label and guide options.
        if defaults.object(forKey: Keys.snap) != nil {
            settings.snap = defaults.bool(forKey: Keys.snap)
        }
        if defaults.object(forKey: Keys.snapToPoints) != nil {
            settings.snapToPoints = defaults.bool(forKey: Keys.snapToPoints)
        }
        if defaults.object(forKey: Keys.snapToIntersections) != nil {
            settings.snapToIntersections = defaults.bool(forKey: Keys.snapToIntersections)
        }
        if defaults.object(forKey: Keys.showLabels) != nil {
            settings.showLabels = defaults.bool(forKey: Keys.showLabels)
        }
        if defaults.object(forKey: Keys.autoNamePoints) != nil {
            settings.autoNamePoints = defaults.bool(forKey: Keys.autoNamePoints)
        }
        if defaults.object(forKey: Keys.showLengths) != nil {
            settings.showLengths = defaults.bool(forKey: Keys.showLengths)
        }
        if defaults.object(forKey: Keys.smartGuides) != nil {
            settings.smartGuides = defaults.bool(forKey: Keys.smartGuides)
        }
        if defaults.object(forKey: Keys.traceLength) != nil {
            settings.traceLength = min(max(defaults.integer(forKey: Keys.traceLength), 100), 3000)
        }
        if defaults.object(forKey: Keys.traceFade) != nil {
            settings.traceFade = defaults.bool(forKey: Keys.traceFade)
        }
        // Keep angle snapping to a value the canvas can offer.
        if defaults.object(forKey: Keys.angleSnap) != nil {
            let stored = defaults.double(forKey: Keys.angleSnap)
            settings.angleSnap = CanvasSettings.angleSnapChoices.contains(stored) ? stored : 0
        }
        return settings
    }

    /// Writes the new-sketch defaults and stamps `currentDefaultsVersion`. Scale and centre
    /// are left out, so every new document starts at the standard zoom and the origin.
    static func save(_ settings: CanvasSettings, to defaults: UserDefaults = .standard) {
        // Stamp the version, then store units, precision and grid settings.
        defaults.set(currentDefaultsVersion, forKey: Keys.defaultsVersion)
        defaults.set(settings.lengthUnit.rawValue, forKey: Keys.lengthUnit)
        defaults.set(settings.angleUnit.rawValue, forKey: Keys.angleUnit)
        defaults.set(settings.precision, forKey: Keys.precision)
        defaults.set(settings.grid, forKey: Keys.grid)
        defaults.set(settings.gridType.rawValue, forKey: Keys.gridType)
        defaults.set(settings.gridColor.hex, forKey: Keys.gridColor)
        defaults.set(settings.gridBold, forKey: Keys.gridBold)
        // Store the background colours as encoded blobs.
        if let data = try? JSONEncoder().encode(settings.backgroundColor) {
            defaults.set(data, forKey: Keys.backgroundColor)
        }
        if let data = try? JSONEncoder().encode(settings.customBackground) {
            defaults.set(data, forKey: Keys.customBackground)
        }
        if let data = try? JSONEncoder().encode(settings.paperBackground) {
            defaults.set(data, forKey: Keys.paperBackground)
        }
        // Store the theme, renderer, axes and interaction options.
        defaults.set(settings.theme.rawValue, forKey: Keys.theme)
        defaults.set(settings.useMetalRenderer, forKey: Keys.useMetalRenderer)
        defaults.set(settings.axes, forKey: Keys.axes)
        defaults.set(settings.axesLabels, forKey: Keys.axesLabels)
        defaults.set(settings.axesLabelStyle.bold, forKey: Keys.axesLabelBold)
        defaults.set(settings.axesLabelStyle.serif, forKey: Keys.axesLabelSerif)
        defaults.set(settings.snap, forKey: Keys.snap)
        defaults.set(settings.snapToPoints, forKey: Keys.snapToPoints)
        defaults.set(settings.snapToIntersections, forKey: Keys.snapToIntersections)
        defaults.set(settings.showLabels, forKey: Keys.showLabels)
        defaults.set(settings.autoNamePoints, forKey: Keys.autoNamePoints)
        defaults.set(settings.showLengths, forKey: Keys.showLengths)
        defaults.set(settings.smartGuides, forKey: Keys.smartGuides)
        defaults.set(settings.traceLength, forKey: Keys.traceLength)
        defaults.set(settings.traceFade, forKey: Keys.traceFade)
        defaults.set(settings.angleSnap, forKey: Keys.angleSnap)
    }

    /// Reads the stored default colours, returning a fresh palette when nothing has been
    /// saved yet.
    /// Reads the default object colours. Preferences stored before the family
    /// palette (appearance version 1) held black for every family; their black
    /// families adopt the new defaults while any chosen colour is kept.
    static func appearance(from defaults: UserDefaults = .standard) -> AppearancePreferences {
        guard let data = defaults.data(forKey: Keys.appearance),
              let value = try? JSONDecoder().decode(AppearancePreferences.self, from: data) else {
            return AppearancePreferences()
        }
        if defaults.integer(forKey: Keys.appearanceVersion) < currentAppearanceVersion {
            return value.replacingLegacyBlackDefaults()
        }
        return value
    }

    /// Writes the default colours as a JSON blob, replacing the previous one, and
    /// stamps `currentAppearanceVersion`.
    static func saveAppearance(_ appearance: AppearancePreferences,
                               to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(appearance) {
            defaults.set(data, forKey: Keys.appearance)
            defaults.set(currentAppearanceVersion, forKey: Keys.appearanceVersion)
        }
    }

    /// Reports whether canvas interactions play haptic feedback. On unless the user
    /// turns it off in Settings.
    static func hapticsEnabled(from defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: Keys.haptics) == nil ? true : defaults.bool(forKey: Keys.haptics)
    }

    /// Reads the language override, defaulting to the system choice.
    static func language(from defaults: UserDefaults = .standard) -> AppLanguage {
        guard let raw = defaults.string(forKey: Keys.language),
              let language = AppLanguage(rawValue: raw) else {
            return .system
        }
        return language
    }

    /// Stores the language choice and applies it to the app's `AppleLanguages`
    /// list, which macOS reads at the next launch. System removes the override so
    /// the Mac's language order decides, falling back to English.
    static func saveLanguage(_ language: AppLanguage, to defaults: UserDefaults = .standard) {
        defaults.set(language.rawValue, forKey: Keys.language)
        switch language {
        case .system:
            defaults.removeObject(forKey: "AppleLanguages")
        case .english:
            defaults.set(["en"], forKey: "AppleLanguages")
        case .vietnamese:
            defaults.set(["vi"], forKey: "AppleLanguages")
        }
        // Flush before the relaunching instance reads the language list.
        _ = defaults.synchronize()
    }

    /// Reports whether the welcome sheet has already run for this install; Help > Tips
    /// clears the flag to bring it back.
    static func hasCompletedOnboarding(from defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: Keys.onboardingCompleted)
    }

    /// Records that the welcome sheet has run for this install.
    static func markOnboardingCompleted(in defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: Keys.onboardingCompleted)
    }

    /// Reads the custom script shortcut table, merging stored actions over the
    /// built-in defaults so a missing or damaged blob keeps working keys.
    static func scriptKeyBindings(from defaults: UserDefaults = .standard) -> [ScriptKeyAction: [ScriptKeyChord]] {
        var result = ScriptKeyAction.defaultBindings
        guard let data = defaults.data(forKey: Keys.scriptKeyBindings),
              let stored = try? JSONDecoder().decode([String: [ScriptKeyChord]].self, from: data) else {
            return result
        }
        for (rawAction, chords) in stored {
            if let action = ScriptKeyAction(rawValue: rawAction) {
                result[action] = chords
            }
        }
        return result
    }

    /// Stores the custom script shortcut table.
    static func saveScriptKeyBindings(_ bindings: [ScriptKeyAction: [ScriptKeyChord]],
                                      to defaults: UserDefaults = .standard) {
        var raw: [String: [ScriptKeyChord]] = [:]
        for (action, chords) in bindings {
            raw[action.rawValue] = chords
        }
        if let data = try? JSONEncoder().encode(raw) {
            defaults.set(data, forKey: Keys.scriptKeyBindings)
        }
    }

    /// Reads recently accepted script commands, newest first, in canonical
    /// command order.
    static func recentScriptCommands(from defaults: UserDefaults = .standard) -> [ScriptCommandID] {
        (defaults.stringArray(forKey: Keys.scriptRecentCommands) ?? [])
            .compactMap { ScriptCatalog.command(named: $0)?.id }
    }

    /// Stores recently accepted script commands as canonical names.
    static func saveRecentScriptCommands(_ commands: [ScriptCommandID],
                                         to defaults: UserDefaults = .standard) {
        defaults.set(commands.compactMap { ScriptCatalog.command(id: $0)?.name },
                     forKey: Keys.scriptRecentCommands)
    }

    /// Reads a saved Script View draft for one document identity, or nil when
    /// none has been written.
    static func scriptDraft(for key: String, from defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: Keys.scriptDraftPrefix + key)
    }

    /// Saves or clears the Script View draft for one document identity.
    static func saveScriptDraft(_ text: String?, for key: String,
                                to defaults: UserDefaults = .standard) {
        if let text {
            defaults.set(text, forKey: Keys.scriptDraftPrefix + key)
        } else {
            defaults.removeObject(forKey: Keys.scriptDraftPrefix + key)
        }
    }

    /// Reads the container new sketches should use, defaulting to the native
    /// `.gso` archive when nothing has been chosen yet.
    static func defaultDocumentFormat(from defaults: UserDefaults = .standard) -> DefaultDocumentFormat {
        guard let raw = defaults.string(forKey: Keys.defaultDocumentFormat),
              let format = DefaultDocumentFormat(rawValue: raw) else {
            return .geometryStudio
        }
        return format
    }

    /// Stores the container new sketches and the save panel should prefer.
    static func saveDefaultDocumentFormat(_ format: DefaultDocumentFormat,
                                          to defaults: UserDefaults = .standard) {
        defaults.set(format.rawValue, forKey: Keys.defaultDocumentFormat)
    }

    /// The path of the file-backed sketch that was last open, so a launch with
    /// no restored window can reopen it. Untitled sketches are not recorded,
    /// because reopening them would lose the distinction from a new sketch.
    static func lastDocumentPath(from defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: Keys.lastDocumentPath)
    }

    /// Reports whether `path` lies inside a Trash folder (`~/.Trash` or a
    /// volume's `.Trashes`). A deleted sketch waits there until the Trash is
    /// emptied, so it still exists on disk but must never be reopened as the
    /// last document.
    static func isInTrash(_ path: String) -> Bool {
        let components = (path as NSString).pathComponents
        return components.contains(".Trash") || components.contains(".Trashes")
    }

    /// Records the file-backed sketch that is open. Passing nil, or a path
    /// inside the Trash, clears the record instead, so a deleted file is not
    /// reopened on the next launch.
    static func recordLastDocument(path: String?, in defaults: UserDefaults = .standard) {
        guard let path, !isInTrash(path) else {
            defaults.removeObject(forKey: Keys.lastDocumentPath)
            return
        }
        defaults.set(path, forKey: Keys.lastDocumentPath)
    }
}
