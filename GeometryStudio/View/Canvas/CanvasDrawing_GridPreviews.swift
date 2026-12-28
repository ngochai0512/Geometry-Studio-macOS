// Grid previews: one sketch per grid style.

import SwiftUI

/// A blank sketch with the grid and axes on, so the grid previews have nothing
/// else in them.
@MainActor
private func gridPreviewModel(_ type: GridType = .orthogonal) -> SketchModel {
    let model = SketchModel()
    model.settings.grid = true
    model.settings.axes = true
    model.settings.gridType = type
    return model
}

/// Draws only the grid for a model, used by the grid-style previews.
private struct GridPreviewCanvas: View {
    let model: SketchModel

    var body: some View {
        let canvas = SketchCanvas(model: model, onTextAt: { _ in })
        Canvas { context, size in
            canvas.drawGrid(context: &context, size: size,
                            rect: model.visibleRect(size: size))
        }
        .background(model.settings.displayBackground(systemDark: false).color)
        .frame(width: 560, height: 380)
    }
}

#Preview("Grid") {
    GridPreviewCanvas(model: gridPreviewModel())
}

#Preview("Grid: dense") {
    GridPreviewCanvas(model: gridPreviewModel(.orthogonalDense))
}

#Preview("Grid: triangular") {
    GridPreviewCanvas(model: gridPreviewModel(.triangular))
}

#Preview("Grid: isometric") {
    GridPreviewCanvas(model: gridPreviewModel(.isometric))
}

#Preview("Grid: polar") {
    GridPreviewCanvas(model: gridPreviewModel(.polar))
}
