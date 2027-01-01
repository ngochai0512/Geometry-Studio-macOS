// The observable sketch model: stored state, lifecycle and document accessors.

import Foundation
import CoreGraphics
import Observation

/// The sketch in the key document window. Settings is a separate scene, so it
/// uses this weak reference to read and apply changes to the active document.
/// Setting a different sketch posts `activeSketchChanged` so open views can
/// follow the newly active document instead of holding a stale copy. Every
/// model that has appeared in a document window is also held weakly, so
/// app-wide settings can reach every open sketch at once.
@MainActor
enum ActiveSketch {
    private static weak var current: SketchModel?
    private static let openModels = NSHashTable<SketchModel>.weakObjects()

    static var model: SketchModel? {
        get {
            current
        }
        set {
            if let newValue {
                openModels.add(newValue)
            }
            guard current !== newValue else {
                return
            }
            current = newValue
            NotificationCenter.default.post(name: .activeSketchChanged, object: newValue)
        }
    }

    /// Every live document model, in no particular order.
    static var allModels: [SketchModel] {
        openModels.allObjects
    }
}

/// One entry in the undo history panel.
struct UndoHistoryEntry: Identifiable, Hashable {
    var id = UUID()
    var name: String
}

/// The live canvas view: the world point at the canvas centre and the zoom in
/// points per world unit. This is view state, not document state — panning and
/// zooming change it on every pointer tick without touching the sketch.
struct CanvasViewport: Equatable {
    var center: Vec2
    var scale: Double
}

/// How long the viewport waits for movement to pause before it is written into
/// the document's settings, so a pan or zoom marks the sketch changed once
/// instead of once per tick.
private let viewportCommitDelay = Duration.milliseconds(600)

@MainActor
@Observable
final class SketchModel {
    // MARK: state
    var document: SketchDocument
    /// The live viewport: pan centre and zoom. Stored outside the observed
    /// document so panning and zooming never invalidate views or the file
    /// document that observe the sketch.
    @ObservationIgnored
    var viewport: CanvasViewport
    /// Bumped on every pan or zoom tick so the canvas redraws, while document
    /// observers (inspector, toolbar, status bar, file document) stay idle.
    /// Changed only by `updateViewport` and `adoptViewport`.
    var viewportRevision = 0
    /// Bumped only when the zoom changes, so the toolbar's zoom control refreshes
    /// for zoom but is left alone by panning, which does not change what it shows.
    var zoomRevision = 0
    /// The pending debounced write of the viewport into `document.settings`.
    @ObservationIgnored
    private var viewportCommitTask: Task<Void, Never>?
    var selection: [UUID] = []
    var tool: SketchTool = .select
    var draft: [UUID] = []
    var hoverWorld: Vec2?
    /// Last pointer position in canvas coordinates, so viewport updates can
    /// recompute the world point under a stationary pointer while panning or zooming.
    @ObservationIgnored
    var lastPointerScreen: CGPoint?
    /// Last pointer position on the canvas, kept after the pointer leaves so
    /// menu commands can place new objects where the user was working.
    @ObservationIgnored
    var lastPointerWorld: Vec2?
    /// Objects excluded from smart snapping while the current point drag runs.
    @ObservationIgnored
    var dragSnapExclusions: Set<UUID> = []
    var isPointerOverCanvas = false
    /// Space held: pan without switching away from the current tool.
    var spacePanning = false
    /// Presentation: hide chrome, go full screen, page through open sketches.
    var presentationMode = false
    /// The canvas's last laid-out size, so Fit and the inspector use the real
    /// window instead of a guessed frame.
    var canvasSize = CGSize(width: 900, height: 720)
    /// Vertical zoom divided by the horizontal `settings.scale`. One when the
    /// axes are equalised; other values stretch y independently so the grid can
    /// show unequal x and y scales. Presentation state only — not persisted.
    var verticalScale: Double = 1
    var inspectorVisible = true
    @ObservationIgnored
    private let statusRegistrar = ObservationRegistrar()
    @ObservationIgnored
    private var storedStatusMessage = ""
    /// The transient status-bar message. Its computed accessor uses the
    /// observation registrar directly so assigning the same text still bumps
    /// `statusRevision` and restarts the fade timer.
    var statusMessage: String {
        get {
            statusRegistrar.access(self, keyPath: \.statusMessage)
            return storedStatusMessage
        }
        set {
            statusRegistrar.withMutation(of: self, keyPath: \.statusMessage) {
                storedStatusMessage = newValue
                statusRevision &+= 1
            }
        }
    }
    /// Bumped whenever `statusMessage` is assigned, even to the same text, so
    /// the status bar can restart its fade timer for repeated feedback.
    var statusRevision = 0
    /// Transient guides drawn while a point is placed or dragged.
    var smartGuides: [SmartGuide] = []
    /// A parallel record of undo step names for the history panel. Snapshots
    /// stay in NSUndoManager; this is only the list the panel shows.
    var undoHistory: [UndoHistoryEntry] = []
    var undoHistoryIndex = 0
    /// Animation.
    var animationPointID: UUID?
    var tracedIDs: Set<UUID> = []
    var tracePaths: [UUID: [Vec2]] = [:]
    @ObservationIgnored
    var animationTimer: Timer?
    var animationDirection: Double = 1
    /// Playback multiplier for the clock and the Step button. Clamped at use.
    var animationSpeed: Double = 1

