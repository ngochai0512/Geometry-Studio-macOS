This sheet records the behavior this build implements and the values it uses. Values marked
**estimated** were chosen for usability rather than measured.

## Object and command model

- Every object has kind, genus (family), layer, alpha, colour, line width/stroke or point style,
  label state, visibility and up to four parents. Genus is the family used by commands and by the
  constraint checker.
- Objects may share a group id. Selecting or dragging any member selects and moves the whole
  group; Group and Ungroup are `⌘G` and `⇧⌘G`. Groups are saved with the sketch.
- Object families: point, midpoint, line, ray, segment, polygon, circle, circle interior, arc,
  arc interior/sector/segment, text, measurement, caption, action button, coordinate
  system/axis, locus, function plot, parametric plot, transformed image, plotted point, table,
  parameter and picture.
- Construct commands: perpendicular, parallel, midpoint, circle by centre+point, circle by
  centre+radius, angle bisector, segment, interior, intersection, point on object, arc on circle,
  arc through 3 points, locus, translate, rotate, dilate, reflect, and the mark commands (mirror,
  centre, angle, ratio, vector).
- Measure commands: length, distance, perimeter, circumference, angle, arc angle, arc length,
  area, geometric slope, radius, ratio, calculate, coordinates, abscissa/ordinate, polar
  distance/direction, coordinate distance, equation.
- Measurements use the prefix `m` for a measured segment (e.g. `m AB`), plus `Area`,
  `Radius` and `Length`. Angles are named `ABC` without an `m∠` prefix; the inspector shows
  `ABC` as the title, `Angle` as the kind, and the value once in Geometry.
- The angle tool connects the three points in click order (`first → vertex → second`) and
  draws the same two legs on the finished angle.

## Units, precision and styles

| Setting | Choices | Note |
| --- | --- | --- |
| Distance units | cm, inches, pixels | pixels are 72-ppi points, not CSS pixels |
| Angle units | degrees, directed degrees, radians | plain degrees are 0–180°; directed degrees −180…180°; radians −π…π |
| Precision | units, tenths, hundredths, thousandths, ten-thousandths, hundred-thousandths | 0–5 decimal places; display only |
| Point styles | Filled, Hollow, Square, Cross, Diamond, Triangle, Plus, Star, Pentagon, Hexagon | the default for new points is chosen in Settings > Appearance |
| Line styles | solid, dashed, dotted (plus width) | |
| Toolbox | selection arrows, point, compass, straightedge, polygon, text, marker, information, custom tools | |
| Grid | show/hide on a coordinate system; snap points to integer coordinates | |

The observed original defaulted to inches, hundredths and degrees; this rebuild defaults new
sketches to centimetres, hundredths and degrees. The distance factor table is
`[1, 72/2.54, 72]`, read as pixels, centimetres and inches.

## Values used by this rebuild

| Setting | Value | Note |
| --- | --- | --- |
| Distance unit | centimetres by default; cm, inches, pixels offered | factor table `[1, 72/2.54, 72]`, whose third entry is points per inch |
| Angle unit | degrees by default; degrees, directed degrees, radians offered | |
| Plain angle range | 0–180°, undirected | |
| Directed angle range | −180…180° (radians −π…π) | |
| Measurement decimals | 2 (hundredths), choices 0–5 | |
| Grid spacing | adaptive 1-2-5 major step near 250 points apart; minor lines split it into 5 (4 when the major step starts with 2) | computed per axis from its own scale; only the visible index range is built; labels on major lines use scientific notation beyond 1e4 / below 1e-3 |
| Grid raster | Core Graphics filled rectangles from the current display scale; minor/major rules and ticks are 1 device pixel, axes 2 on Retina (1 on 1×), all axis-aligned rules snapped to pixel centres or boundaries | colours are pre-blended against the canvas background so lines are opaque; strengths are minor 0.16, major 0.30, axes/ticks 0.55 (bold 0.24/0.44); labels remain a SwiftUI text overlay |
| Zoom range | 1e-3–1e6 points per world unit; pan limited to 1e9 points from the origin | keeps world→screen math inside Double's exact range at every allowed zoom |
| Axes scale | equalised (1×) by default; View > Axes Scale offers 0.5×, 1.5× and 2× vertical stretches | presentation only, not written to the sketch |
| Canvas scale at 100% | 28.35 points per cm (72 points per inch) | |
| Point sizes | Dot 3, Small 4.5, Medium 6, Large 8 px | **estimated** |
| Line width | 1.5 px default; hairline…heavy presets 0.8–3.2 | **estimated** |
| Selection highlight | system accent ring | **estimated** |
| Minimum polygon vertices | 3 | polygon interior definition |
| Undo history | 80 states | **estimated** |
| Point and intersection snapping | on by default, independent toggles | both win over the grid |
| Function-plot intersection sampling | ±400 world units, 720 steps, then 48 bisections | **estimated** |
| Animation speed | 0.25×–4×, choices 0.25, 0.5, 1, 2, 4 | |

