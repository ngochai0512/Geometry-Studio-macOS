// Hit testing and label bounds for pointer selection.


import AppKit
import Foundation

extension SketchModel {

    // MARK: hit testing

    /// The topmost visible object within `tolerance` of a world point, or nil. Tests
    /// points, then angle bodies, then paths, fills and plots (9 screen points),
    /// then parameter cards and text boxes in draw order. The tolerance is never
    /// below 0.03 world units.
    func hitTest(_ p: Vec2, tolerance: Double) -> UUID? {
        let tol = max(tolerance, 0.03)
        var e = evaluator()
        // The shared index narrows the scan once it holds an extent for every
        // object; nil means this revision has none yet, so nothing is skipped.
        // The query box covers the widest phase tolerance below.
        let nearby = e.nearbyIDs(around: p, tolerance: tol + 0.1)
        var best: (UUID, Double)?
        // Points first.
        for object in objects.reversed() where object.visible {
            if let nearby, !nearby.contains(object.id) {
                continue
            }
            if let pt = e.evaluate(object.id).point {
                let d = pt.distance(to: p)
                if d <= tol + 0.04 {
                    if best == nil || d < best!.1 {
                        best = (object.id, d)
                    }
                }
            }
        }
        if let best {
            return best.0
        }
        // Angle bodies next, so dragging the marker moves the whole angle
        // instead of falling through to a card or an underlying segment.
        // Legs win over the vertex disc; the disc keeps a small marker grabbable.
        for object in objects.reversed() where object.visible {
            if let nearby, !nearby.contains(object.id) {
                continue
            }
            guard case .angle = object.kind else {
                continue
            }
            let result = e.evaluate(object.id)
            guard let (a, v, c) = result.anglePoints else {
                continue
            }
            if EvalPath.segment(a, v).distance(to: p) <= tol {
                return object.id
            }
            if EvalPath.segment(v, c).distance(to: p) <= tol {
                return object.id
            }
            if p.distance(to: v) <= tol + 0.1 {
                return object.id
            }
        }
        // Paths.
        for object in objects.reversed() where object.visible {
            if let nearby, !nearby.contains(object.id) {
                continue
            }
            if case .functionPlot(let expression) = object.kind {
                if var parser = Expression(expression) {
                    parser.usePlotUnits()
                    if let y = parser.evaluate(x: p.x), abs(y - p.y) * settings.scale <= 9 {
                        return object.id
                    }
                }
                continue
            }
            if let path = e.evaluate(object.id).path {
                if path.distance(to: p) <= tol {
                    return object.id
                }
                // A polygon interior is a target too; the winding-number rule
                // decides.
                if path.contains(p) {
                    return object.id
                }
            }
            if let fill = e.evaluate(object.id).fill, fill.contains(p) {
                return object.id
            }
        }
        // Parameter cards are rectangles around a numeric value.
        for object in objects.sorted(by: { $0.order < $1.order }).reversed()
        where object.visible && object.showLabel {
            guard case .parameter = object.kind else {
                continue
            }
            let center = object.position ?? .zero
            let halfWidth = 64 / settings.scale
            let halfHeight = 19 / settings.scale
            let rect = WorldRect(minX: center.x - halfWidth, minY: center.y - halfHeight,
                                 maxX: center.x + halfWidth, maxY: center.y + halfHeight)
            if rect.contains(p) {
                return object.id
            }
        }
        // Measurement / caption boxes.
        let textOrder = objects.sorted { $0.order < $1.order }
        for object in textOrder.reversed() where object.visible && object.showLabel {
            if case .parameter = object.kind {
                continue
            }
            let r = e.evaluate(object.id)
            guard let text = r.text, let anchor = r.anchor else {
                continue
            }
            let base = textBounds(text: text, anchor: anchor)
            var isCaption = false
            if case .caption = object.kind {
                isCaption = true
            }
            if isCaption {
                if base.inset(-0.1).contains(p) {
                    return object.id
                }
                continue
            }
            // The drawing pass nudges overlapping cards downward. Check the
            // same possible positions so a visible card stays clickable.
            var rect = base
            for _ in 0...12 {
                if rect.inset(-0.05).contains(p) {
                    return object.id
                }
                let step = rect.height + 4 / settings.scale
                rect = WorldRect(minX: rect.minX, minY: rect.minY - step,
                                 maxX: rect.maxX, maxY: rect.maxY - step)
            }
        }
        return nil
    }

    /// The world rectangle a 12-point medium label occupies at `anchor`: the
    /// measured string plus its 14 × 8 point padding, divided by `settings.scale`.
    func textBounds(text: String, anchor: Vec2) -> WorldRect {
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let size = (text as NSString).size(withAttributes: [.font: font])
        let w = (size.width + 14) / settings.scale
        let h = (size.height + 8) / settings.scale
        return WorldRect(minX: anchor.x, minY: anchor.y, maxX: anchor.x + w, maxY: anchor.y + h)
    }

}
