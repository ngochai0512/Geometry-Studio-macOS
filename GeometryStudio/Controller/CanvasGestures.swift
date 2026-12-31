// Canvas pointer input: clicks, drags, marquee, handles and haptics.

import SwiftUI
import AppKit

/// Custom haptics are deliberately narrow, following Apple's playing-haptics
/// guidance: alignment for snapping to guides/grid, level change for discrete
/// detents. Visual feedback always accompanies them. Settings can turn them off.
enum Haptics {
    /// Plays the alignment tick that marks a snap to a guide, the grid or a point.
    static func alignment() {
        guard AppPreferences.hapticsEnabled() else {
            return
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// Plays the heavier level-change tick for a discrete detent, such as an angle snap.
    static func levelChange() {
        guard AppPreferences.hapticsEnabled() else {
            return
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }
}

/// A menu item target that runs a closure. `NSMenuItem` does not retain its
/// target, so the menu builder keeps these alive while the menu is open.
final class MenuAction: NSObject {
    private let handler: () -> Void

    /// Stores the work an item runs when it is chosen.
    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    /// Runs the stored work.
    @objc func run() {
        handler()
    }
}

extension SketchCanvas {

    // MARK: gestures

    /// Handles every canvas drag: panning, moving points or objects, scaling
    /// and rotating, label drags, marquee selection and drawing previews.
    /// A zero minimum distance lets the press itself decide which one starts.
    func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                // Pan the view instead of editing when Pan is armed or Space is
                // held. A gesture that begins as a pan stays a pan for its whole
                // duration, so releasing Space mid-drag cannot move an object.
                if model.tool == .pan || isPanning
                    || (model.spacePanning && dragStartScreen == nil) {
                    if !isPanning {
                        clearDragEditState()
                        isPanning = true
                        dragStartScreen = value.startLocation
                        panStartCenter = model.viewport.center
                        NSCursor.closedHand.set()
                    }
                    let dx = value.location.x - value.startLocation.x
                    let dy = value.location.y - value.startLocation.y
                    // Panning writes only the live viewport: no document change
                    // is published, so the inspector and toolbar stay still.
                    model.updateViewport(center: panStartCenter - Vec2(
                        dx / model.scaleX,
                        -dy / model.scaleY
                    ), scale: model.viewport.scale)
                    return
                }

                let world = model.worldPoint(value.startLocation, size: size)
                let current = model.worldPoint(value.location, size: size)
                // Resolve what the press grabbed, once, from the start location.
                if dragStartScreen == nil {
                    dragStartScreen = value.startLocation
                    dragCheckpointed = false
                    didMove = false
                    holdReached = false
                    holdSelectionDone = false
                    pressStartedAt = Date()
                    dragNeedsHold = false

                    if model.tool == .select {
                        // Hit-test at 9 points of screen slop, converted to world units.
                        let tol = 9 / model.settings.scale
                        let hit = model.hitTest(world, tolerance: tol)
                        let hitObject = hit.flatMap { model.objectByID($0) }
                        // A point wins over its own label and over a bounding-box
                        // handle: a label can sit on the point, and on an
                        // axis-aligned segment the corner handles sit on the
                        // endpoints, where scaling would move both.
                        if let hit, let hitObject,
                           hitObject.isPointLike || isTransformedPoint(hitObject),
                           !hitObject.isLocked,
                           model.groupID(for: hit) == nil {
                            pressHitID = hit
                            dragNeedsHold = !model.selection.contains(hit)
                            dragPointID = model.beginDrag(at: world, tolerance: tol)
                        } else if let labelHit = model.hitTestLabel(world, tolerance: tol),
                                  let object = model.objectByID(labelHit) {
                            // Labels and captions drag on their own only when no
                            // point is under the pointer.
                            pressHitID = labelHit
                            dragNeedsHold = !model.selection.contains(labelHit)
                            dragLabelID = labelHit
                            dragLabelBaseOffset = object.offset
                            dragLabelBasePosition = object.position ?? .zero
                            dragLabelIsCaption = isPositionCard(object)
                        } else if let handle = selectionHandleHit(value.startLocation, size: size) {
                            // Grab a corner handle to scale, or the stalk above to rotate.
                            selectionHandle = handle
                            handleBasePositions = model.movableSelectionPositions()
                            handleCenter = model.movableSelectionBounds()?.center ?? .zero
                            handleStartVector = model.worldPoint(value.startLocation, size: size) - handleCenter
                            lastRotationDetent = nil
                            pressHitID = nil
                            dragNeedsHold = false
                        } else if let hit, let object = hitObject {
                            // Grab the object itself, moving whatever the drag supports.
                            // A card press is already claimed above by dragLabelID, so
                            // reaching here with a label-like object means the press
                            // is on its body: move an angle as a whole, otherwise
                            // fall back to its label.
                            pressHitID = hit
                            dragNeedsHold = !model.selection.contains(hit)
                            if (object.isPointLike || isTransformedPoint(object)),
                               model.groupID(for: hit) == nil {
                                dragPointID = model.beginDrag(at: world, tolerance: tol)
                            } else if isLabelLike(object) && !model.canMoveObject(hit) {
                                dragLabelID = hit
                                dragLabelBaseOffset = object.offset
                                dragLabelBasePosition = object.position ?? .zero
                                dragLabelIsCaption = isPositionCard(object)
                            } else if isLabelLike(object) && model.hitTestLabel(world, tolerance: tol) == hit {
                                dragLabelID = hit
                                dragLabelBaseOffset = object.offset
                                dragLabelBasePosition = object.position ?? .zero
                                dragLabelIsCaption = isPositionCard(object)
                            } else {
                                let movingIDs = model.selection.contains(hit)
                                    ? model.selection
                                    : model.expandedSelection([hit])
                                let positions = model.canMoveObject(hit)
                                    ? model.movablePositions(for: movingIDs)
                                    : [:]
                                if !positions.isEmpty {
                                    dragObjectID = hit
                                    dragObjectBasePositions = positions
                                    dragObjectStartWorld = world
                                    lastMoveSnap = nil
                                }
                            }
                        } else {
                            // Empty space arms a marquee instead of a move.
                            pressHitID = nil
                            dragNeedsHold = false
                            marqueeStart = value.startLocation
                            marqueeCurrent = value.startLocation
                        }
                    } else if isDrawingTool(model.tool) {
                        // A drawing tool records where its preview began.
                        dragPreviewStart = world
                        dragPreviewCurrent = current
                    }
                }

                if isDrawingTool(model.tool), let start = dragPreviewStart {
                    // Snap the preview end, ticking only when it reaches a new target.
                    dragPreviewCurrent = current
                    let preview = model.smartSnappedPoint(
                        current,
                        tolerance: 9 / model.settings.scale,
                        anchor: start
                    )
                    if preview.point.distance(to: current) > 1e-6,
                       lastSnapWorld != preview.point {
                        lastSnapWorld = preview.point
                        playSnapHaptic(preview.guides)
                    }
                }

                // Two points of travel make this a drag rather than a click.
                if abs(value.translation.width) + abs(value.translation.height) > 2 {
                    didMove = true
                }

                if let handle = selectionHandle, didMove {
                    // Record one checkpoint for the whole handle gesture.
                    if !dragCheckpointed {
                        model.checkpoint(handle == .rotate
                                            ? Strings.Undo.rotateSelection
                                            : Strings.Undo.scaleSelection)
                        dragCheckpointed = true
                    }
                    let vector = current - handleCenter
                    // Rotate about the box centre, or scale from it by pointer distance.
                    switch handle {
                    case .rotate:
                        let rotation = vector.angle - handleStartVector.angle
                        let detent = Int((rotation / (Double.pi / 12)).rounded())
                        if let previous = lastRotationDetent, previous != detent {
                            Haptics.levelChange()
                        }
                        lastRotationDetent = detent
                        model.applyMovableSelection(handleBasePositions,
                                                    around: handleCenter,
                                                    scale: 1,
                                                    rotation: rotation)
                    case .scale:
                        let factor = vector.length / max(handleStartVector.length, 1e-6)
                        model.applyMovableSelection(handleBasePositions,
                                                    around: handleCenter,
                                                    scale: factor,
                                                    rotation: 0)
                    }
                    return
                }

                if model.tool == .select, selectionHandle == nil, dragNeedsHold {
                    // Press-and-hold past holdToDragDelay (0.16 s) selects and drags the item.
                    if !holdReached, Date().timeIntervalSince(pressStartedAt) >= holdToDragDelay {
                        holdReached = true
                        if !holdSelectionDone,
                           let id = dragPointID ?? dragObjectID ?? dragLabelID ?? pressHitID {
                            model.select(id, additive: NSEvent.modifierFlags.contains(.shift))
                            holdSelectionDone = true
                        }
                    }
                    guard holdReached else {
                        return
                    }
                }

                if let id = dragPointID, didMove {
                    // One undo entry per gesture, named after the point.
                    if !dragCheckpointed {
                        let label = model.objectByID(id)?.label ?? ""
                        model.checkpoint(label.isEmpty
                                            ? Strings.Undo.movePoint
                                            : Strings.Undo.move(label))
                        dragCheckpointed = true
                    }
                    let tolerance = 9 / model.settings.scale
                    let applied = model.dragPoint(id, to: current, smartTolerance: tolerance)
                    hudScreen = value.location
                    if let applied, applied.distance(to: current) > 1e-6,
                       lastSnapWorld != applied {
                        lastSnapWorld = applied
                        Haptics.alignment()
                    }
                } else if let id = dragObjectID, didMove {
                    // One undo entry per gesture, named after the primary object.
                    if !dragCheckpointed {
                        let name = model.objectByID(id).map { model.displayName(for: $0) } ?? ""
                        model.checkpoint(name.isEmpty
                                            ? Strings.Undo.moveObject
                                            : Strings.Undo.move(name))
                        dragCheckpointed = true
                    }
                    let rawDelta = current - dragObjectStartWorld
                    var delta = rawDelta
                    // Snap both ends of the drag so the move follows the grid exactly.
                    if model.settings.snap {
                        let snappedDelta = model.snapped(current) - model.snapped(dragObjectStartWorld)
                        if lastMoveSnap != snappedDelta {
                            lastMoveSnap = snappedDelta
                            if snappedDelta.distance(to: rawDelta) > 1e-9 {
                                Haptics.alignment()
                            }
                        }
                        delta = snappedDelta
                    }
                    model.translateMovablePoints(dragObjectBasePositions, by: delta)
                } else if let id = dragLabelID, didMove {
                    // Convert the screen travel to world units, flipped for the canvas y axis.
                    if !dragCheckpointed {
                        model.checkpoint(String(localized: "Move Label"))
                        dragCheckpointed = true
                    }
                    let total = Vec2((value.location.x - value.startLocation.x) / model.settings.scale,
                                     -(value.location.y - value.startLocation.y) / model.settings.scale)
                    if dragLabelIsCaption {
                        model.setCaptionPosition(id, dragLabelBasePosition + total)
                    } else {
                        model.setLabelOffset(id, dragLabelBaseOffset + total)
                    }
                } else if marqueeStart != nil, didMove {
                    // Track the marquee's far corner.
                    marqueeCurrent = value.location
                }
            }
            .onEnded { value in
                // Reset every gesture-scoped field, whichever path the drag took.
                defer {
                    if isPanning {
                        isPanning = false
                        if model.tool == .pan || model.spacePanning, model.isPointerOverCanvas {
                            NSCursor.openHand.set()
                        } else {
                            NSCursor.arrow.set()
                        }
                    }
                    dragStartScreen = nil
                    panStartCenter = .zero
                    clearDragEditState()
                    if model.tool != .pan, !model.spacePanning {
                        model.clearSmartGuides()
                    }
                }
                if isPanning || model.tool == .pan || model.spacePanning {
                    // A pan ends here; no object is created.
                    return
                }
                let start = model.worldPoint(value.startLocation, size: size)
                let end = model.worldPoint(value.location, size: size)
                let tol = 9 / model.settings.scale

                if model.tool == .select {
                    // Select tool: finish a handle drag, a marquee, or a plain click.
                    if selectionHandle != nil {
                        return
                    }
                    if dragCheckpointed, dragPointID != nil || dragObjectID != nil || dragLabelID != nil {
                        return
                    }
                    if didMove, let ms = marqueeStart, let mc = marqueeCurrent {
                        // Apply the marquee rectangle to the selection.
                        marqueeSelect(from: ms, to: mc, size: size)
                        return
                    }
                    let shift = NSEvent.modifierFlags.contains(.shift)
                    // A click selects the pressed object, or clears on empty space.
                    if let hit = pressHitID {
                        model.select(hit, additive: shift)
                    } else {
                        model.clearSelection()
                    }
                    let clickCount = NSApp.currentEvent?.clickCount ?? 1
                    // Double-click opens the object's action menu.
                    if !didMove, clickCount >= 2,
                       let id = pressHitID ?? model.hitTest(end, tolerance: tol) {
                        showObjectMenu(for: id)
                    }
                    return
                }

                if model.tool != .pan,
                   [.point, .segment, .ray, .line, .circle, .polygon, .angle].contains(model.tool) {
                    // Match the anchor the click will use, and stay quiet when
                    // the hover already announced this same snap target.
                    let preview = model.smartSnappedPoint(start, tolerance: tol,
                                                          anchor: model.draftAnchor)
                    if preview.point.distance(to: start) > 1e-6 || !preview.guides.isEmpty {
                        if lastSnapWorld != preview.point {
                            playSnapHaptic(preview.guides)
                        }
                        lastSnapWorld = preview.point
                    }
                }

                if didMove {
                    // A drag with a segment, ray or line tool draws between its two ends.
                    if [.segment, .ray, .line].contains(model.tool) {
                        let tool = model.tool
                        model.perform(String(format: String(localized: "Draw %@"), tool.title)) {
                            model.draft = []
                            let a = model.ensurePoint(at: start, tolerance: tol)
                            var e = model.evaluator()
                            let anchor = e.evaluate(a).point
                            let b = model.ensurePoint(at: end, tolerance: tol, anchor: anchor)
                            guard a != b else {
                                return
                            }
                            let kind: ObjectKind = tool == .segment ? .segment(a: a, b: b)
                                : tool == .ray ? .ray(a: a, b: b) : .line(a: a, b: b)
                            var object = model.makeObject(kind: kind)
                            object.order = (model.objects.map(\.order).max() ?? 0) + 1
                            model.objects.append(object)
                            model.selection = [object.id]
                            model.statusMessage = String(format: String(localized: "%@ created"), tool.title)
                        }
                        return
                    }
                    if model.tool == .circle {
                        // Centre at the press, radius out to the release point.
                        model.perform(String(localized: "Draw Circle")) {
                            model.draft = []
                            let center = model.ensurePoint(at: start, tolerance: tol)
                            var e = model.evaluator()
                            let anchor = e.evaluate(center).point
                            let edge = model.ensurePoint(at: end, tolerance: tol, anchor: anchor)
                            guard center != edge else {
                                return
                            }
                            var object = model.makeObject(kind: .circle(center: center, through: edge))
                            object.order = (model.objects.map(\.order).max() ?? 0) + 1
                            model.objects.append(object)
                            model.selection = [object.id]
                            model.statusMessage = Strings.Status.circleCreated
                        }
                        return
                    }
                }

                let now = Date()
                // A second click within 0.3 s closes a polygon of three or more vertices.
                if model.tool == .polygon && now.timeIntervalSince(lastClickAt) < 0.3 && model.draft.count >= 3 {
                    model.finishPolygon()
                    lastClickAt = .distantPast
                    return
                }
                lastClickAt = now

                if model.tool == .text {
                    // Text asks for a caption; every other tool places its own point.
                    onTextAt(start)
                } else {
                    model.clickCanvas(at: start, tolerance: tol,
                                      additive: NSEvent.modifierFlags.contains(.shift))
                }
            }
    }
}
