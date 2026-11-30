// Animation along a path, tracing and locus construction.

import SwiftUI

/// Playback constants shared by the clock, the inspector and the menu.
enum AnimationMetrics {
    /// One 60 Hz tick at normal speed.
    static let circleStep = 0.022
    static let pathStep = 0.0045
    static let minimumSpeed = 0.25
    static let maximumSpeed = 4.0
    static let speedChoices: [Double] = [0.25, 0.5, 1, 2, 4]

    static func speedTitle(_ speed: Double) -> String {
        speed == speed.rounded() ? "\(Int(speed))×" : "\(speed)×"
    }
}

extension SketchModel {

    // MARK: animation, trace and locus

    /// The point an animation can move: a selected point on a path, or the
    /// first point-on-path parent of a selected dependent object.
    var animatablePoint: UUID? {
        for id in selection {
            if case .pointOnPath = objectByID(id)?.kind {
                return id
            }
        }
        for id in selection {
            var current = objectByID(id)
            var hops = 0
            while let object = current, hops < 24 {
                if case .pointOnPath = object.kind {
                    return object.id
                }
                current = parents(of: object).first.flatMap { objectByID($0) }
                hops += 1
            }
        }
        return nil
    }

    func toggleAnimation() {
        if animationPointID != nil {
            stopAnimationClock()
            animationPointID = nil
            statusMessage = "Animation paused"
            return
        }
        guard let id = animatablePoint else {
            statusMessage = "Select a point on an object to animate"
            return
        }
        if objectByID(id)?.isLocked == true {
            statusMessage = "Unlock the point before animating it"
            return
        }
        animationPointID = id
        startAnimationClock()
        statusMessage = "Animating \(objectByID(id)?.label ?? "point") — choose Animate again to pause"
    }

    /// Moves the animated point one step at the current speed and direction.
    /// Returns false when the point can no longer move, so the clock can stop.
    @discardableResult
    func advance(pointID id: UUID) -> Bool {
        var e = evaluator()
        guard let i = index(of: id),
              !objects[i].isLocked,
              case .pointOnPath(let parent, let param) = objects[i].kind,
              let path = e.path(parent) else {
            return false
        }
        let speed = min(max(animationSpeed, AnimationMetrics.minimumSpeed),
                        AnimationMetrics.maximumSpeed)
        let direction: Double = animationDirection >= 0 ? 1 : -1
        var next = param
        if case .circle = path {
            next = (param + AnimationMetrics.circleStep * speed * direction)
                .truncatingRemainder(dividingBy: 2 * .pi)
            if next < 0 {
                next += 2 * .pi
            }
        } else {
            next = param + AnimationMetrics.pathStep * speed * direction
            if next > 1 {
                next = 1
                animationDirection = -1
            }
            if next < 0 {
                next = 0
                animationDirection = 1
            }
        }
        objects[i].kind = .pointOnPath(path: parent, param: next)
        recordTraceSamples()
        return true
    }

    /// One tick of the playback clock. Points on straight objects move back and
    /// forth; points on circles keep going round.
    func advanceAnimation() {
        guard let id = animationPointID else {
            return
        }
        if !advance(pointID: id) {
            stopAnimationClock()
            animationPointID = nil
        }
    }

    /// Advances one step without starting the clock.
    func stepAnimation() {
        if animationPointID != nil {
            advanceAnimation()
            return
        }
        guard let id = animatablePoint else {
            statusMessage = "Select a point on an object to step"
            return
        }
        if objectByID(id)?.isLocked == true {
            statusMessage = "Unlock the point before stepping it"
            return
        }
        advance(pointID: id)
        statusMessage = "Stepped \(objectByID(id)?.label ?? "point")"
    }

    /// Flips the playback direction. Path animation also flips at each end.
    func reverseAnimation() {
        animationDirection = animationDirection >= 0 ? -1 : 1
        statusMessage = animationDirection > 0 ? "Animation forward" : "Animation reverse"
    }

    func toggleTrace() {
        guard !selection.isEmpty else {
            statusMessage = "Select an object to trace"
            return
        }
        if selection.allSatisfy({ tracedIDs.contains($0) }) {
            for id in selection {
                tracedIDs.remove(id)
            }
            statusMessage = "Tracing off"
        } else {
            for id in selection {
                tracedIDs.insert(id)
            }
            statusMessage = "Tracing \(selection.count) object\(selection.count == 1 ? "" : "s")"
        }
    }

    func eraseTraces() {
        tracePaths.removeAll()
        statusMessage = "Traces erased"
    }

    func recordTraceSamples() {
        guard !tracedIDs.isEmpty else {
            return
        }
        var e = evaluator()
        for id in tracedIDs {
            guard let p = e.evaluate(id).point else {
                continue
            }
            var points = tracePaths[id] ?? []
            if points.last?.distance(to: p) ?? .greatestFiniteMagnitude > 0.004 {
                points.append(p)
            }
            if points.count > 800 {
                points.removeFirst(points.count - 800)
            }
            tracePaths[id] = points
        }
    }

    /// A locus is the set of positions of a driven object as its driver
    /// varies over the driver's path (the Locus definition).
    func constructLocus() {
        let chosen = selection.compactMap { objectByID($0) }
        guard let driver = chosen.first(where: {
            if case .pointOnPath = $0.kind {
                return true
            }
            return false
        }) else {
            statusMessage = "A locus needs a point on a path plus the point it drives"
            return
        }
        var probe = evaluator()
        var targetObject: SketchObject?
        for object in chosen.reversed() where object.id != driver.id {
            if probe.evaluate(object.id).point != nil {
                targetObject = object
                break
            }
        }
        guard let target = targetObject else {
            statusMessage = "Select the driven point after its driver"
            return
        }
        checkpoint("Construct Locus")
        var object = makeObject(kind: .locus(driver: driver.id, target: target.id))
        object.order = (objects.map(\.order).max() ?? 0) + 1
        object.style.color = .violet
        object.style.lineWidth = 1.6
        objects.append(object)
        selection = [object.id]
        statusMessage = "Locus constructed"
    }

}
