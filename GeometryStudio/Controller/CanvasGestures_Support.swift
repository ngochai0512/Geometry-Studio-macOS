// Canvas gesture helpers: edit-state reset, marquee, handles, cursor and menus.

import AppKit
import SwiftUI

/// Drives pan-tool and Space-drag panning with an AppKit view over the canvas.
/// SwiftUI defers a Canvas redraw until a DragGesture ends, so live pan ticks
/// from the gesture callback leave the view frozen until mouse-up; this view
/// takes the mouse events directly, updates the viewport outside the gesture
/// and flushes the hosted view so the canvas renders every tick.
struct PanMouseTracker: NSViewRepresentable {
    var model: SketchModel
    var interaction: CanvasInteractionState

    /// Builds the tracking view that owns the pan mouse events.
    func makeNSView(context: Context) -> PanTrackingView {
        let view = PanTrackingView()
        view.model = model
        view.interaction = interaction
        return view
    }

    /// Keeps the model and interaction state current across view updates.
    func updateNSView(_ view: PanTrackingView, context: Context) {
        view.model = model
        view.interaction = interaction
    }

    /// Ends any pan still in progress when SwiftUI removes the canvas.
    static func dismantleNSView(_ view: PanTrackingView, coordinator: ()) {
        view.cancelPan()
    }
}

/// The AppKit view inside `PanMouseTracker`. It covers the canvas and takes
/// mouse events only while the pan tool is armed or Space is held; otherwise
/// it is transparent to hit testing so SwiftUI keeps every other gesture.
final class PanTrackingView: NSView {
    var model: SketchModel?
    var interaction: CanvasInteractionState?
    private var panActive = false
    private var panStartLocation: CGPoint = .zero
    private var panStartCenter: Vec2 = .zero

    /// Transparent: the SwiftUI canvas draws everything underneath.
    override var isOpaque: Bool {
        false
    }

    /// Takes pointer events only while panning is armed, so normal canvas
    /// gestures continue to reach SwiftUI the rest of the time.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        guard let model, bounds.contains(local),
              model.tool == .pan || model.spacePanning else {
            return nil
        }
        return self
    }

    /// Starts a pan even when the window is not yet key, so the first click
    /// over the canvas pans instead of only activating the window.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    /// Latches the pan start and consumes the press so no SwiftUI drag starts.
    override func mouseDown(with event: NSEvent) {
        guard let model, model.tool == .pan || model.spacePanning else {
            super.mouseDown(with: event)
            return
        }
        panActive = true
        panStartLocation = event.locationInWindow
        panStartCenter = model.viewport.center
        interaction?.isPanning = true
        interaction?.dragStartScreen = convert(event.locationInWindow, from: nil)
        interaction?.panStartCenter = panStartCenter
        NSCursor.closedHand.set()
    }

    /// Moves the viewport by the pointer travel since the press, using AppKit's
    /// upward y axis, and forces the hosted canvas to render this tick.
    override func mouseDragged(with event: NSEvent) {
        guard panActive, let model else {
            super.mouseDragged(with: event)
            return
        }
        let dx = event.locationInWindow.x - panStartLocation.x
        let dy = event.locationInWindow.y - panStartLocation.y
        model.updateViewport(
            center: panStartCenter - Vec2(dx / model.scaleX, dy / model.scaleY),
            scale: model.viewport.scale
        )
        flushDisplay()
    }

    /// Ends the pan and chooses the cursor for the current tool and pointer.
    override func mouseUp(with event: NSEvent) {
        guard panActive else {
            super.mouseUp(with: event)
            return
        }
        finishPan()
    }

    /// Releases a pan when the canvas leaves the view hierarchy.
    func cancelPan() {
        if panActive {
            panActive = false
            interaction?.isPanning = false
            interaction?.dragStartScreen = nil
            interaction?.panStartCenter = .zero
            NSCursor.arrow.set()
        }
    }

    /// Ends the pan and restores the hand or arrow cursor.
    private func finishPan() {
        panActive = false
        interaction?.isPanning = false
        interaction?.dragStartScreen = nil
        interaction?.panStartCenter = .zero
        if let model, (model.tool == .pan || model.spacePanning),
           model.isPointerOverCanvas {
            NSCursor.openHand.set()
        } else {
            NSCursor.arrow.set()
        }
        flushDisplay()
    }

    /// Forces the window's hosting view through layout and display right away,
    /// so SwiftUI commits the viewport change even inside AppKit's event loop.
    private func flushDisplay() {
        guard let content = window?.contentView else {
            return
        }
        content.needsLayout = true
        content.layoutSubtreeIfNeeded()
        content.needsDisplay = true
        content.displayIfNeeded()
    }
}

