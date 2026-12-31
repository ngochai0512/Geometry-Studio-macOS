// Animation along a path, tracing and locus construction.


/// Playback constants shared by the clock, the inspector and the menu.
import Foundation

enum AnimationMetrics {
    /// One 60 Hz tick at normal speed.
    static let circleStep = 0.022
    static let pathStep = 0.0045
    static let minimumSpeed = 0.25
    static let maximumSpeed = 4.0
    static let speedChoices: [Double] = [0.25, 0.5, 1, 2, 4]

    /// Formats a playback speed for display, dropping the decimal on whole values
    /// ("1×", "0.5×").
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

    /// Starts or pauses the animation, and says why through the status message when the
    /// selection has no unlocked point on a path to move.
    func toggleAnimation() {
        if animationPointID != nil {
            stopAnimationClock()
            animationPointID = nil
            statusMessage = Strings.Status.animationPaused
            return
        }
        guard let id = animatablePoint else {
            statusMessage = Strings.Status.selectAPointOnAnObjectToAnimate
            return
        }
        if objectByID(id)?.isLocked == true {
            statusMessage = Strings.Status.unlockThePointBeforeAnimatingIt
            return
        }
        animationPointID = id
        startAnimationClock()
        statusMessage = Strings.Status.animating(objectByID(id)?.label ?? Strings.Status.pointFallback)
    }

    /// Moves the animated point one step at the current speed and direction.
    /// Circles advance by `AnimationMetrics.circleStep` and wrap at 2π; other paths advance
    /// by `pathStep` and bounce between 0 and 1. Returns false when the point cannot move.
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

    /// Runs one tick of the playback clock, ending the animation when the point can no
    /// longer move.
    func advanceAnimation() {
        guard let id = animationPointID else {
            return
        }
        if !advance(pointID: id) {
            stopAnimationClock()
            animationPointID = nil
        }
    }

    /// Advances one step without starting the clock, and says why through the status
    /// message when the selection has no unlocked point on a path.
    func stepAnimation() {
        if animationPointID != nil {
            advanceAnimation()
            return
        }
        guard let id = animatablePoint else {
            statusMessage = Strings.Status.selectAPointOnAnObjectToStep
            return
        }
        if objectByID(id)?.isLocked == true {
            statusMessage = Strings.Status.unlockThePointBeforeSteppingIt
            return
        }
        advance(pointID: id)
        statusMessage = Strings.Status.stepped(objectByID(id)?.label ?? Strings.Status.pointFallback)
    }

    /// Flips the playback direction; points on a path also turn round at each end of it.
    func reverseAnimation() {
        animationDirection = animationDirection >= 0 ? -1 : 1
        statusMessage = animationDirection > 0
            ? Strings.Status.animationForward
            : Strings.Status.animationReverse
    }

    /// Starts or stops tracing the selection.
    /// Untraces the whole selection when every part is already traced, otherwise adds it all,
    /// so the command toggles as a group.
    func toggleTrace() {
        guard !selection.isEmpty else {
            statusMessage = Strings.Status.selectAnObjectToTrace
            return
        }
        if selection.allSatisfy({ tracedIDs.contains($0) }) {
            for id in selection {
                tracedIDs.remove(id)
            }
            statusMessage = Strings.Status.tracingOff
        } else {
            for id in selection {
                tracedIDs.insert(id)
            }
            statusMessage = Strings.Status.objectsTracing(selection.count)
        }
    }

    /// Erases every recorded trace path.
    func eraseTraces() {
        tracePaths.removeAll()
        statusMessage = Strings.Status.tracesErased
    }

    /// Appends each traced object's current position to its trace path.
    /// Drops samples within 0.004 world units of the last one and trims the path
    /// to the sketch's `traceLength` setting.
    func recordTraceSamples() {
        guard !tracedIDs.isEmpty else {
            return
        }
        let limit = max(SketchMetrics.minimumTraceSamples, settings.traceLength)
        var e = evaluator()
        for id in tracedIDs {
            guard let p = e.evaluate(id).point else {
                continue
            }
            var points = tracePaths[id] ?? []
            if points.last?.distance(to: p) ?? .greatestFiniteMagnitude > 0.004 {
                points.append(p)
            }
            if points.count > limit {
                points.removeFirst(points.count - limit)
            }
            tracePaths[id] = points
        }
    }

    /// Builds a locus from the selection: the first selected point on a path drives the
    /// next selected point that evaluates, and a violet locus at width 1.6 is added as one
    /// undo step and selected.
    func constructLocus() {
        // Pick the driver: a selected point that rides a path.
        let chosen = selection.compactMap { objectByID($0) }
        guard let driver = chosen.first(where: {
            if case .pointOnPath = $0.kind {
                return true
            }
            return false
        }) else {
            statusMessage = Strings.Status.locusNeedsDriverAndTarget
            return
        }
        // Walk the selection in reverse to find the point the driver moves.
        var probe = evaluator()
        var targetObject: SketchObject?
        for object in chosen.reversed() where object.id != driver.id {
            if probe.evaluate(object.id).point != nil {
                targetObject = object
                break
            }
        }
        guard let target = targetObject else {
            statusMessage = Strings.Status.selectTargetAfterDriver
            return
        }
        // Record the undo step, then add the locus object on top of the stack.
        checkpoint(String(localized: "Construct Locus"))
        var object = makeObject(kind: .locus(driver: driver.id, target: target.id))
        object.order = (objects.map(\.order).max() ?? 0) + 1
        object.style.color = .violet
        object.style.lineWidth = 1.6
        objects.append(object)
        selection = [object.id]
        statusMessage = Strings.Status.locusConstructed
    }

}