    /// Supplies the appearance defaults for new objects. The document workspace
    /// installs the stored preferences here; previews and tests use the defaults.
    @ObservationIgnored
    var appearanceProvider: () -> AppearancePreferences = { AppearancePreferences() }

    /// Bumped when the object array changes, so geometry-derived caches can be
    /// reused between pointer events.
    @ObservationIgnored
    private(set) var objectsRevision = 0
    @ObservationIgnored
    var cachedCrossings: [PathCrossing] = []
    @ObservationIgnored
    var cachedCrossingsRevision = -1
    /// Paint order cached by `objectsRevision`, so panning and other redraws
    /// that do not change the sketch reuse the sorted order instead of sorting
    /// every frame.
    @ObservationIgnored
    var cachedDrawOrder: [SketchObject] = []
    @ObservationIgnored
    var cachedDrawOrderRevision = -1
    /// Evaluation results and hit-test extents that survive between redraws,
    /// keyed by the object revision and settings that produced them.
    @ObservationIgnored
    let evaluationCache = EvalCacheBox()

    @ObservationIgnored
    var openGroup = false
    @ObservationIgnored
    var lastCoalescingKey: String?
    @ObservationIgnored
    var lastCheckpointAt = Date.distantPast
    let undoLimit = 80
    /// The window's undo manager. It is the only undo stack: the document
    /// architecture observes it for the edited dot, the native save sheet and
    /// autosave, so nothing else has to mirror change counts.
    @ObservationIgnored
    weak var undoManager: UndoManager? {
        didSet {
            guard let manager = undoManager else {
                return
            }
            MainActor.assumeIsolated {
                if manager.levelsOfUndo != undoLimit {
                    manager.levelsOfUndo = undoLimit
                }
                // Each registration is its own top-level group, so one ⌘Z
                // always takes back exactly one step.
                if manager.groupsByEvent {
                    manager.groupsByEvent = false
                }
            }
            observeUndoState(of: manager)
        }
    }
    @ObservationIgnored
    var undoObservers: [NSObjectProtocol] = []
    @ObservationIgnored
    var undoRefreshPending = false
    /// Bumped when the undo manager changes so views that read canUndo or
    /// the action names have an observable dependency to refresh on.
    var undoRevision = 0

    /// Creates a model around a sketch document, which is stored by value, and
    /// starts the viewport at the document's saved centre and zoom. Selection,
    /// tool and undo history start empty.
    init(document: SketchDocument = SketchDocument()) {
        self.document = document
        self.viewport = CanvasViewport(center: document.settings.center,
                                       scale: document.settings.scale)
    }

    /// Releases the animation clock so it cannot keep firing into a freed model.
    /// Isolated so the non-`Sendable` timer is touched only on the main actor.
    isolated deinit {
        animationTimer?.invalidate()
    }

    // MARK: viewport

    /// Applies a candidate pan centre and zoom, clamped to the zoom range and
    /// the Double-safe pan window. Announces the change through
    /// `viewportRevision` and schedules the write-back only when it differs.
    func updateViewport(center: Vec2, scale: Double) {
        guard scale.isFinite, center.x.isFinite, center.y.isFinite else {
            return
        }
        let clampedScale = min(max(scale, GridMetrics.minimumScale), GridMetrics.maximumScale)
        let clamped = clampedCenter(center, scale: clampedScale)
        guard clamped != viewport.center || clampedScale != viewport.scale else {
            return
        }
        let scaleChanged = clampedScale != viewport.scale
        viewport = CanvasViewport(center: clamped, scale: clampedScale)
        viewportRevision &+= 1
        if scaleChanged {
            zoomRevision &+= 1
        }
        refreshHoverWorld()
        scheduleViewportCommit()
    }

