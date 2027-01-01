# Geometry Studio

**A native macOS dynamic geometry sketchpad.** Draw points, lines, circles, and polygons, then drag a free point and watch constructions, measurements, and plots update live.

![Main View](Screenshots/main_view.png)

Built with **Swift and SwiftUI** for Apple silicon. Free and open source under the GPLv3.

## Features

- **Construct** — points, segments, rays, lines, circles, arcs, polygons, midpoints, intersections, perpendiculars, parallels, angle bisectors, tangents, vectors, parameters, loci, and reusable custom tools.
- **Measure** — lengths, angles, area, radius, ratio, coordinates, slope, equations, and a calculator; measurement tables update as a point moves. Units: cm, inches, pixels; degrees or radians; 0–5 decimal places.
- **Transform** — reflect, rotate, dilate, and translate with live marks and linked images.
- **Graph** — orthogonal, dense, triangular, polar, and isometric grids with adaptive 1-2-5 spacing that keep recomputing as you zoom out without a practical limit, independent x/y scales, axis ticks and arrows, function plots, derivatives, integrals, tangents, value tables, and root/intersection solving.
- **Animate and trace** — animate points along paths at 0.25×–4× speed, trace moving objects with fading tails, and build adaptive loci.
- **Documents and sharing** — `.gso` archives, autosave, tabs, multiple windows, recovery checkpoints, printing, PDF/SVG/2× PNG export, and GeoGebra `.ggb` open/export.
- **Script View** — edit the whole sketch as commands with live diagnostics, completion, snippets, and saved drafts.
- **Canvas tools** — smart guides and snapping, haptics, command palette, right-click object actions, named undo history, math labels, point marker shapes, light/dark/paper themes, customizable toolbar, customizable tool and Script View shortcuts in Settings > Shortcuts, Help guide, and VoiceOver support.
- **Localization** — English and Tiếng Việt.

| Canvas settings | Appearance settings |
| --- | --- |
| ![Canvas settings](Screenshots/settings_canvas.png) | ![Appearance settings](Screenshots/settings_appearance.png) |

- Keyboard shortcuts: 
![Keyboard shortcuts](Screenshots/settings_shortcuts.png)
## Getting started

1. Open Geometry Studio and start blank.
2. Pick a tool — `V` select, `P` point, `S` segment, `C` circle, `G` polygon, and so on — then draw and drag.
3. Construct, measure, transform, and style objects from the menus, `⌘K` command palette, or Inspector.

Useful shortcuts: `⌘Z` undo, `⌘D` duplicate, `⌘G` / `⇧⌘G` group/ungroup, `Space-drag` pan, pinch zoom, `⌘0` actual size, `⌘?` help, `⌥⌘S` Script View.

Sketches save as `.gso`, a ZIP archive containing readable `document.json` and a `preview.png` for Quick Look. Unsaved edits are checkpointed for crash recovery. Settings cover language, appearance, units, canvas, tracing, scripting, and files; **Restore Original Settings…** resets them.

## Requirements

- macOS 27 or newer
- Apple Silicon Mac

The build is not notarized by Apple, so Gatekeeper warns on first launch. Open **System Settings > Privacy & Security**, scroll down to the bottom, and click **Open Anyway** for Geometry Studio, and confirm.

## Development

```sh
swift build
swift test
swift run GeometryStudio

# Debug-only tools
./.build/debug/GeometryStudio --stress 10000
./.build/debug/GeometryStudio --screenshot /tmp/geometry-studio.png --scene main
./.build/debug/GeometryStudio --screenshot /tmp/shots --scene all
```

The Xcode app bundle (Info.plist, `.gso` type, icon, Quick Look extension) is generated from `project.yml`:

```sh
xcodegen generate
open GeometryStudio.xcodeproj
```

No third-party dependencies are required.

- `AGENTS.md` — repository working agreement
- `PLAN.md` — shipped features, roadmap, and `.gso` format notes
- `RELEASING.md` — release process
- `Scripts/check-strings.py` — validates the string catalog and localization coverage

CI builds the package, runs tests, checks the string catalog, builds the app, and renders every screenshot scene.

## Status

Core sketching, constructions, measurements, transforms, graphing, animation, printing, and export are implemented. Planned work includes construction replay, interactive HTML export, iCloud sync, an expanded graphing roadmap (shared sampled curves, editable expressions, polar/parametric/implicit curves), and 3D geometry; see `PLAN.md`.

## Credits

© Ngoc Hari. Developed by a Hanoian student. Released under the [GPLv3](LICENSE).

App icon artwork uses SVG resources from [SVG Repo](https://www.svgrepo.com).
