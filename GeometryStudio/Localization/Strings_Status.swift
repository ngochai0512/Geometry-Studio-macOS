// Localized programmatic copy: status-bar messages set by model commands..

import Foundation

extension Strings {
    enum Status {
        static var allHiddenObjectsVisible: String {
            String(localized: "All hidden objects are visible again")
        }
        static var angleBisectorCreated: String { String(localized: "Angle bisector created") }
        static var angleMarked: String { String(localized: "Angle marked") }
        static func angleMarked(_ first: String, _ vertex: String, _ third: String) -> String {
            String(format: String(localized: "Angle marked: %@ %@ %@"), first, vertex, third)
        }
        static func animating(_ name: String) -> String {
            String(format: String(localized: "Animating %@ — choose Animate again to pause"), name)
        }
        static var animationForward: String { String(localized: "Animation forward") }
        static var animationPaused: String { String(localized: "Animation paused") }
        static var animationReverse: String { String(localized: "Animation reverse") }
        static var arcCreated: String { String(localized: "Arc created") }
        static var calculationAdded: String { String(localized: "Calculation added") }
        static var cancelled: String { String(localized: "Cancelled") }
        static func centerMarked(_ name: String) -> String {
            String(format: String(localized: "Center marked: %@"), name)
        }
        static var chooseADifferentSecondPoint: String {
            String(localized: "Choose a different second point")
        }
        static var chooseAValidInterval: String { String(localized: "Choose a valid interval") }
        static var chooseAValidStep: String { String(localized: "Choose a valid step") }
        static var chooseAValidX: String { String(localized: "Choose a valid x") }
        static var chooseDifferentPointsOnCircle: String {
            String(localized: "Choose two different points on the circle")
        }
        static var circleCreated: String { String(localized: "Circle created") }
        static var clickMoreVertices: String { String(localized: "Click more vertices") }
        static var colorsUpdated: String { String(localized: "Colors updated") }
        static func commonTangentsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld common tangent created"),
                         String(localized: "%lld common tangents created"))
        }
        static var copyFailed: String { String(localized: "Could not copy the selection") }
        static func couldNotExport(_ format: String) -> String {
            String(format: String(localized: "Could not prepare the %@ export"), format)
        }
        static func couldNotSave(_ name: String) -> String {
            String(format: String(localized: "Could not save %@"), name)
        }
        static var derivativePlotted: String { String(localized: "Derivative plotted") }
        static var enterPositiveRadius: String { String(localized: "Enter a radius greater than zero") }
        static func exported(_ name: String) -> String {
            String(format: String(localized: "Exported %@"), name)
        }
        static var expressionUnreadable: String { String(localized: "That expression could not be read") }
        static var functionPlotted: String { String(localized: "Function plotted") }
        static var graphStyleUpdated: String { String(localized: "Graph style updated") }
        static var integralShaded: String { String(localized: "Integral shaded") }
        static func intersectionsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld intersection created"),
                         String(localized: "%lld intersections created"))
        }
        static func intersectionsFound(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld intersection found"),
                         String(localized: "%lld intersections found"))
        }
        static var lockedObjectsCannotBeDeleted: String {
            String(localized: "Locked objects cannot be deleted")
        }
        static var lockedObjectsCannotBeHidden: String {
            String(localized: "Locked objects cannot be hidden")
        }
        static var locusConstructed: String { String(localized: "Locus constructed") }
        static var locusNeedsDriverAndTarget: String {
            String(localized: "A locus needs a point on a path plus the point it drives")
        }
        static var markACenterPointFirst: String { String(localized: "Mark a center point first") }
        static var markAnAngleFirst: String { String(localized: "Mark an angle first") }
        static var markARatioFirst: String { String(localized: "Mark a ratio first") }
        static var markAVectorFirst: String { String(localized: "Mark a vector first") }
        static var markedObjectsNeedLength: String {
            String(localized: "Both marked objects need a measurable length")
        }
        static var markMirrorOrSelectOne: String {
            String(localized: "Mark a mirror line, or select one with the other objects")
        }
        static var marksCleared: String { String(localized: "Marks cleared") }
        static func measurementsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld measurement created"),
                         String(localized: "%lld measurements created"))
        }
        static var midpointCreated: String { String(localized: "Midpoint created") }
        static func mirrorMarked(_ name: String) -> String {
            String(format: String(localized: "Mirror marked: %@"), name)
        }
        static var nameTheToolFirst: String { String(localized: "Name the tool first") }
        static var noIntersectionInView: String { String(localized: "No intersection in view") }
        static var noIntersectionsFoundInTheVisibleRange: String {
            String(localized: "No intersections found in the visible range")
        }
        static var noMarksToClear: String { String(localized: "No marks to clear") }
        static var noMeasurableObjectsAreSelected: String {
            String(localized: "No measurable objects are selected")
        }
        static var noRootsFoundInTheVisibleRange: String {
            String(localized: "No roots found in the visible range")
        }
        static var nothingToPaste: String { String(localized: "There are no copied objects") }
        static func objectsCopied(_ count: Int) -> String {
            countMessage(count, String(localized: "Copied %lld object"),
                         String(localized: "Copied %lld objects"))
        }
        static func objectsDeleted(_ count: Int) -> String {
            countMessage(count, String(localized: "Deleted %lld object"),
                         String(localized: "Deleted %lld objects"))
        }
        static func objectsDuplicated(_ count: Int) -> String {
            countMessage(count, String(localized: "Duplicated %lld object"),
                         String(localized: "Duplicated %lld objects"))
        }
        static func objectsGrouped(_ count: Int) -> String {
            String(format: String(localized: "Grouped %lld objects"), count)
        }
        static var objectsHidden: String { String(localized: "Objects hidden") }
        static var objectsLocked: String { String(localized: "Objects locked") }
        static func objectsPasted(_ count: Int) -> String {
            countMessage(count, String(localized: "Pasted %lld object"),
                         String(localized: "Pasted %lld objects"))
        }
        static func objectsTracing(_ count: Int) -> String {
            countMessage(count, String(localized: "Tracing %lld object"),
                         String(localized: "Tracing %lld objects"))
        }
        static func objectsUngrouped(_ count: Int) -> String {
            countMessage(count, String(localized: "Ungrouped %lld object"),
                         String(localized: "Ungrouped %lld objects"))
        }
        static var objectsUnlocked: String { String(localized: "Objects unlocked") }
        static var parallelCreated: String { String(localized: "Parallel created") }
        static func parameterCreated(_ name: String) -> String {
            String(format: String(localized: "Parameter %@ created"), name)
        }
        static var perpendicularBisectorCreated: String {
            String(localized: "Perpendicular bisector created")
        }
        static var perpendicularCreated: String { String(localized: "Perpendicular created") }
        static var pointAttachedToThePath: String { String(localized: "Point attached to the path") }
        static var pointCreated: String { String(localized: "Point created") }
        static var pointFallback: String { String(localized: "point") }
        static var pointShapeUpdated: String { String(localized: "Point shape updated") }
        static var polygonCloseHint: String { String(localized: "Press Return to close the polygon") }
        static var polygonCreated: String { String(localized: "Polygon created") }
        static var polygonNeedsThreePoints: String {
            String(localized: "A polygon needs at least three points")
        }
        static func printed(_ title: String) -> String {
            String(format: String(localized: "Printed %@"), title)
        }
        static var printingCancelled: String { String(localized: "Printing cancelled") }
        static var printingPreparationFailed: String {
            String(localized: "Could not prepare the sketch for printing")
        }
        static var radicalAxisCreated: String { String(localized: "Radical axis created") }
        static func ratioMarked(_ first: String, _ second: String) -> String {
            String(format: String(localized: "Ratio marked: %@ / %@"), first, second)
        }
        static func redoAction(_ action: String) -> String {
            String(format: String(localized: "Redo %@"), action)
        }
        static func rootsFound(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld root found"),
                         String(localized: "%lld roots found"))
        }
        static func scriptAdded(_ count: Int) -> String {
            countMessage(count, String(localized: "Script added %lld object"),
                         String(localized: "Script added %lld objects"))
        }
        static var scriptAlreadyBuilt: String { String(localized: "Script already built") }
        static var scriptHasNoStatements: String { String(localized: "Script has no statements") }
        static var segmentCreated: String { String(localized: "Segment created") }
        static var selectACenterPointFirst: String { String(localized: "Select a center point first") }
        static var selectACircle: String { String(localized: "Select a circle") }
        static var selectAConstructionFirst: String { String(localized: "Select a construction first") }
        static var selectAGroupToUngroup: String { String(localized: "Select a group to ungroup") }
        static var selectALineOrCircle: String { String(localized: "Select a line or circle") }
        static var selectAnArc: String { String(localized: "Select an arc") }
        static var selectAnglePoints: String {
            String(localized: "Select three points: first side, vertex, second side")
        }
        static var selectAnObjectToTrace: String { String(localized: "Select an object to trace") }
        static var selectAPathFirst: String { String(localized: "Select a path first") }
        static var selectAPathWithFiniteLength: String {
            String(localized: "Select a path with a finite length")
        }
        static var selectAPoint: String { String(localized: "Select a point") }
        static var selectAPointAndAStraightObject: String {
            String(localized: "Select a point and a straight object")
        }
        static var selectAPointOnAnObjectToAnimate: String {
            String(localized: "Select a point on an object to animate")
        }
        static var selectAPointOnAnObjectToStep: String {
            String(localized: "Select a point on an object to step")
        }
        static var selectAPointToMarkAsTheCenter: String {
            String(localized: "Select a point to mark as the center")
        }
        static var selectAPolygon: String { String(localized: "Select a polygon") }
        static var selectAPolygonOrCircle: String { String(localized: "Select a polygon or circle") }
        static var selectArcPointsInOrder: String {
            String(localized: "Select three points: start, through, end")
        }
        static var selectAStraightObject: String { String(localized: "Select a straight object") }
        static var selectAStraightObjectToMarkAsTheMirror: String {
            String(localized: "Select a straight object to mark as the mirror")
        }
        static var selectATailAndAHeadPoint: String { String(localized: "Select a tail and a head point") }
        static var selectAtLeastThreePoints: String { String(localized: "Select at least three points") }
        static var selectAtLeastTwoPoints: String { String(localized: "Select at least two points") }
        static var selectBisectorPoints: String {
            String(localized: "Select three points, with the vertex in the middle")
        }
        static var selectCenterAndCirclePoint: String {
            String(localized: "Select a center point and a point on the circle")
        }
        static var selectCircleAndTwoPoints: String {
            String(localized: "Select a circle and two points on it")
        }
        static func selected(_ count: Int) -> String {
            String(format: String(localized: "%lld selected"), count)
        }
        static var selectionDilated: String { String(localized: "Selection dilated") }
        static var selectionMovedToBack: String { String(localized: "Selection moved to the back") }
        static var selectionMovedToFront: String { String(localized: "Selection moved to the front") }
        static var selectionReflected: String { String(localized: "Selection reflected") }
        static var selectionRotated: String { String(localized: "Selection rotated") }
        static var selectionTranslated: String { String(localized: "Selection translated") }
        static var selectObjectsToCopy: String { String(localized: "Select objects to copy") }
        static var selectObjectsToDilate: String {
            String(localized: "Select objects to dilate after marking the center and ratio")
        }
        static var selectObjectsToDuplicate: String { String(localized: "Select objects to duplicate") }
        static var selectObjectsToGroup: String { String(localized: "Select at least two objects to group") }
        static var selectObjectsToMeasure: String { String(localized: "Select objects to measure") }
        static var selectObjectsToReflect: String {
            String(localized: "Select objects to reflect as well as the mirror")
        }
        static var selectObjectsToRotate: String {
            String(localized: "Select objects to rotate after marking the center and angle")
        }
        static var selectObjectsToTranslate: String {
            String(localized: "Select objects to translate after marking the vector")
        }
        static var selectOrPlotAFunctionFirst: String { String(localized: "Select or plot a function first") }
        static var selectPathPointAndMeasurement: String {
            String(localized: "Select a point on a path and a measurement")
        }
        static func selectPointsForTool(_ count: Int, _ name: String) -> String {
            countMessage(count, String(localized: "Select %lld point for %@"),
                         String(localized: "Select %lld points for %@"), name)
        }
        static var selectRatioLengths: String {
            String(localized: "Select the two objects whose lengths define the ratio")
        }
        static var selectTangentInputs: String {
            String(localized: "Select a point and a circle, or two circles")
        }
        static var selectTargetAfterDriver: String {
            String(localized: "Select the driven point after its driver")
        }
        static var selectThreePoints: String { String(localized: "Select three points") }
        static var selectTwoCircles: String { String(localized: "Select two circles") }
        static var selectTwoFunctionPlots: String { String(localized: "Select two function plots") }
        static var selectTwoPathsFirst: String { String(localized: "Select two paths first") }
        static var selectTwoPoints: String { String(localized: "Select two points") }
        static var selectTwoPointsOrASegmentFirst: String {
            String(localized: "Select two points or a segment first")
        }
        static var selectTwoSegments: String { String(localized: "Select two segments") }
        static var selectTwoVectors: String { String(localized: "Select two vectors") }
        static var selectVectorPoints: String { String(localized: "Select two points to mark the vector") }
        static func stepped(_ name: String) -> String {
            String(format: String(localized: "Stepped %@"), name)
        }
        static var tableAdded: String { String(localized: "Table added") }
        static var tangentPlotted: String { String(localized: "Tangent plotted") }
        static func tangentsCreated(_ count: Int) -> String {
            countMessage(count, String(localized: "%lld tangent created"),
                         String(localized: "%lld tangents created"))
        }
        static var thoseObjectsDoNotMeet: String { String(localized: "Those objects do not meet") }
        static var thosePointsAreCollinear: String { String(localized: "Those points are collinear") }
        static func toolApplied(_ name: String) -> String {
            String(format: String(localized: "Applied %@"), name)
        }
        static func toolCreated(_ name: String) -> String {
            String(format: String(localized: "Created tool %@"), name)
        }
        static var toolDeleted: String { String(localized: "Tool deleted") }
        static var toolNeedsConstructionStep: String {
            String(localized: "The tool needs a construction step")
        }
        static var toolNeedsPointInput: String { String(localized: "The tool needs a free point input") }
        static func toolNeedsPointInputs(_ name: String) -> String {
            String(format: String(localized: "%@ needs point inputs"), name)
        }
        static var tracesErased: String { String(localized: "Traces erased") }
        static var tracingOff: String { String(localized: "Tracing off") }
        static func undoAction(_ action: String) -> String {
            String(format: String(localized: "Undo %@"), action)
        }
        static var unlockThePointBeforeAnimatingIt: String {
            String(localized: "Unlock the point before animating it")
        }
        static var unlockThePointBeforeSteppingIt: String {
            String(localized: "Unlock the point before stepping it")
        }
        static var valueTableCreated: String { String(localized: "Value table created") }
        static var vectorCreated: String { String(localized: "Vector created") }
        static var vectorDifferenceCreated: String { String(localized: "Vector difference created") }
        static func vectorMarked(_ from: String, _ to: String) -> String {
            String(format: String(localized: "Vector marked: %@ → %@"), from, to)
        }
        static var vectorSumCreated: String { String(localized: "Vector sum created") }

        /// Formats a count message, choosing the singular template for one
        /// item and the plural template otherwise. The templates stay literal
        /// in the entries above so the String Catalog scan still finds them.
        private static func countMessage(_ count: Int,
                                         _ singular: String,
                                         _ plural: String) -> String {
            String(format: count == 1 ? singular : plural, count)
        }

        /// Formats a count message that names an object after the count.
        private static func countMessage(_ count: Int,
                                         _ singular: String,
                                         _ plural: String,
                                         _ name: String) -> String {
            String(format: count == 1 ? singular : plural, count, name)
        }
    }
}