## Geometry rules implemented

These are standard constructions, implemented in Swift. Their rules line up with the command list
above.

- Midpoint: `M = (A + B) / 2`.
- Circle: centre `C`, point `P`, radius `r = |P − C|`.
- Perpendicular through `P` to line `AB`: direction `(−(B−A).y, (B−A).x)`.
- Parallel through `P`: direction `B − A`.
- Angle bisector at `V`: direction `normalize(normalize(A−V) + normalize(C−V))`; when the two
  directions cancel, use a perpendicular.
- Distance: Euclidean `√(dx² + dy²)`.
- Plain angle at `V` between `A` and `C`: `acos(dot(normalize(A−V), normalize(C−V)))`, 0–180°.
- Directed angle: `atan2(cross(u, v), dot(u, v))`, −180…180° (or −π…π).
- Line/line intersection: solve `A + t(B−A) = C + u(D−C)`; enforce segment/ray bounds.
- Line/circle intersection: quadratic in `t`; roots sorted, then bounds enforced.
- Circle/circle intersection: radical-line construction, zero/one/two answers.
- Polygon area: shoelace formula, absolute value; perimeter: sum of side lengths.
- Reflection in line `AB`: project `P` onto the line to get `F`, answer `2F − P`.
- Rotation about `C` by θ: `C + R(θ)(P − C)`.
- Dilation about `C` by k: `C + k(P − C)`.
- Translation by vector `B−A`: `P + (B−A)`.
- Point on object: the point stores a natural parameter (0–1 on a segment, angle on a circle,
  perimeter fraction on a polygon) and is recomputed when its parent changes.
- Function-plot intersections: the plot is sampled over the other path's bounds, or ±400 world
  units for two plots, and roots are refined by bisection. An intersection object stores its
  crossing point, so a saved root survives a change to the sampling.
- Coordinate pairs are written `(x,y)` with no unit suffix; scalar lengths keep their unit.
- Intersection, midpoint, transform and measurement objects keep parent IDs; every canvas
  redraw evaluates parents first, so dragging a free point updates the whole construction.
- Snapping order: existing points, then path intersections, then midpoints/angle snapping, then
  alignment guides, then the grid. Crossings are cached per object revision.
- A point under the pointer wins over a selection bounding-box handle, so dragging a segment
  endpoint pivots the segment instead of scaling the selection.

## What this rebuild has

- Native Swift 5.9 / SwiftUI app for macOS 27+, built for Apple silicon (`arm64`).
- Tools: select/drag, pan, point, segment, ray, line, circle, polygon, angle, text.
- Constructions: midpoint, perpendicular, parallel, angle bisector, intersection, segment,
  circle by centre+point, circle by centre+radius, arc on a circle, arc through three points,
  polygon interior, point on object, perpendicular bisector, tangents, radical axis, vector,
  vector sum and difference, parameter, cartesian and polar coordinate systems, and locus from
  a point on a path plus the point it drives.
