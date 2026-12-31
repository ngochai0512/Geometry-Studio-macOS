// Localized programmatic copy: undo action names shown in menus and history..

import Foundation

extension Strings {
    enum Undo {
        static var bringToFront: String { String(localized: "Bring to Front") }
        static var changeAngleMarker: String { String(localized: "Change Angle Marker") }
        static var changeArcFill: String { String(localized: "Change Arc Fill") }
        static var changeColor: String { String(localized: "Change Color") }
        static var changeDash: String { String(localized: "Change Dash") }
        static var changeFill: String { String(localized: "Change Fill") }
        static var changeLineWidth: String { String(localized: "Change Line Width") }
        static var changePointShape: String { String(localized: "Change Point Shape") }
        static var changePointSize: String { String(localized: "Change Point Size") }
        static var changeTickMarks: String { String(localized: "Change Tick Marks") }
        static var constructVectorDifference: String { String(localized: "Construct Vector Difference") }
        static var constructVectorSum: String { String(localized: "Construct Vector Sum") }
        static var defaultAction: String { String(localized: "Change") }
        static func delete(_ count: Int) -> String {
            count == 1
                ? deleteObject
                : String(format: String(localized: "Delete %lld Objects"), count)
        }
        static var deleteObject: String { String(localized: "Delete Object") }
        static var duplicateObjects: String { String(localized: "Duplicate Objects") }
        static func hide(_ count: Int) -> String {
            count == 1
                ? hideObject
                : String(format: String(localized: "Hide %lld Objects"), count)
        }
        static var hideObject: String { String(localized: "Hide Object") }
        static var lockObjects: String { String(localized: "Lock Objects") }
        static func move(_ name: String) -> String {
            String(format: String(localized: "Move %@"), name)
        }
        static var moveObject: String { String(localized: "Move Object") }
        static var movePoint: String { String(localized: "Move Point") }
        static var pasteInPlace: String { String(localized: "Paste in Place") }
        static var pasteObjects: String { String(localized: "Paste Objects") }
        static var rotateSelection: String { String(localized: "Rotate Selection") }
        static var scaleSelection: String { String(localized: "Scale Selection") }
        static var sendToBack: String { String(localized: "Send to Back") }
        static var unlockObjects: String { String(localized: "Unlock Objects") }
    }
}
