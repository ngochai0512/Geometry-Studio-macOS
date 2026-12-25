// The first-run welcome sheet and its tips list.

import AppKit
import SwiftUI

/// Tips shown by the welcome sheet; the first-run tips explain the basics.
private let welcomeTips: [(String, String)] = [
    ("hand.draw", String(localized: "Drag a free point and every construction follows")),
    ("cursorarrow.click.2", String(localized: "Shift-click adds to the selection; drag on empty space to marquee")),
    ("character.cursor.ibeam", String(localized: "Double-click a free point to type its coordinates, or a label to rename it")),
    ("command", String(localized: "⌘K opens the command palette; ⌘D duplicates the selection")),
    ("ruler", String(localized: "Select regions and paths to see area and perimeter in the status bar"))
]

struct WelcomeSheet: View {
    var isFirstRun: Bool
    var onTemplate: (SketchTemplate) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "compass.drawing")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            Text(verbatim: isFirstRun
                 ? String(localized: "Welcome to Geometry Studio")
                 : String(localized: "Tips and Shortcuts"))
                .font(.system(.title2, design: .rounded, weight: .semibold))
            Text("Construct points, lines, circles and polygons, then drag a free point to see the whole construction update.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 430)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(welcomeTips.indices, id: \.self) { index in
                    Label {
                        Text(verbatim: welcomeTips[index].1)
                    } icon: {
                        Image(systemName: welcomeTips[index].0)
                            .foregroundStyle(.tint)
                    }
                    .font(.subheadline)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )

            HStack(spacing: 10) {
                Spacer()
                if isFirstRun {
                    // Starting blank is the explicit alternative to the sample;
                    // dismissing from here still opens the empty sketch.
                    Button("Start Blank") {
                        dismiss()
                    }
                    Button("Start with a Triangle") {
                        onTemplate(.triangle)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Done") {
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(24)
        .frame(minWidth: 520)
    }
}

#Preview("Welcome") {
    WelcomeSheet(isFirstRun: true,
                 onTemplate: { _ in })
}
