// Bottom strip with the tool hint, live numbers and fading status.

import SwiftUI

/// The bottom strip. The tool hint is persistent on the left, live pointer and
/// selection numbers sit in the middle, and save/status messages fade on the
/// right instead of lingering forever.
///
/// Nothing in the strip has a fixed width: the hint truncates first, then the
/// pointer readout, and then the object count, so larger text sizes and narrow
/// windows compress the bar instead of clipping it.
struct SketchStatusBar: View {
    let model: SketchModel

    @State private var fadingStatus = ""

    var body: some View {
        HStack(spacing: 10) {
            Label {
                Text(model.tool.title)
            } icon: {
                ToolIcon(tool: model.tool, size: 13)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            Text(verbatim: model.tool.hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(-2)

            if !model.draft.isEmpty {
                Divider().frame(height: 14)
                Text("\(model.draft.count) picked")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if model.tool == .polygon && model.draft.count >= 3 {
                    Button("Close Polygon") { model.finishPolygon() }
                        .buttonStyle(.borderless)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                Button("Cancel") { model.cancelDraft() }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            if let hover = model.hoverWorld {
                Text(verbatim: pointerReadout(hover))
                    .font(.system(.caption, design: .monospaced, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(-1)
            }

            if !model.selection.isEmpty {
                Text("\(model.selection.count) selected")
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                    .layoutPriority(1)
                if let metrics = model.selectionMetrics() {
                    Text(verbatim: selectionMetricsText(metrics))
                        .font(.system(.caption, design: .monospaced, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
            }

            Text("\(model.objects.count) objects")
                .font(.system(.caption, design: .rounded, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if !fadingStatus.isEmpty {
                Divider().frame(height: 14)
                Text(verbatim: fadingStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .frame(minHeight: 26)
        .background(.bar)
        .overlay(alignment: .top) { Divider().opacity(0.5) }
        .animation(.easeInOut(duration: 0.25), value: fadingStatus)
        .task(id: "\(model.statusMessage)#\(model.statusRevision)") {
            let message = model.statusMessage
            fadingStatus = message
            guard !message.isEmpty else {
                return
            }
            try? await Task.sleep(for: .seconds(3))
            if model.statusMessage == message {
                fadingStatus = ""
            }
        }
    }

    /// Formats the pointer position in the sketch's length unit with its
    /// precision setting, clamped to 0…6 decimal places, followed by the unit.
    private func pointerReadout(_ hover: Vec2) -> String {
        let unit = model.settings.lengthUnit
        return "x \(fmt(hover.x / unit.perUnit))   y \(fmt(hover.y / unit.perUnit)) \(unit.short)"
    }

    /// Formats a length for the pointer readout with the sketch's precision
    /// setting, clamped to 0…6 decimal places.
    private func fmt(_ v: Double) -> String {
        let digits = max(0, min(model.settings.precision, 6))
        return String(format: "%.\(digits)f", v)
    }

    /// Builds the area and perimeter line for the selection, leaving out zero
    /// measurements and formatting both in the sketch's units.
    private func selectionMetricsText(_ metrics: SketchModel.SelectionMetrics) -> String {
        let formatter = model.evaluator()
        var parts: [String] = []
        if metrics.area > 0 {
            parts.append("A \(formatter.formatArea(metrics.area))")
        }
        if metrics.perimeter > 0 {
            parts.append("P \(formatter.formatLength(metrics.perimeter))")
        }
        return parts.joined(separator: " · ")
    }
}

#Preview("Status bar") {
    SketchStatusBar(model: SketchModel.sample())
        .frame(width: 900)
}

#Preview("Status bar at large text") {
    SketchStatusBar(model: SketchModel.sample())
        .dynamicTypeSize(.accessibility2)
        .frame(width: 900)
}
