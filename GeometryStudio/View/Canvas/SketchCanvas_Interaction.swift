// Canvas interaction-state accessors used by the gestures and drawing code.

import CoreGraphics
import Foundation
import SwiftUI

extension SketchCanvas {
    var dragStartScreen: CGPoint? {
        get { interaction.dragStartScreen }
        nonmutating set { interaction.dragStartScreen = newValue }
    }
    var panStartCenter: Vec2 {
        get { interaction.panStartCenter }
        nonmutating set { interaction.panStartCenter = newValue }
    }
    var isPanning: Bool {
        get { interaction.isPanning }
        nonmutating set { interaction.isPanning = newValue }
    }
    var dragPointID: UUID? {
        get { interaction.dragPointID }
        nonmutating set { interaction.dragPointID = newValue }
    }
    var dragObjectID: UUID? {
        get { interaction.dragObjectID }
        nonmutating set { interaction.dragObjectID = newValue }
    }
    var dragObjectBasePositions: [UUID: Vec2] {
        get { interaction.dragObjectBasePositions }
        nonmutating set { interaction.dragObjectBasePositions = newValue }
    }
    var dragObjectStartWorld: Vec2 {
        get { interaction.dragObjectStartWorld }
        nonmutating set { interaction.dragObjectStartWorld = newValue }
    }
    var lastMoveSnap: Vec2? {
        get { interaction.lastMoveSnap }
        nonmutating set { interaction.lastMoveSnap = newValue }
    }
    var dragLabelID: UUID? {
        get { interaction.dragLabelID }
        nonmutating set { interaction.dragLabelID = newValue }
    }
    var dragLabelBaseOffset: Vec2 {
        get { interaction.dragLabelBaseOffset }
        nonmutating set { interaction.dragLabelBaseOffset = newValue }
    }
    var dragLabelBasePosition: Vec2 {
        get { interaction.dragLabelBasePosition }
        nonmutating set { interaction.dragLabelBasePosition = newValue }
    }
    var dragLabelIsCaption: Bool {
        get { interaction.dragLabelIsCaption }
        nonmutating set { interaction.dragLabelIsCaption = newValue }
    }
    var dragCheckpointed: Bool {
        get { interaction.dragCheckpointed }
        nonmutating set { interaction.dragCheckpointed = newValue }
    }
    var didMove: Bool {
        get { interaction.didMove }
        nonmutating set { interaction.didMove = newValue }
    }
    var pressHitID: UUID? {
        get { interaction.pressHitID }
        nonmutating set { interaction.pressHitID = newValue }
    }
    var pressStartedAt: Date {
        get { interaction.pressStartedAt }
        nonmutating set { interaction.pressStartedAt = newValue }
    }
    var holdReached: Bool {
        get { interaction.holdReached }
        nonmutating set { interaction.holdReached = newValue }
    }
    var holdSelectionDone: Bool {
        get { interaction.holdSelectionDone }
        nonmutating set { interaction.holdSelectionDone = newValue }
    }
    var lastSnapWorld: Vec2? {
        get { interaction.lastSnapWorld }
        nonmutating set { interaction.lastSnapWorld = newValue }
    }
    var lastRotationDetent: Int? {
        get { interaction.lastRotationDetent }
        nonmutating set { interaction.lastRotationDetent = newValue }
    }
    var marqueeStart: CGPoint? {
        get { interaction.marqueeStart }
        nonmutating set { interaction.marqueeStart = newValue }
    }
    var marqueeCurrent: CGPoint? {
        get { interaction.marqueeCurrent }
        nonmutating set { interaction.marqueeCurrent = newValue }
    }
    var magnifyBase: Double? {
        get { interaction.magnifyBase }
        nonmutating set { interaction.magnifyBase = newValue }
    }
    var lastClickAt: Date {
        get { interaction.lastClickAt }
        nonmutating set { interaction.lastClickAt = newValue }
    }
    var dragPreviewStart: Vec2? {
        get { interaction.dragPreviewStart }
        nonmutating set { interaction.dragPreviewStart = newValue }
    }
    var dragPreviewCurrent: Vec2? {
        get { interaction.dragPreviewCurrent }
        nonmutating set { interaction.dragPreviewCurrent = newValue }
    }
    var hoveredObjectID: UUID? {
        get { interaction.hoveredObjectID }
        nonmutating set { interaction.hoveredObjectID = newValue }
    }
    var dragNeedsHold: Bool {
        get { interaction.dragNeedsHold }
        nonmutating set { interaction.dragNeedsHold = newValue }
    }
    var hudScreen: CGPoint? {
        get { interaction.hudScreen }
        nonmutating set { interaction.hudScreen = newValue }
    }
    var selectionHandle: SelectionHandleKind? {
        get { interaction.selectionHandle }
        nonmutating set { interaction.selectionHandle = newValue }
    }
    var handleBasePositions: [UUID: Vec2] {
        get { interaction.handleBasePositions }
        nonmutating set { interaction.handleBasePositions = newValue }
    }
    var handleCenter: Vec2 {
        get { interaction.handleCenter }
        nonmutating set { interaction.handleCenter = newValue }
    }
    var handleStartVector: Vec2 {
        get { interaction.handleStartVector }
        nonmutating set { interaction.handleStartVector = newValue }
    }
}
