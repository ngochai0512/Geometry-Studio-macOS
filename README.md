# Geometry Studio
**A native macOS sketchpad for exploring geometry by drawing it.**

Draw points, lines, circles, and polygons — then drag a free point and watch the whole construction move with it. Measure it, transform it, graph it, animate it. Geometry Studio is for building intuition, not just static diagrams.

![Main View](Screenshots/main_view.png)

Built with **Swift and SwiftUI** for Apple silicon. Free and open source (GPLv3).

---

## What it is

Geometry Studio is a dynamic geometry sketchpad: every object remembers how it was made.

- Construct a midpoint, perpendicular, angle bisector, tangent, or circle — they stay linked to their parents.
- Drag a free point and dependents, measurements, and plots update live.
- No modes to fight, no scripts required. Draw, drag, discover.

Inspired by the Geometer's Sketchpad 5 era, re-imagined as a fast, native Mac app.

## Who it's for

- **Students** learning Euclidean geometry, transforms, and functions
- **Teachers** demonstrating constructions live in class or in print
- **Curious minds** who want to play with shapes, symmetry, and loci

Start blank or open the built-in triangle sample from the welcome window and start dragging.

## Things you can do

**Construct**
Points, segments, rays, lines, circles (centre + point, or centre + radius), arcs, polygons and interiors, midpoints, intersections, perpendiculars, parallels, bisectors, tangents, vectors, parameters, and loci. Save any construction as a reusable tool from the Tools menu, then replay it on new points.

**Measure**
Distance, length, perimeter, circumference, angle, area, radius, ratio, coordinates, arc angle/length, slope, and equations — plus a calculator for combining them. Add a measurement table to sample the selected measurements as a point moves along its path. Pick cm, inches, or pixels; degrees or radians; 0–5 decimal places. Captions can embed a measurement with `{{name}}` (Insert Value in the Add Text sheet), and the value follows the sketch as it changes.

**Transform**
Mark a mirror line, centre, angle, ratio, or vector — then reflect, rotate, dilate, or translate. Copies stay live: change the original and the image follows.

**Graph**
Standard, dense, triangular, polar, and isometric grids. The grid is drawn with Core Graphics from only the visible lines, snapped to device pixels, with a 1-2-5 adaptive step and independent x/y scales, so it stays sharp at any zoom or pan; labels switch to scientific notation for extreme values, and the axes can show major and minor ticks and arrowheads at both ends of the axes, following the grid colour (Settings > Canvas > Axes). Plot `y = …` functions with implicit multiplication and `sin x`-style shorthand — plot angles are in radians, independent of the measurement unit — add derivatives, integrals, tangents, value tables, and solve for roots and intersections. Set a graph's thickness and line style in the inspector; Settings > Appearance applies object colours, point shape and graph style to every open sketch immediately and uses them for newly created objects.

**Bring it to life**
Animate a point along its path (0.25×–4×, forward/reverse, step-by-frame), trace moving objects, and build loci from a driver point. Traces fade toward the tail and keep a length you set in Settings; loci sample adaptively so curves and goosenecks stay smooth.

**Share it**
A real Mac document app: autosave, Versions, tabs, multiple windows, and window and tab restoration across launches. Print to one page, or export vector PDF, SVG, and 2× PNG for slides and papers. Open a GeoGebra `.ggb` construction from File > Open — it becomes a sketch you can edit and save as `.gso` — and write the current sketch back out with File > Export GeoGebra…. The interchange covers core geometry (points, lines, circles, arcs, polygons, angles, measurements, constructions, captions, parameters and function plots); objects it cannot carry are named in a note instead of being dropped silently. Present full-screen with the chrome hidden.

**Write it as a script**
Click the script button in the toolbar (or press `⌥⌘S`) to open Script View in its own window, where the whole sketch appears as commands — one per line — to edit, copy, print or run. Type `A = (1, 2)`, then `B = (4, 5)`, then `Line(A, B)`, `Segment(A, B)`, `Circle(A, B)`, `Midpoint(A, B)` or `PerpendicularLine(A, Line(A, B))`; coordinates are in the canvas unit, and `A(1|2)`, `A:(1, 2)` and `(1|2)` are accepted alongside `A = (1, 2)`. Running skips names the sketch already has, so you can extend a script and run it again without duplicates.

Start typing a command in Script View and a suggestion list appears: Return or Tab accepts the highlighted command and inserts its call with highlighted `<#…#>` argument slots, which you step through with Tab and Shift-Tab (Esc finishes the snippet). Argument positions suggest objects in the sketch and earlier lines, the footer names the active slot, parentheses already typed are reused, and ⌃Space, ⌥Esc or View > Complete Script opens the list on demand. The editor shows line numbers, syntax colors, matching brackets and quotes, the caret position, and auto-closes parentheses and quotes. Unknown commands, undefined names, bad argument counts/types and duplicate names are underlined live; footer errors jump to their line, Run confirms before skipping names already in the sketch, and Generate confirms before replacing a draft. Accepted commands, the Script View draft and the first-use hint persist, and Settings > General > Script can turn suggestions off, switch to inline ghost suggestions (accepted with Tab or the Right Arrow), turn Script View off across every window, or remap every completion and snippet key. Run waits until every highlighted argument is filled. Help > Geometry Studio Help has a Script commands page with every command, signature and alias.

