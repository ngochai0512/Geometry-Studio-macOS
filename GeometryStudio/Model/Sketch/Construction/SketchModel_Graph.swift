// Graph commands: function plots, derivatives, integrals, tangents, tables and roots.


import Foundation

extension SketchModel {

    /// Graph extras need a function plot in the selection or a current one.
    var canPlotFromFunction: Bool {
        currentFunctionExpression() != nil
    }

    // MARK: graph

    /// Plots a function from its expression text.
    /// Trims the whitespace, refuses text `Expression` cannot parse, and commits an
    /// unlabelled plot.
    func addFunctionPlot(expression: String) {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, Expression(trimmed) != nil else {
            statusMessage = Strings.Status.expressionUnreadable
            return
        }
        checkpoint(String(localized: "Plot Function"))
        let id = commit(kind: .functionPlot(trimmed), label: "")
        selection = [id]
        statusMessage = Strings.Status.functionPlotted
    }

    /// Returns the expression of the function plot the graph commands extend.
    /// Prefers a selected plot, then the first visible one, and returns nil when there is none.
    private func currentFunctionExpression() -> String? {
        for object in selectedObjects {
            if case .functionPlot(let expression) = object.kind {
                return expression
            }
        }
        for object in objects where object.visible {
            if case .functionPlot(let expression) = object.kind {
                return expression
            }
        }
        return nil
    }

    /// Returns the function plot object the graph commands extend.
    /// Prefers a selected plot, then the first one in `objects` whether visible or not.
    private func currentFunctionObject() -> SketchObject? {
        if let selected = selectedObjects.first(where: { object in
            if case .functionPlot = object.kind {
                return true
            }
            return false
        }) {
            return selected
        }
        return objects.first(where: { object in
            if case .functionPlot = object.kind {
                return true
            }
            return false
        })
    }

    /// Plots the derivative of the current function as an unlabelled graph and selects it.
    func addDerivativePlot() {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        checkpoint(String(localized: "Plot Derivative"))
        let id = commit(kind: .graph(.derivative(source)), label: "")
        selection = [id]
        statusMessage = Strings.Status.derivativePlotted
    }

    /// Shades the definite integral of the current function, defaulting to -5 to 5.
    /// Rejects non-finite bounds or a span of 1e-6 or less.
    func addIntegralPlot(from: Double = -5, to: Double = 5) {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        guard from.isFinite, to.isFinite, abs(to - from) > 1e-6 else {
            statusMessage = Strings.Status.chooseAValidInterval
            return
        }
        checkpoint(String(localized: "Shade Integral"))
        let id = commit(kind: .graph(.integral(source, from: from, to: to)), label: "")
        selection = [id]
        statusMessage = Strings.Status.integralShaded
    }

    /// Plots the tangent to the current function at one x value.
    /// Uses the given x, else the x of a selected point, else 0, and rejects a non-finite value.
    func addTangentAt(_ x: Double? = nil) {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        let selectedX = selectedPoints().first.flatMap { objectByID($0)?.position?.x }
        let at = x ?? selectedX ?? 0
        guard at.isFinite else {
            statusMessage = Strings.Status.chooseAValidX
            return
        }
        checkpoint(String(localized: "Plot Tangent"))
        let id = commit(kind: .graph(.tangent(source, x: at)), label: "")
        selection = [id]
        statusMessage = Strings.Status.tangentPlotted
    }

    /// Adds a value table for the current function, defaulting to -5 to 5 in steps of 1.
    /// Rejects a non-finite or near-zero step (1e-6 or less).
    func addValueTable(from: Double = -5, to: Double = 5, step: Double = 1) {
        guard let source = currentFunctionExpression() else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        guard step.isFinite, abs(step) > 1e-6 else {
            statusMessage = Strings.Status.chooseAValidStep
            return
        }
        checkpoint(String(localized: "Add Value Table"))
        let id = commit(kind: .graph(.table(source, from: from, to: to, step: step)), label: "")
        selection = [id]
        statusMessage = Strings.Status.valueTableCreated
    }