    /// Replaces the viewport from a freshly adopted document. Announces the
    /// change to the canvas but does not schedule a write-back, because the
    /// document already holds these values.
    func adoptViewport(center: Vec2, scale: Double) {
        viewportCommitTask?.cancel()
        viewportCommitTask = nil
        let safeScale = scale.isFinite
            ? min(max(scale, GridMetrics.minimumScale), GridMetrics.maximumScale)
            : SketchMetrics.pixelsPerCentimetre
        let safeCenter = (center.x.isFinite && center.y.isFinite) ? center : Vec2(0, 0)
        viewport = CanvasViewport(center: safeCenter, scale: safeScale)
        viewportRevision &+= 1
        zoomRevision &+= 1
        refreshHoverWorld()
    }

    /// Recomputes the world point under the last known pointer position after
    /// the viewport moves, so the status readout follows a pan or zoom even
    /// while the pointer is stationary.
    private func refreshHoverWorld() {
        guard let screen = lastPointerScreen, isPointerOverCanvas else {
            return
        }
        hoverWorld = worldPoint(screen, size: canvasSize)
    }

    /// Returns `center` limited so the world origin stays within
    /// `GridMetrics.maximumPanPoints` screen points of the viewport at `scale`,
    /// accounting for any vertical stretch.
    func clampedCenter(_ center: Vec2, scale: Double) -> Vec2 {
        let rawX = GridMetrics.maximumPanPoints / max(scale, GridMetrics.minimumScale)
        let maxX = rawX.isFinite ? rawX : Double.greatestFiniteMagnitude / 4
        let vertical = max(verticalScale, 1e-9)
        let rawY = GridMetrics.maximumPanPoints / max(scale * vertical, GridMetrics.minimumScale)
        let maxY = rawY.isFinite ? rawY : Double.greatestFiniteMagnitude / 4
        return Vec2(min(max(center.x, -maxX), maxX),
                    min(max(center.y, -maxY), maxY))
    }

    /// Schedules the debounced write of the live viewport into the document's
    /// settings. Each tick cancels the previous wait; a cancelled wait simply
    /// hands over to the newer schedule.
    func scheduleViewportCommit() {
        viewportCommitTask?.cancel()
        viewportCommitTask = Task { @MainActor [weak self] in
            // A newer pan or zoom tick cancels this wait and takes over.
            try? await Task.sleep(for: viewportCommitDelay)
            guard let self, !Task.isCancelled else {
                return
            }
            self.commitViewportToDocument()
        }
    }

    /// Writes the live viewport into `document.settings` when it differs, so a
    /// save, recovery checkpoint or export sees the current view. This is the
    /// only place the viewport touches the observed document.
    func commitViewportToDocument() {
        guard document.settings.center != viewport.center
            || document.settings.scale != viewport.scale else {
            return
        }
        document.settings.center = viewport.center
        document.settings.scale = viewport.scale
    }

    /// The document with the live viewport written into its settings, for
    /// callers that persist or serialise the sketch without waiting for the
    /// debounced commit (recovery checkpoints, GeoGebra export).
    var documentWithViewport: SketchDocument {
        var copy = document
        copy.settings.center = viewport.center
        copy.settings.scale = viewport.scale
        return copy
    }

    // MARK: animation clock