A few thoughtful touches: smart guides and snapping with haptics (switch haptics off in Settings), ⌘K command palette, a double-click object action menu, named undo history (80 steps), construction protocol, ten point marker shapes with a default in Settings, math labels (`x^{2}`, `\alpha`, `\overline{AB}`), light/dark/paper canvas themes, a customizable toolbar (View > Customize Toolbar…, or right-click the toolbar, to reorder, hide and restore items), and VoiceOver descriptions.

| Canvas | Appearance |
| -------- | ------- |
| ![Canvas settings](Screenshots/settings_canvas.png) | ![Appearance settings](Screenshots/settings_appearance.png) |


## Getting started

1. Open Geometry Studio — start with a blank sketch or the triangle sample.
2. Pick a tool (`V` select, `P` point, `S` segment, `C` circle, `G` polygon…), draw, then drag.
3. Select objects to construct, measure, or transform from the menu or ⌘K. Style everything in the Inspector.

Points start unnamed. Name one from the inspector or a point's action menu (double-click it); Settings > General > Labels restores automatic A, B, C… lettering.

Sketches save as `.gso` — a ZIP archive containing readable `document.json` and a stored `preview.png` that Finder shows in Quick Look, with automatic recovery if a file is damaged. Unsaved edits are checkpointed every few seconds, so a crash or force quit can be recovered on the next launch, and a launch that restores no window reopens the last sketch you had open (a document you create yourself with ⌘N always stays a blank new sketch). Any ZIP tool can inspect it (`unzip -p Sketch.gso document.json`). GeoGebra `.ggb` files open the same way and save back as `.ggb`; Settings > General > Files can make `.ggb` the default for new sketches. Earlier `.gsp` files are not opened by this build.

Shortcuts you'll use daily: `⌘Z` undo, `⌘D` duplicate, `⌘G` group, `⇧⌘G` ungroup, `⌘K` commands, `Space-drag` to pan, pinch to zoom, `⌘0` actual size, double-click a point to type its coordinates. The scope button returns the world origin to the centre without changing zoom.

Press `⌘?` or choose Help > Geometry Studio Help for a searchable guide. Every tool and construction has a page, and the classic recipes walk through the orthocenter, circumcenter, centroid, incenter and a tangent from an external point step by step. The guide's text is localized in English and Vietnamese.

Settings > General > Language switches between System, English and Tiếng Việt. The app relaunches to apply the choice, and the interface, Help window and error messages follow it. The Settings window follows the active sketch for canvas and unit options, and every setting takes effect immediately: canvas and unit edits apply to the active sketch and become the defaults for new sketches, appearance defaults restyle every open sketch, and dependent options such as grid style appear only while Show grid is on. **Restore Original Settings…** returns every option in the window — language, files, feedback, scripting and its shortcuts, appearance, units, canvas and tracing — to its original value, applying the canvas defaults to the open sketch. Every unsaved window keeps its own crash-recovery checkpoint, so several untitled sketches can be open at once.

## Requirements

- macOS 27 or newer
- Apple Silicon chips

## For developers

```sh
swift build
swift test
swift run GeometryStudio
# Evaluation timing report for a synthetic sketch (debug builds only)
./.build/debug/GeometryStudio --stress 10000
# Visual check without activating the app (debug builds only). Scenes: main
# (default), dark, selected, help, settings, graph, script.
./.build/debug/GeometryStudio --screenshot /tmp/geometry-studio.png --scene main
# Several scenes at once write <scene>.png into the directory: every scene, a
# comma-separated list, or repeated --scene flags.
./.build/debug/GeometryStudio --screenshot /tmp/shots --scene all
```

The Xcode app bundle (icon, `Info.plist`, `.gso` type, Quick Look preview extension) is generated from `project.yml`:

```sh
xcodegen generate
open GeometryStudio.xcodeproj
```

- `AGENTS.md` — how agents (and human) work in this repo
- `PLAN.md` — what ships, the plans for teaching and sharing, graphing and 3D geometry, and the `.gso` file-format contract
- `RELEASING.md` — how releases are built
- `Scripts/check-strings.py` — checks that every programmatic `String(localized:)`
  key is in `App/Localizable.xcstrings`, marked manual and has a Vietnamese
  translation, and that no raw string literal bypasses the catalog in status
  messages, measurement refusals, script diagnostics or View helper returns;
  CI runs it before building. `--fix` restores entries Xcode removed.
- CI treats Swift warnings as errors and renders every `--screenshot` scene.

No third-party dependencies — Xcode command-line tools are enough.

## Status & roadmap
- Core sketching, constructions, measurements, transforms, graphing, animation, printing, and export are in. Construction replay, interactive HTML export, iCloud Drive sync, the graphing roadmap (shared sampled curves, editable plot expressions, Riemann sums, polar/parametric/implicit curves), and 3D mathematical geometry are the planned next steps; `PLAN.md` records what ships and those designs.

- The app is not signed and notarised by Apple, therefore, Gatekeeper will block it. You will need to do the following steps:
1. go to System Settings 
2. click Privacy and Security
3. scroll down to the bottom
4. look for a section that says, "[App name] was blocked from use because it is not from an identified developer."
5. click Open Anyway button
 
## Credits

© 2026 Ngoc Hari. Developed by a Hanoian student. Released under the [GPLv3](LICENSE).

App icon artwork uses SVG resources from [SVG Repo](https://www.svgrepo.com).