    /// Finds the roots of the current function and marks them as points on its path.
    /// Searches -20 to 20 with `numericalRoots` and labels each point with `labelForNewPoint()`.
    func findFunctionRoots() {
        // Locate the function plot to inspect.
        guard let plot = currentFunctionObject(),
              case .functionPlot(let source) = plot.kind else {
            statusMessage = Strings.Status.selectOrPlotAFunctionFirst
            return
        }
        let roots = numericalRoots(source, from: -20, to: 20)
        guard !roots.isEmpty else {
            statusMessage = Strings.Status.noRootsFoundInTheVisibleRange
            return
        }
        checkpoint(String(localized: "Find Roots"))
        // Attach a point to the plot at each surviving root.
        let created = roots.map {
            commit(kind: .pointOnPath(path: plot.id, param: $0), label: labelForNewPoint())
        }
        selection = created
        statusMessage = Strings.Status.rootsFound(created.count)
    }

    /// Finds where two selected function plots cross and marks those points.
    /// Searches the difference of the two expressions from -20 to 20 with `numericalRoots`
    /// and attaches each root to the first plot.
    func findFunctionIntersections() {
        // Collect the two plots whose crossings are wanted.
        let plots = selectedObjects.filter { object in
            if case .functionPlot = object.kind {
                return true
            }
            return false
        }
        guard plots.count >= 2 else {
            statusMessage = Strings.Status.selectTwoFunctionPlots
            return
        }
        guard case .functionPlot(let firstExpression) = plots[0].kind,
              case .functionPlot(let secondExpression) = plots[1].kind else {
            return
        }
        // A crossing is a root of the first function minus the second.
        let difference = "((\(firstExpression)) - (\(secondExpression)))"
        let roots = numericalRoots(difference, from: -20, to: 20)
        guard !roots.isEmpty else {
            statusMessage = Strings.Status.noIntersectionsFoundInTheVisibleRange
            return
        }
        checkpoint(String(localized: "Find Intersections"))
        // Attach a point to the first plot at each crossing.
        let created = roots.map { x in
            commit(kind: .pointOnPath(path: plots[0].id, param: x),
                   label: labelForNewPoint())
        }
        selection = created
        statusMessage = Strings.Status.intersectionsFound(created.count)
    }

    /// Evaluates a function source at one x in radians, matching how the plot is
    /// drawn, and parses the text on each call.
    /// Returns nil when the text does not parse or the value is undefined.
    private func functionValue(_ source: String, at x: Double) -> Double? {
        guard var parser = Expression(source) else {
            return nil
        }
        parser.usePlotUnits()
        return parser.evaluate(x: x)
    }

    /// Scans a function for roots between two x bounds.
    /// Walks the interval in 0.1 steps, bisects each sign change 40 times and drops
    /// duplicates closer than 1e-4.
    private func numericalRoots(_ source: String, from: Double, to: Double) -> [Double] {
        // Walk the interval looking for zeros and sign changes.
        let step = 0.1
        var roots: [Double] = []
        var x = from
        var previous = functionValue(source, at: x)
        while x < to {
            let next = x + step
            let value = functionValue(source, at: next)
            if let a = previous, let b = value {
                if abs(a) < 1e-9 {
                    roots.append(x)
                }
                // Bisect a crossing until the bracket is tiny.
                if a * b < 0 {
                    var low = x
                    var high = next
                    for _ in 0..<40 {
                        let middle = (low + high) / 2
                        guard let middleValue = functionValue(source, at: middle) else {
                            break
                        }
                        if (a < 0 && middleValue < 0) || (a > 0 && middleValue > 0) {
                            low = middle
                        } else {
                            high = middle
                        }
                    }
                    roots.append((low + high) / 2)
                }
            }
            previous = value
            x = next
        }
        // Merge roots the sampling found more than once.
        var unique: [Double] = []
        for root in roots where !unique.contains(where: { abs($0 - root) < 1e-4 }) {
            unique.append(root)
        }
        return unique
    }

}