- Measurements: distance, length, perimeter, circumference, angle, arc angle and length, area,
  radius, ratio, coordinates, abscissa/ordinate, polar distance and direction, coordinate
  distance, equation, slope, measure all, and a calculation sheet.
- Transforms: reflect, rotate, dilate, translate (copies recompute from their source).
- Construct, Measure and the graph extras are disabled when the selection cannot satisfy them;
  one measurement plan decides both the command and its menu item.
- Graph: orthogonal (standard and dense), triangular, polar and isometric grids drawn with
  Core Graphics from only the visible line ranges and snapped to device pixels, with a
  selectable colour and bold style, a 1-2-5 adaptive step per axis, axes with numbers and label
  styles, snapping to points, path intersections (including sampled function plots), the grid,
  smart guides and angle increments, function plots with an expression parser, derivative plots,
  integral shading, tangents, value tables and root/intersection solvers.
- Expression grammar: implicit multiplication (`2x`, `2(x+1)`, `3cos(2x)`), functions with or
  without parentheses (`sin x`), and optional `y=` / `f(x)=` prefixes. Unconsumed tokens make the
  expression invalid instead of plotting a prefix.
- Animation and tracing: a point on a path can be animated to the 60 Hz clock at 0.25×–4×, with
  a forward/reverse direction and a single-step command; the direction survives pause and resume.
  Traced objects leave a sampled trail, and traces can be erased.
- Inspector with one persistent panel: selected-object details and style above a searchable,
  collapsible layer list with lock and front/back order. The selection header leads with the
  object's name and one definition that does not repeat the type or the name, except for a
  parameter, which shows its value. Labels, definitions, visibility, colour, line weight, dash,
  ticks, angle markers, point shape and size, fills, parameters and coordinate systems, plus
  editable x/y, radius, length and angle for the objects that define them. "Show lengths" hides
  the segment length row.
- Canvas: automatic (following the system appearance), light, dark, paper and custom themes,
  with paper/notebook tints, automatic inverse tokens on dark backgrounds, a Core Graphics grid,
  and an optional Metal renderer for geometry.
- Labels support lightweight math markup: superscripts, subscripts, Greek names, overlines and
  arcs.
- Command palette (⌘K) with fuzzy search, shortcuts and recents; named undo history with a
  history panel; onboarding tips with a built-in triangle sample.
- Accessibility: a VoiceOver element per object, Escape to Select, arrow-key nudging and
  Space-drag panning.
- Presentation mode hides the toolbar, inspector and status bar, enters full screen and pages
  through open sketches.
- Preferences for the units, precision, object colours, canvas theme and background, GPU
  rendering, and the canvas defaults used by new sketches.
- Printing through the standard macOS print panel: the canvas is rendered at 2× to the imageable
  page area, with Page Setup controlling paper size, orientation and margins.
- Export to vector PDF, SVG and PNG at 2× from File > Export; the sketch is fitted to a 3:2
  canvas on a white page, with a Finder toast and Export Again. The toolbar share menu sends a
  lazily rendered PDF or PNG through the system share sheet.
- Undo/redo with named steps, drag coalescing, an 80-step history and a history menu;
  hide/show and select all.
- Documents carry a schema revision; decoding tolerates missing newer keys, refuses a document
  from a newer build, and salvages the readable objects from a damaged file. Open/save, autosave,
  Versions, Open Recent, multiple windows and tabs come from SwiftUI's document architecture.
  Closing a window with unsaved changes, or quitting, asks whether to save first.
- A welcome sheet with tips and a built-in triangle sample.
- `--screenshot <file.png>` renders the window for 120 frames without activating the app and
  writes a PNG.

## Not implemented, and why

- Sketches are saved in a `.gso` file: a ZIP archive containing `document.json`, a pretty-printed JSON document. `.gsp` is not read or written; `.ggb` remains the GeoGebra interchange format.
- Custom tools/scripts, action buttons, iterations, tables, pictures and multiple pages are not in
  this version. Each is a separate subsystem.