    /// Starts the animation clock at 60 Hz, replacing any timer already running.
    /// It joins the common run-loop mode so it keeps ticking while menus or scrolling hold
    /// the main loop.
    func startAnimationClock() {
        animationTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.advanceAnimation()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    /// Stops the animation clock and drops its timer.
    func stopAnimationClock() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    struct Snapshot {
        var objects: [SketchObject]
        var selection: [UUID]
        var marks: TransformMarks
        var customTools: [CustomTool]
    }

    var objects: [SketchObject] {
        get {
            document.objects
        }
        set {
            document.objects = newValue
            objectsRevision &+= 1
        }
    }
    /// The canvas settings of this sketch with the live viewport (pan and zoom)
    /// overlaid. Reading this does not tie the caller to pan or zoom: the
    /// viewport lives outside the observed document. Writing the viewport
    /// fields updates the live viewport without publishing a document change;
    /// every other field reaches the document only when it actually changes.
    var settings: CanvasSettings {
        get {
            var value = document.settings
            value.center = viewport.center
            value.scale = viewport.scale
            return value
        }
        set {
            if newValue.center != viewport.center || newValue.scale != viewport.scale {
                updateViewport(center: newValue.center, scale: newValue.scale)
            }
            // Keep the stored viewport fields as they are until the debounced
            // commit; the rest of the settings is document state.
            var updated = newValue
            updated.center = document.settings.center
            updated.scale = document.settings.scale
            if updated != document.settings {
                document.settings = updated
            }
        }
    }
    var marks: TransformMarks {
        get {
            document.marks
        }
        set {
            document.marks = newValue
        }
    }

    /// The user tools saved with this sketch, in toolbox order.
    var customTools: [CustomTool] {
        get {
            document.customTools
        }
        set {
            document.customTools = newValue
        }
    }

    var selectedObjects: [SketchObject] {
        selection.compactMap { id in objects.first(where: { $0.id == id }) }
    }

    // MARK: document lifecycle

    /// Builds a model holding the built-in sample sketch, seeded without undo steps.
    static func sample() -> SketchModel {
        let model = SketchModel()
        model.seedSample()
        return model
    }

    /// Builds an empty document that carries the given settings, so a new sketch starts
    /// with the user's grid, unit and precision choices.
    static func blankDocument(settings: CanvasSettings = CanvasSettings()) -> SketchDocument {
        var document = SketchDocument()
        document.settings = settings
        return document
    }

    /// Swaps in content that changed outside the editor, as Revert To Saved does.
    /// Stops the animation clock, clears selection, draft and transients, and resets history
    /// because it belongs to the document rather than the window.
    func adopt(_ newDocument: SketchDocument) {
        stopAnimationClock()
        animationPointID = nil
        document = newDocument
        adoptViewport(center: newDocument.settings.center, scale: newDocument.settings.scale)
        objectsRevision &+= 1
        selection = []
        draft = []
        smartGuides = []
        dragSnapExclusions = []
        lastPointerWorld = nil
        resetHistory()
    }

    /// Fills the sketch with the sample construction: triangle ABC, its midpoints, two
    /// perpendiculars crossing at O, the circle through A, and angle, length and coordinate cards.
    func seedSample() {
        // Place the three free points.
        let a = add(kind: .freePoint, label: "A", position: Vec2(-7.0, -3.3), silent: true)
        let b = add(kind: .freePoint, label: "B", position: Vec2(5.0, -3.3), silent: true)
        let c = add(kind: .freePoint, label: "C", position: Vec2(1.2, 5.5), silent: true)

        // Join them into the polygon and its three sides.
        let poly = add(kind: .polygon(vertices: [a, b, c]), silent: true)
        if let idx = index(of: poly) {
            objects[idx].style.color = .accent
            objects[idx].style.fillOpacity = 0.07
        }
        let ab = add(kind: .segment(a: a, b: b), silent: true)
        let bc = add(kind: .segment(a: b, b: c), silent: true)
        _ = add(kind: .segment(a: c, b: a), silent: true)

        // Raise perpendiculars from the midpoints and mark their crossing.
        let d = add(kind: .midpoint(a: a, b: b), label: "D", silent: true)
        let e = add(kind: .midpoint(a: b, b: c), label: "E", silent: true)
        let perp1 = add(kind: .perpendicular(line: ab, point: d), silent: true)
        let perp2 = add(kind: .perpendicular(line: bc, point: e), silent: true)
        if let i = index(of: perp1) {
            objects[i].style.dash = .dashed
            objects[i].style.color = .secondaryInk
        }
        if let i = index(of: perp2) {
            objects[i].style.dash = .dashed
            objects[i].style.color = .secondaryInk
        }

        // Draw the circle through A around the crossing.
        let o = add(kind: .intersection(a: perp1, b: perp2, index: 0), label: "O", silent: true)
        let circle = add(kind: .circle(center: o, through: a), silent: true)
        if let i = index(of: circle) {
            objects[i].style.color = .violet
            objects[i].style.lineWidth = 1.8
            objects[i].style.fillOpacity = 0.035
        }

        // Add the angle, length and coordinate cards, then caption the sketch.
        let ang = add(kind: .angle(a: a, vertex: b, c: c),
                      kindLabel: "ABC", silent: true)
        if let i = index(of: ang) {
            // The bisector points up-left here; keep the card to the right of B
            // so it does not cover the vertex or its label.
            objects[i].offset = Vec2(1.05, 0.15)
        }
        let dist = add(kind: .measurement(.length, refs: [ab]),
                       kindLabel: "m AB", silent: true)
        if let i = index(of: dist) {
            // Keep the length card clear of the angle card at B; both can be
            // dragged separately afterwards.
            objects[i].offset = Vec2(0, -1.15)
        }
        let coords = add(kind: .measurement(.coordinates, refs: [o]),
                         kindLabel: "O", silent: true)
        if let i = index(of: coords) {
            objects[i].offset = Vec2(0.6, 0.55)
        }
        let captionText = String(localized: "Drag A, B or C — the whole construction follows.")
        let caption = add(kind: .caption(captionText),
                          position: Vec2(-9.2, 7.4), silent: true)
        if let i = index(of: caption) {
            objects[i].style.color = .secondaryInk
            objects[i].showLabel = true
        }
    }
}