extension SketchCanvas {
    /// Clears every gesture-scoped editing field without touching the pan
    /// latch, cursor or gesture start, so a pan can begin from a clean slate.
    func clearDragEditState() {
        dragPointID = nil
        dragObjectID = nil
        dragObjectBasePositions = [:]
        dragObjectStartWorld = .zero
        lastMoveSnap = nil
        dragLabelID = nil
        dragLabelIsCaption = false
        dragCheckpointed = false
        didMove = false
        pressHitID = nil
        pressStartedAt = .distantPast
        holdReached = false
        holdSelectionDone = false
        dragNeedsHold = false
        lastSnapWorld = nil
        lastRotationDetent = nil
        marqueeStart = nil
        marqueeCurrent = nil
        hudScreen = nil
        selectionHandle = nil
        handleBasePositions = [:]
        dragPreviewStart = nil
        dragPreviewCurrent = nil
    }

    /// Builds the pinch-to-zoom gesture, which starts each pinch from the
    /// canvas's current scale and clamps the result to `GridMetrics`' tested range.
    func magnification(size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if magnifyBase == nil {
                    magnifyBase = model.viewport.scale
                }
                let scale = (magnifyBase ?? SketchMetrics.pixelsPerCentimetre) * value.magnification
                model.setZoom(scale)
            }
            .onEnded { _ in
                magnifyBase = nil
            }
    }

    /// Selects every visible object that lies inside the rectangle spanning the
    /// two screen corners: a point or anchor in the box, or a path crossing it.
    /// Shift adds the hits to the existing selection; a plain drag replaces it.
    func marqueeSelect(from: CGPoint, to: CGPoint, size: CGSize) {
        let a = model.worldPoint(CGPoint(x: min(from.x, to.x), y: min(from.y, to.y)), size: size)
        let b = model.worldPoint(CGPoint(x: max(from.x, to.x), y: max(from.y, to.y)), size: size)
        let rect = WorldRect(minX: min(a.x, b.x), minY: min(a.y, b.y),
                             maxX: max(a.x, b.x), maxY: max(a.y, b.y))
        var e = model.evaluator()
        var hits: [UUID] = []
        // Match the box against the point, path, angle legs and anchor of each
        // visible object.
        for object in model.objects where object.visible {
            let r = e.evaluate(object.id)
            if let p = r.point, rect.contains(p) {
                hits.append(object.id)
                continue
            }
            if let (a, v, c) = r.anglePoints,
               rect.contains(v) || rect.contains(a) || rect.contains(c)
               || EvalPath.segment(a, v).intersects(rect)
               || EvalPath.segment(v, c).intersects(rect) {
                hits.append(object.id)
                continue
            }
            if let path = r.path, path.intersects(rect) {
                hits.append(object.id)
                continue
            }
            if let anchor = r.anchor, rect.contains(anchor) {
                hits.append(object.id)
            }
        }
        // Fold the hits into the selection, honouring Shift, and report the count.
        // Touching one member selects its whole group.
        let expanded = model.expandedSelection(hits)
        if NSEvent.modifierFlags.contains(.shift) {
            for h in expanded where !model.selection.contains(h) {
                model.selection.append(h)
            }
        } else {
            model.selection = expanded
        }
        model.statusMessage = expanded.isEmpty ? "" : Strings.Status.selected(expanded.count)
    }

    /// Returns the selection-box handle within 9 points of a screen point, or
    /// nil when the point is over none or the selection has no box.
    /// The rotate stalk sits 20 points above the box; the four corners scale.
    func selectionHandleHit(_ point: CGPoint, size: CGSize) -> SelectionHandleKind? {
        guard let box = model.movableSelectionBounds() else {
            return nil
        }
        let a = model.screenPoint(Vec2(box.minX, box.minY), size: size)
        let b = model.screenPoint(Vec2(box.maxX, box.maxY), size: size)
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
                          width: abs(b.x - a.x), height: abs(b.y - a.y))
        let rotate = CGPoint(x: rect.midX, y: rect.minY - 20)
        if hypot(point.x - rotate.x, point.y - rotate.y) <= 9 {
            return .rotate
        }
        let corners = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY)
        ]
        for (index, corner) in corners.enumerated()
        where hypot(point.x - corner.x, point.y - corner.y) <= 9 {
            return .scale(corner: index)
        }
        return nil
    }

    /// Plays the haptic that marks a snap: the level-change tick for an angle
    /// guide, the lighter alignment tick otherwise.
    func playSnapHaptic(_ guides: [SmartGuide]) {
        if guides.contains(where: { $0.kind == .angle }) {
            Haptics.levelChange()
        } else {
            Haptics.alignment()
        }
    }

    /// Returns whether an object draws a label that can be dragged on its own:
    /// measurements, calculations, captions, angles, tables and parameters.
    func isLabelLike(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .measurement, .calculation, .caption, .angle, .parameter, .table:
            return true
        default:
            return false
        }
    }

    /// Returns whether a tool draws geometry from points clicked on the canvas,
    /// which gives it a preview and a crosshair.
    func isDrawingTool(_ tool: SketchTool) -> Bool {
        [.segment, .ray, .line, .circle, .polygon, .angle].contains(tool)
    }

    /// Returns whether a card moves by its stored `position` rather than by its
    /// label `offset`: captions and parameter cards do.
    func isPositionCard(_ object: SketchObject) -> Bool {
        switch object.kind {
        case .caption, .parameter:
            return true
        default:
            return false
        }
    }

    /// Returns whether an object is a transform result that evaluates to a
    /// point, so the canvas can drag it like a free point.
    func isTransformedPoint(_ object: SketchObject) -> Bool {
        if case .transformed = object.kind {
            return model.evaluated(object.id).point != nil
        }
        return false
    }
}

extension SketchCanvas {
    /// Sets the pointer for the current tool and whatever sits under it: a
    /// crosshair for drawing tools, an open hand over geometry, an arrow
    /// elsewhere. Panning manages its own open and closed hand, so this
    /// returns early while a pan is underway.
    func updateCursor(for hit: UUID?) {
        guard !isPanning else {
            return
        }
        if model.tool == .pan || model.spacePanning {
            NSCursor.openHand.set()
        } else if isDrawingTool(model.tool) {
            NSCursor.crosshair.set()
        } else if hit != nil {
            NSCursor.openHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }
}

extension SketchCanvas {
    /// Shows the object action menu at a double-click: editing, locking,
    /// visibility, layering, animation, tracing and deletion for that object.
    /// The menu pops up synchronously, so the targets it keeps alive stay alive
    /// until it closes.
    func showObjectMenu(for id: UUID) {
        guard let object = model.objectByID(id) else {
            return
        }
        // Act on the pressed object without dropping an existing multi-selection.
        if !model.selection.contains(id) {
            model.select(id)
        }
        let menu = NSMenu()
        var actions: [MenuAction] = []

        /// Adds a working item and keeps its target alive until the menu closes.
        func add(_ title: String, _ handler: @escaping () -> Void) {
            let action = MenuAction(handler)
            actions.append(action)
            let item = NSMenuItem(title: title,
                                  action: #selector(MenuAction.run),
                                  keyEquivalent: "")
            item.target = action
            menu.addItem(item)
        }

        let header = menu.addItem(withTitle: model.displayName(for: object),
                                  action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(.separator())

        // Offer the editor that suits this kind, when it has one.
        if !object.isLocked {
            switch object.kind {
            case .freePoint:
                add(String(localized: "Edit Coordinates…")) { beginCoordinateEditing(id) }
                add(String(localized: "Rename…")) { beginLabelEditing(id) }
            case .caption:
                add(String(localized: "Edit Text…")) { beginLabelEditing(id) }
            case .measurement, .calculation, .functionPlot, .graph, .table:
                break
            default:
                if model.labelAnchor(for: object) != nil {
                    add(String(localized: "Rename…")) { beginLabelEditing(id) }
                }
            }
        }

        add(object.isLocked
            ? String(localized: "Unlock")
            : String(localized: "Lock")) { model.toggleLockSelection() }
        if object.visible {
            add(String(localized: "Hide")) { model.hideSelection() }
        }
        add(String(localized: "Duplicate")) { model.duplicateSelection() }
        add(String(localized: "Bring to Front")) { model.bringSelectionToFront() }
        add(String(localized: "Send to Back")) { model.sendSelectionToBack() }
        if model.animatablePoint != nil {
            if model.animationPointID == nil {
                add(String(localized: "Animate")) { model.toggleAnimation() }
            } else {
                add(String(localized: "Pause Animation")) { model.toggleAnimation() }
            }
            add(model.tracedIDs.contains(id)
                ? String(localized: "Untrace")
                : String(localized: "Trace")) { model.toggleTrace() }
        }
        menu.addItem(.separator())
        add(String(localized: "Delete")) { model.deleteSelection() }

        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}
