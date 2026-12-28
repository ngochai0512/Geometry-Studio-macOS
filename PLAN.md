# PLAN — Shipped Work and Planned Features

This file records what Geometry Studio ships — including script command
completion (item 82) — the teaching, sharing and graphing features planned
next, the 3D mathematical-geometry sketchpad plan, and the one backlog item
brought back deliberately: iCloud Drive sync (#38). It was first written as a
backlog on 2026-11-16 and pruned on 2026-12-11: every item still listed under
the shipped tiers is implemented, and the other unfinished backlog work was
removed rather than carried forward. Item numbers are stable identifiers, so
the tables have gaps where work was dropped. The file-format section remains
the contract for `.gso`.

Effort is rough: **S** ≤ 1 day, **M** 1–3 days, **L** 1–2 weeks. Nothing here
is committed to a date.

Anyone adding a new **object family** (arc, mark, vector, table, 3D primitive)
must land it in all four places: `ObjectKind` (`Model/Objects/ObjectModel.swift`),
`GeometryEval` (`Model/Evaluation/GeometryEval.swift`), drawing plus hit-testing
(`View/Canvas/CanvasDrawing.swift`, `Model/Sketch/Interaction/SketchModel_Geometry.swift`),
and the inspector/measure UI (`View/Inspector/InspectorView.swift`,
`View/Workspace/ContentView.swift`). See AGENTS.md §3.

## Status snapshot

Implemented today: 10 tools, construction and measurement commands, 4 transforms, graph with function plots and snapping, an unbounded Core Graphics grid with adaptive per-axis 1-2-5 spacing, a persistent inspector (layers, style, definitions, editable coordinates, radius, length and angle), labels and captions, animation, tracing with fading tails and a configurable length, adaptive loci, calculations, named undo/redo with history menu (80 deep) and an undo history panel, custom tools saved with the sketch, versioned `.gso` archive save/open (a ZIP holding readable `document.json`), document-based windows with autosave, Versions, Open Recent and tabs, crash-recovery checkpoints that reopen where you left off, window restoration and Stage Manager-ready full screen, preferences for new sketches, printing with page setup, export to vector PDF, SVG and PNG, an XcodeGen-built app bundle with exported `gso` type and icon, CI plus tagged GitHub releases, `--screenshot` mode, arc fills, circle by radius, a hand/pan tool, a construction protocol, measurement tables, hot text in captions, a double-click object action menu and a script view in its own window with IDE-style command completion with snippet templates, smart guides, angle snapping, an isometric grid, a persistent layer list with search/filter/lock/order, in-place label editing, on-canvas transform handles, duplicate and cross-document copy/paste, onboarding tips with a built-in triangle sample, a command palette, live drag and creation readouts and selection area/perimeter, a share sheet for PDF and PNG, a Quick Look preview from the stored
preview image, an evaluation cache and hit-test grid, seeded fuzz tests, canvas themes with an automatic dark mode and custom tints, math label markup, VoiceOver object descriptions with keyboard nudging and space-panning, and a presentation mode. GeoGebra `.ggb` remains a secondary import/export format, and Settings can make it the default for new sketches; `.gsp` is no longer read or written.

## Tier 1 — Foundations (shipped)

| # | Feature | Why it mattered | Where it landed | Effort |
| --- | --- | --- | --- | --- |
| 1 | Document schema version + migration | `SketchDocument` is unversioned; one new non-optional field breaks every saved sketch, because synthesized `Decodable` requires keys even when the property has a default | `Model/Document.swift` | S |
| 2 | Real document app: `DocumentGroup`, autosave, Versions, Open Recent, multiple windows and tabs | A single `WindowGroup` with hand-rolled `NSOpenPanel` gave no autosave, Versions, recents or window tabs | `App/GeometryStudioApp.swift`, `View/Workspace/DocumentWorkspace.swift` | M |
| 3 | App bundle, Info.plist, exported `gso` UTType, icon | Without it `UTType(filenameExtension: "gso")` returns `nil`, so panels filter as archives; no Dock identity | `project.yml`, `App/` | S |
| 4 | Preferences window: default units, precision, angle unit, canvas defaults | Preferences were hidden inside the inspector, and every new sketch reset to the same defaults | new `Settings` scene | S |
| 5 | Printing: `NSPrintOperation`, page setup, print preview | Printing was not implemented at all | `Service/Printing/` | M |
| 6 | Export: PDF (vector), SVG, PNG @2x | A geometry tool's output goes into papers and slides; there was no way to get a picture out | new `Service/Export/` | M |
| 7 | Undo polish: coalesce drags into one step, name actions, history menu | Every `checkpoint()` was one opaque step, and a click without movement pushed a no-op | `Model/Sketch/State/SketchModel.swift` | S |
| 8 | Error handling: alerts for failed open/save, corrupt-file recovery | Errors only reached `statusMessage` and were easy to miss | `Model/SketchFileDocument.swift` | S |
| 9 | CI and release: build/test on push, signed and notarized `arm64` `.app` to GitHub Releases | Nothing existed; blocks distributing at all | `.github/workflows/` | M |
| 10 | Docs truth pass: README/MECHANICS claimed animation, tracing and loci were absent — they had shipped | Misleading for users and for future agents | `README.md`, `MECHANICS.md` | S |

The Preferences window covers units, precision, angle unit and new-sketch
canvas defaults. Window appearance moved to #45, where the canvas theme lives.

## Tier 2 — Geometry parity (shipped)

| # | Feature | Where it landed | Effort |
| --- | --- | --- | --- |
| 11 | Arcs: arc on circle, arc through 3 points | four places | M |
| 12 | Arc interior, sector and segment fills | four places | M |
| 13 | Arc angle and arc length measurements | `MeasureKind`, `GeometryEval` | S |
| 14 | Persistent marks: mirror, center, angle, ratio, vector (replacing modal dialogs) | `ObjectKind` + inspector | M |
| 15 | Circle by center + numeric radius | `SketchModel_Construction` | S |
| 16 | Parameter / slider objects | `ObjectKind` | S |
| 17 | Tangents (point→circle, circle→circle), perpendicular bisector, radical axis | `GeometryEval`, `SketchModel_Construction` | S/M |
| 18 | Polar distance/direction, abscissa/ordinate, coordinate distance | `MeasureKind` | S |
| 19 | Vector objects, vector sum and difference | `ObjectKind`, canvas arrows | S |
| 20 | Tick marks, angle-marker styles, richer point shapes and sizes | `Model/Geometry/Style.swift`, `CanvasDrawing` | S |
| 21 | Construction protocol: ordered list of every construction step | `View/Sheets/ProtocolSheet.swift` | S |
| 22 | Describe / Information tool: click an object, read its definition | `Model/Evaluation/Families/GeometryEval_Definition.swift` + inspector | S |
| 23 | Measure-all, and label placement rules | `GeometryEval.measurement` | S |
| 24 | Coordinate systems as objects: multiple axes, polar grid, per-graph units | `ObjectKind` + `CanvasDrawing` | M |
| 25 | Graph extras: derivative and integral shading, tangent at x, root/intersection solver, value table | `Model/Geometry/Expression`, model extensions | M |

Item 18: abscissa, ordinate, polar distance/direction and coordinate distance are implemented. Coordinate distance uses the origin and unit of a selected coordinate-system object when one is in the selection; otherwise it uses the document axes and unit.

Item 12 ships as two fill modes on the arc object: Sector (centre wedge) and Segment (chord cap). The three command strings do not map to three distinct regions here.

## Tier 3 — Signature features (shipped)

| # | Feature | Where it landed | Effort |
| --- | --- | --- | --- |
| 26 | Custom tools: save a construction as a reusable tool, toolbox of user tools, persisted in the document | `Model/Document/Document.swift` + `SketchModel_Construction` + Tools sheet | L |
| 27 | Script View: textual script of a construction, copy/print script, run script | `Model/Script.swift` plus `Script_{Parsing,Writing,Running,Syntax}.swift` | M/L |
| 29 | Measurement tables: sample a driver point along its path and tabulate the selected measurements | `ObjectKind`, `GeometryEval` | M |
| 30 | Object action menu: double-click an object for edit, hide, lock, duplicate, layering, animate, trace and delete | `Controller/CanvasGestures.swift` | S/M |
| 31 | Hot text: measurements embedded in prose, live-updating | `GeometryEval`, `AddTextSheet` | M |
| 35 | Motion controller: play/pause, speed, direction, animate along a path | `SketchModel_Animation` | S/M |
| 36 | Locus upgrades: adaptive sampling, gooseneck handling, trace fade and length | `SketchModel_Animation`, `GeometryEval_Loci` | S/M |

Item 29 ships as a sampled table: six rows across the driver's path, with the driver's coordinates and each selected measurement. Item 30 ships as the object action menu on double-click rather than a canvas button object. Item 31 embeds values with `{{name}}`: the name is a measurement, calculation, parameter or angle's label, or its printed card name plus a short id suffix when it has no label, and Insert Value in the Add Text sheet writes the token. Item 36 samples a locus adaptively around curved and gooseneck intervals, and traces fade with a configurable length in both the Core Graphics and Metal renderers.

## Tier 4 — Modern macOS (shipped)

| # | Feature | Effort |
| --- | --- | --- |
| 40 | Share sheet (`ShareLink`) for PNG and PDF | S |
| 43 | Quick Look preview for `.gso` (`QLPreviewProvider`) | M |
| 45 | Dark-mode-aware canvas, theme presets, custom paper tints | S |
| 48 | Window state restore, tabs, Stage Manager behaviour | S |
| 49 | Math labels: superscripts, subscripts, Greek, overline, arc notation | M |
| 50 | Presentation mode: hide chrome, full screen, page through | S |

Item 43's extension is a data-based preview (`QLIsDataBasedPreview`) and is
sandboxed, both of which Quick Look requires before it calls the provider.

## Tier 5 — Editing and UX depth (shipped)

| # | Feature | Effort |
| --- | --- | --- |
| 51 | Smart guides: snap to midpoints, intersections, parallels, perpendiculars while drawing | M |
| 52 | Angle snapping increments, adjustable grid types (square, polar, isometric) | S |
| 53 | Object browser: search, filter by kind, groups, lock, layer reorder | M |
| 54 | In-place label editing with drag handles | S |
| 55 | On-canvas transform handles (rotate, scale) instead of dialogs | M |
| 56 | Duplicate (⌘D), copy/paste across documents, paste in place | S |
| 58 | Onboarding, tips, sample gallery | M |
| 59 | Command palette (⌘K) for constructions and measurements | S |
| 60 | Undo history panel | S |
| 61 | Live measurement HUD while dragging | S |
| 62 | Selection info bar: area and perimeter of the current selection | S |

Item 55 collects the free-point ancestors of the selection, so a selected polygon, circle or measurement also shows handles; derived geometry follows those points. Item 53 provides front/back layer order rather than free drag-reordering. Item 60 lists named steps and travels through them with the existing undo/redo stack.

## Tier 6 — Performance and robustness (shipped)

| # | Feature | Effort |
| --- | --- | --- |
| 63 | Spatial index for hit-testing (was a linear scan on every drag) | S/M |
| 64 | Incremental evaluation cache keyed by object revision (was recomputed per redraw) | M |
| 65 | Stress harness: 10k objects, evaluation timing report (`--stress`) | M |
| 66 | Fuzz tests for `Expression` and `EvalPath` | S |
| 68 | Crash-safe autosave and reopen-last-document | S |
| 81 | Screenshot runner builds under Swift 6 region isolation | S |

Items 63 and 64 share one `EvalCacheBox`: it holds the evaluated results and each
object's conservative extent, keyed by `objectsRevision` and the canvas settings.
An unchanged sketch reuses both, and the hit test narrows its scan through a
uniform grid built from the finite extents; text, angles, rays and function plots
have no finite box, so they are always considered rather than risk a missed hit.
Nothing is skipped until the box holds an extent for every object. Item 65 is a
debug-only reporter (`--stress [count]`) that prints evaluation timings; it
asserts no budget, because §8 keeps timing out of the test suite. Item 66's fuzz
tests use fixed seeds so a failure reproduces exactly.

Item 68 writes a recovery checkpoint in Application Support five seconds after
the last edit, keyed by a stable hash of the file path (or `untitled`), and
offers it on the next launch only when it is newer than the file and differs
from what the window shows; a normal exit clears every checkpoint, so one that
survives means the previous run ended abnormally. The same first window of a
launch reopens the last file-backed sketch when window restoration restored
nothing, using the SwiftUI `openDocument` action and closing its own
placeholder; a second titled window suppresses that, so a restored session is
never duplicated.

Item 81: adopting the Swift 6 language mode surfaced `#RegionIsolation` errors
in `Service/Debug/Screenshot.swift`. The settle loop was a `Timer` block, and a timer
callback is a non-isolated `@Sendable` closure, so it could not touch the
`NSWindow`, the `NSHostingView` or the SwiftUI content it had captured; the
compiler refused to send those main-actor values into it. The loop is now one
`@MainActor` task that builds the window, the hosted view and the content inside
the task, so every access stays in the main-actor region and nothing non-
`Sendable` crosses an isolation boundary. The `--screenshot` flag, the 120-frame
settle, the 1× `ImageRenderer` fallback and the no-activation behaviour are
unchanged. The maintainer's build is the first verification of this item.

## Deliberately not building

- **DRM, activation, purchase licensing.** Zero product value for a sketchpad.
- **Java applet export.** Superseded by the vector and SVG export in #6.
- **A binary document schema inside `.gso`.** The container is a standard ZIP; the document inside is JSON. `.gso` is not a binary geometry format.
- **A legacy AppKit bridge.** SwiftUI covers the same surface.
- **Real-time multi-user editing.** Cost far exceeds the value for a sketchpad.

## Planned — iCloud Drive sync (item 38)

**Goal.** Let a sketch live in the user's iCloud Drive, so the same `.gso` opens
on every Mac signed into the account with its Quick Look preview and Versions
intact.

**Why the format already fits.** A `.gso` is one regular ZIP file, not a
directory package, so iCloud Drive, Finder, document autosave, Versions and the
bundled Quick Look extension already treat it as an ordinary document. No
container or preview work is needed for sync itself.

**Blocking prerequisite: signing and entitlements.** An iCloud container needs
a development team, `com.apple.developer.ubiquity-container-identifiers`, and
`NSUbiquitousContainers` in `App/Info.plist`. The build is currently ad-hoc
signed with no team, and item #9 still lacks a signing identity (AGENTS §5), so
this work cannot be finished by code alone. Decide App Sandbox at the same
time: enabling it also needs the printing entitlement and changes where the
recovery checkpoints may write.

**Shape of the feature**

- **Save location.** Settings > Files gains "New sketches save to iCloud
  Drive", which prefills the standard save panel's directory from the ubiquity
  container. DocumentGroup keeps owning opening and saving; no hand-rolled
  panels.
- **Opening.** The panel's iCloud Drive sidebar and Open Recent cover it. Files
  are read through normal coordinated document access, so no separate reader.
- **Offline or evicted files.** Check `isUbiquitousItem` and `isDownloaded`,
  start a download when the file is a placeholder, and report progress through
  `statusMessage` instead of failing with a raw `ENOENT`.
- **Conflicts.** iCloud resolves a single-file conflict by writing a second
  copy. On open, check `NSFileVersion.unresolvedConflictVersions` and offer
  Keep This / Use Other / Compare in Versions rather than silently duplicating
  a file.
- **Recovery checkpoints stay local.** They describe this device's unsaved
  work, so they belong in Application Support, not the container.
- **No new gallery.** Finder and the standard panels are the browser; a
  metadata-query gallery would need titles read out of every file and is not
  part of this item.

| Phase | Scope | Effort | Exit criteria |
| --- | --- | --- | --- |
| 0 — Entitlements | Team-backed signing, iCloud container entitlement, `NSUbiquitousContainers`, sandbox decision and its printing/recovery consequences | S (blocked on an account) | A signed build launches with the container visible as iCloud Drive/Geometry Studio on two Macs. |
| 1 — Save and open | Default iCloud location in Settings and the save panel, coordinated reads, status reporting | M | A sketch saved on one Mac opens on the other with its preview and title intact. |
| 2 — Robustness | Eviction download, conflict detection and the three-way prompt, Versions check | M | Editing the same sketch offline on both Macs produces one clear conflict prompt, and no silent duplicate is left behind. |
| 3 — Verification | Two-device pass, offline pass, Quick Look and print check, recovery-checkpoint isolation | S | The documented pass succeeded on two Macs and the failure paths report through `statusMessage`. |

**Verification.** This feature cannot be exercised in unit tests: the rules
keep tests free of windows, filesystems and network. Only pure helpers (a
container-status mapping, a conflict-choice model) get tests; the rest is a
two-device manual pass written next to this plan when implementation starts.

**Risks.** The signing identity is external and blocks everything else; App
Sandbox can break printing and the recovery writer unless the entitlements land
together; iCloud eviction can look like a missing file; conflict prompts are
easy to get wrong and easy to test only by hand.

**Open questions.** Opt in per sketch or app-wide default? Use the app's iCloud
Documents container or let the user pick any iCloud Drive folder? Adopt App
Sandbox now, or with notarization in #9?

## Planned — Teaching and sharing

**Why.** The construction protocol (#21) already lists every step, the share
sheet (#40) already hands out PDF and PNG, and presentation mode (#50) already
hides the chrome. What is missing is the ability to move through a construction
in time, and a way to hand that experience to a class that does not have the
app. Both features are read-only over the existing document: nothing is added
to the schema.

### Construction replay (item 78)

**Goal.** A slider and transport controls that show the sketch only up to step
*N*, so a class can watch a construction being built and stop to discuss any
step.

**Design.**

- **One step model.** `ConstructionReplay` derives an ordered step list from the
  construction protocol, not from raw array order, and the protocol sheet shows
  the same steps. Today `constructionProtocol()` lists every object sorted by
  `order`, so the step model adds the grouping: each creation action becomes one
  step (a script run or an applied custom tool is one collapsed step, so its
  helpers never appear separately), captured without adding anything to the
  document schema. Because layer reordering rewrites `order`, replay keeps
  chronological step order instead of re-sorting by `order`.
- **State lives in the window.** `stepIndex` and playing state belong to the
  workspace view: they are not saved in the document and not undoable, the same
  way pan and zoom are not part of history.
- **Visibility rule.** While replaying, the canvas draws an object only when its
  step is at or below *N*. Labels, measurement cards and readouts follow the
  same rule, so a readout never appears before the objects it measures.
- **Transport.** Slider, play/pause, previous/next, restart; default step
  interval of one second, adjustable; Home and End jump to the ends; arrow keys
  step; Escape exits. It works on top of presentation mode, so the chrome can
  stay hidden during a lesson.
- **Read-only.** Editing tools, drags and the inspector's editing rows are
  disabled while replaying, so hidden future steps cannot be changed blindly.
  Exiting restores the previous tool, selection and panel state.
- **Teaching affordances.** The current step's protocol description appears as
  a canvas caption, and the protocol sheet highlights and scrolls to it.

**Effort:** M (about three days).

**Exit criteria:** a twenty-step construction can be played, scrubbed and
stepped by slider and keyboard at any window size, and leaving replay restores
the sketch exactly as it was.

### Interactive HTML export (item 79)

**Goal.** One self-contained `.html` file that opens offline in any browser and
replays the construction, with no account, server, runtime or app install.

**Design.**

- **Inline SVG, no dependencies.** The file carries its geometry as inline SVG
  and a small embedded player; it makes no network requests.
- **Tagged, not rasterized.** Extend `SVGExporter` to tag each drawn group with
  its step and to emit the step descriptions, rather than rendering one image
  per step. The same `ConstructionReplay` step model feeds both the app and the
  export.
- **Player.** Slider, play/pause, step buttons, arrow keys, a `#step=7` fragment
  that opens mid-construction, and respect for reduced-motion settings. With
  JavaScript disabled the final construction is shown.
- **Poster.** The document's stored `preview.png` is embedded as a data URI, so
  the file shows a thumbnail before the geometry loads.
- **Safety.** Every label and caption goes through the existing SVG escaping, a
  content-security-policy meta forbids external sources, and no user text is
  ever interpreted as markup.
- **Parity.** The current SVG exporter's limits apply (math labels are
  approximated), and the export dialog says so rather than implying pixel
  parity with the canvas.

**Effort:** M/L (about a week).

**Exit criteria:** a replayed sketch opens offline in Safari, Firefox and
Chrome, its step order matches the app, a `#step=` link opens at that step, and
the file still shows the finished construction with scripting disabled.

### Sharing the result (item 80)

**Goal.** Hand a replay or a sketch to a class without uploading anything.

**Design.**

- The share sheet gains the HTML replay next to PDF and PNG, and the replay can
  be dragged out of the window like an export.
- A `.gso` remains shareable on its own, with its Quick Look preview intact; a
  recipient with the app can continue the construction rather than only watch
  it.
- There are no links, no accounts and nothing that expires; a shared file is
  the deliverable.

**Effort:** S.

**Exit criteria:** AirDrop or Mail delivers the replay, and a recipient without
Geometry Studio can open and step through it.

### Risks and open questions

- **Step correctness.** Custom tools, scripts and hidden helpers are where a
  replay drifts from the protocol. The single step model plus fixture-based
  unit tests for step attribution is the mitigation.
- **HTML safety.** Escaping plus a no-external-sources policy; the player adds
  no evaluator, so a crafted file cannot execute geometry code.
- **Size.** The player toggles groups rather than images, so the file grows with
  geometry; it should be checked against the stress sketch.
- Open: default step interval, and whether it is remembered per document.
- Open: should the HTML player allow pan and zoom? Recommended yes, construction
  editing no.
- Open: a future 3D scene should replay camera moves as steps too; the step
  model is dimension-agnostic, so this is additive.

## Planned — Graphing

**Why.** Function plots, the adaptive grid, derivative and integral shading,
tangents, value tables and the root and intersection finders shipped with the
Tier 2–3 graph items. What a class draws next is the rest of the curve families
(polar, parametric, implicit), expressions that follow sliders and named
functions, and analysis tools that read the plot's own domain and the visible
window instead of fixed ranges. This section records those features and the
foundation they share.

**Where it stands today.**

- Plots are `y = f(x)` only, stored as `ObjectKind.functionPlot(expression)`.
  `Expression` binds one variable `x`, `π` and `e`, and `sin cos tan asin acos
  atan sqrt abs ln log exp floor ceil round`; plot angles are radians. A leading
  `y =` or `f(x) =` is stripped; any other `=` is rejected, so implicit
  equations do not parse yet.
- `GraphFeature` (derivative, integral, tangent, value table) stores a copy of
  the source expression string, not a reference to the plot. Derivative
  sampling is fixed to x ∈ [−10, 10] at 200 samples with no discontinuity
  handling; integral shading uses 160 samples; value tables cap at 200 rows and
  take from/to/step from the inspector only. Adding an extra uses the selected
  plot, else the first visible plot.
- Roots and plot intersections scan [−20, 20] numerically and attach
  `pointOnPath` points to the first plot. Touching roots (even multiplicity,
  such as `(x − 0.37)²`) away from a sample point are missed.
- Function plots have no outline in `EvalPath` (`bounds` is nil, `distance` is
  infinite), so Core Graphics `drawFunction` (2 pt steps over the visible
  rect), Metal `appendFunction`, `GeometryEval.plotCrossings` and hit-testing
  in `SketchModel_Geometry` each sample the expression separately.
- Parameter objects exist and drive calculations, but plot expressions cannot
  read them. Script View has only `Function("…")` (alias `Plot`), and the script
  writer leaves `.graph` extras out as a comment. Help has no graph pages.

### Phase 0 — Foundations (items 83–87)

Every later feature builds on these; they also remove today's fixed-range and
copied-expression limits.

| # | Feature | Design | Where | Effort |
| --- | --- | --- | --- | --- |
| 83 | Shared sampled-curve layer | One sampler returns polyline pieces with break runs at poles and domain gaps and refines where curvature is high, cached per expression, kind, domain, zoom and `objectsRevision`. Core Graphics, Metal, hit-testing, crossings, root finding and export consume the same pieces instead of sampling separately. | new `Model/Geometry/EvalPath_Sampled.swift` or `Model/Evaluation/`; `CanvasDrawing_Objects`, `MetalCanvas`, `SketchModel_Geometry` | M |
| 84 | Graph extras reference their plot | `GraphFeature` carries the source plot `UUID` with the old expression as a decoded fallback; editing the plot updates every extra, and deleting a plot prunes its extras as it does other dependents. The script writer round-trips extras. Wire-tag change: `SketchDocument` revision 2 and a migration decoding the revision-1 string cases. | `GraphFeature.swift`, `Model/Evaluation/Families/GeometryEval_Graphs.swift`, `Model/Sketch/Construction/SketchModel_Construction.swift`, `Model/Sketch/Interaction/SketchModel_Editing.swift`, `Script_Writing.swift`, `Document.swift` migration | S–M |
| 85 | Editable expressions and validation | A function plot's expression is editable in the inspector (live parse, undoable, shown as `y = …`). `FunctionSheet` reports a parse error inline instead of only disabling Plot; function names complete. | `InspectorSections.swift`, `InspectorBindings_Editors.swift`, `FunctionSheet.swift` | S |
| 86 | Plot domain and visible-window sampling | An optional `[xMin, xMax]` per plot (default: visible window), editable in the inspector. Derivative, integral, table and root finding use the parent's domain and the visible bounds instead of constants; derivatives break at asymptotes; tables follow from/to/step without the 200-row cap. Additive decode on the plot payload. | `ObjectModel.swift`, `Model/Evaluation/Families/GeometryEval_Graphs.swift`, `Model/Sketch/Interaction/SketchModel_Geometry.swift`, inspector | M |
| 87 | Parameters and named functions in expressions | First, plot expressions resolve parameter objects by label (`a sin(b x)` updates as the slider moves; the evaluation cache is keyed on `objectsRevision` and the evaluation settings). Then named definitions `f(x) = …` stored as objects and usable in any plot or calculation (`f(2x) + 1`, derivatives of `f`). | `Expression.swift`, `Model/Evaluation/Families/GeometryEval_Graphs.swift`, script syntax, inspector | M (parameters) / L (named functions) |

**Exit criteria:** panning or zooming does not re-sample a plot more than once
per frame; editing a plot's expression updates its derivative, integral,
tangent and table; a derivative of `tan x` draws no pole spikes; `a sin(b x)`
follows two sliders; roots outside [−20, 20] and touching roots are found in the
visible window.

### Phase 1 — Classroom essentials (items 88–93)

| # | Feature | Design | Effort |
| --- | --- | --- | --- |
| 88 | Riemann sums | `GraphFeature.riemannSum(source, from, to, n, rule)` with left, right, midpoint and trapezoid rules; rectangles drawn under the curve; `n` editable in the inspector or driven by a parameter; the card shows the sum and, when the integral exists, the exact value. | S–M |
| 89 | Area between two curves | Fill and compute ∫(f − g) between two selected plots over [a, b], with intersection-aware bounds. | M |
| 90 | Extrema and inflection points | Commands scan f′ and f″ and attach labelled points like Find Roots; the root finder also catches touching roots by refining local minima of \|f\|. | S |
| 91 | Hover readout and point on curve | Hovering a plot shows `(x, f(x))` near the pointer; the Point tool on a plot creates a point attached to the curve that can be dragged along it. | S–M (needs 83) |
| 92 | Value table upgrades | Multiple functions as columns, copy as TSV/CSV, print, and rows derived from the step rather than a hard cap. | S–M |
| 93 | Graph help pages and VoiceOver | Help pages for plotting, derivative, integral, tangent, table and roots generated from the same command tables, in English and Vietnamese; a spoken plot description (expression, domain, range). | S |

**Exit criteria:** a teacher can shade a Riemann sum with 6 rectangles, show the
exact integral beside it, and drag the slider that sets `n`; a function with a
touching root at 0.37 returns that root; hovering `sin x` reads its value at the
pointer.

### Phase 2 — New curve families (items 94–97)

| # | Feature | Design | Effort |
| --- | --- | --- | --- |
| 94 | Polar plots `r = f(θ)` | New plot payload; `θ` or `theta` as the variable; θ range defaulting to 0…2π; reuses 83 and the existing polar grid and coordinate systems. Script `PolarPlot("2 sin(3θ)")`. | M |
| 95 | Parametric curves `(x(t), y(t))` | Two expressions and `t ∈ [a, b]`; covers ellipses, cycloids and Lissajous figures; same sampled path, intersections and point-on-curve. | M–L |
| 96 | Implicit curves `f(x, y) = 0` | Parse both sides as `lhs − rhs`; marching squares over the visible rect with adaptive refinement; gives conics from equations (`x^2/9 + y^2/4 = 1`), level sets and circles. Depends on 83. | L |
| 97 | Inequalities and shaded regions | `y ≤ f(x)` and bands between two curves, drawn with clipped shading; built on the implicit and region machinery. | M–L (after 96) |

**Exit criteria:** `sin(3θ)` draws a three-petal rose on the polar grid;
`(cos t, sin t)` draws a circle that a point can ride; `x^2/9 + y^2/4 = 1`
draws an ellipse; each new plot kind is in the menu, palette, script, Help and
exported formats.

### Phase 3 — Calculus studio and beyond (items 98–100)

| # | Feature | Design | Effort |
| --- | --- | --- | --- |
| 98 | Taylor polynomials | Overlay `Pₙ(x)` around a chosen centre with an editable degree; shows convergence. | M |
| 99 | Arc length measurement | Numeric ∫√(1 + f′²) over a plot's domain, reported as a measurement card. | S–M |
| 100 | Slope fields | `y′ = f(x, y)` direction field with optional RK4 solution curves from initial points; needs the two-variable expressions from 96. | L |
| — | 3D surfaces | `z = f(x, y)` follows the 3D plan below once its projection and viewport exist. | L+ |

**Exit criteria:** a Taylor overlay at *a* = 0 with degree 1, 3 and 5 visibly
tightens around `sin x`; the arc length of `x^2` over [0, 1] reads 1.479; a
slope field for `y′ = x − y` carries a solution curve through a chosen point.

### Rules for every graph feature

- New object kinds wire through the four places (`AGENTS.md §3`). New enum
  cases or changed payloads bump `SketchDocument.currentVersion` (today 1) with
  a migration and round-trip plus old-file decode tests.
- Commands join `SketchCommand` (or `ConstructCommand`), so the palette and the
  Graph menu pick them up together; titles use `String(localized:)` with
  Vietnamese entries, and `Scripts/check-strings.py` gates translations and
  references.
- Each feature lands in Script View (catalog, runner, writer, completion
  templates), Help, and a debug `--screenshot` scene showing plots and extras.
- Pure-value tests cover sampling, domain rules, root finding, the expression
  grammar, script and document migration. No new dependencies.
- Sampled plots are cached (83): a pan or zoom re-samples at most once per
  frame, and hit tests and crossings never walk the expression string per
  query.

### Risks and open questions

- **Sampling cost.** Implicit curves and adaptive sampling can dominate a frame
  on large windows. The sampled-curve cache and a cap on refinement depth are
  the mitigation; check against `--stress` and `--screenshot`.
- **Parser growth.** Named functions and two-variable expressions touch every
  consumer of `Expression` (measurements, calculations, scripts, GeoGebra
  interchange). Two-variable support should be a second entry point rather than
  a change to the one-variable evaluator.
- **Schema churn.** Item 84 and every new plot kind are wire changes; do them in
  one revision if they land together, or separate revisions if not.
- Open: which curve family comes first — polar, parametric or implicit. Polar is
  the smallest and pairs with the existing polar grid; implicit unlocks conics
  from equations and is the largest.
- Open: should parameter sliders drive plots before the classroom tools
  (88–91) or after?
- Open: whether named functions are a general definition object or scoped to
  graph expressions.

## Script command completion (item 82)

**Status:** implemented across all six phases — `Model/Script/ScriptCatalog.swift`,
`Model/Script/Completion/ScriptCompletion.swift`, `View/Script/ScriptEditor.swift`,
`View/Script/ScriptCompletionPanel.swift`, the Script commands Help topic and
the README section.

**Why.** Script View (#27) builds a construction
faster than the tools, but the language has to be remembered: ~38 commands,
their aliases and each argument type are only visible in the source. The
vocabulary is closed and already parsed by `SketchScript`, so completion can be
deterministic — no model, no learning, no network.

### Goal

IDE-style completion in both script surfaces. Typing `se` lists `Segment`
first; Return accepts it, inserts the call shape and selects the first argument.
For a text argument the selection sits inside the quotes, so choosing `Function`
and typing lands inside `Function("…")` the way `print` does in Xcode.

### Behaviour

- **Accept.** Return accepts the highlighted row; in the floating bar that
  Return must not also run the script. Tab also accepts, then advances through
  the inserted argument slots. Esc closes the list first and only then does
  what it already does (close the bar, cancel the sheet). Clicking a row
  accepts it without moving keyboard focus.
- **Trigger.** Automatic after one identifier character at a statement head,
  after `=`, `(` or `,`; ⌃Space opens it explicitly. Suppressed inside quoted
  text, after `#`, in numbers, while IME marked text is active, and after an
  Esc until the next character.
- **Templates.** A command inserts its required arguments as `<#…#>`
  placeholders, selected in order: `Segment(<#point#>, <#point#>)`,
  `Circle(<#center#>, <#point or radius#>)`, `Function("<#expression#>")`,
  `Text(<#x#>, <#y#>, "<#caption#>")`. Optional trailing arguments
  (`Intersect`, `Tangent`) are omitted; variadic `Polygon` inserts one point
  slot. Placeholders stay English with the command vocabulary; popover and
  status copy is localized.
- **Merging.** If the user already typed `(` or `)`, accepting reuses it rather
  than producing `Segment((` or `))`.
- **Incomplete snippets.** While a line holds `<#…#>` the footer says
  “Tab: next argument · Esc: finish”, and Run refuses with “Fill the
  highlighted arguments first” instead of a raw parser error.
- **Undo.** One acceptance is one undo step; Tab moves selection without
  editing.

### Contexts and ranking

| Caret position | Suggestions |
| --- | --- |
| Line start / after `=` | Commands; labels after `=` |
| `Name(▮` / after a top-level comma | Objects and nested commands that fit that argument |
| Text or number argument | No name list; the template supplies `""` or the hint |
| Inside `"…"` or a comment | Nothing |

A tolerant scanner tracks quotes, parentheses and top-level commas; it does not
call `SketchScript.statements(in:)`, which rejects a half-typed line. Each
candidate is scored: exact prefix, then case-insensitive prefix, then
camel/subsequence, then the same against aliases; kind compatibility, the
current selection and accepted-command recency break ties; canonical before
alias, shorter name, then alphabetical. Object labels match case- and
diacritic-insensitively but insert exactly. The list caps at 12 rows.

### Architecture

- **One registry.** `Model/ScriptCatalog.swift` holds `ScriptCommandID` (one
  case per command), canonical spelling, aliases, argument kinds, optional
  count, variadic flag and produced kind. The runner switches on the id with no
  `default`, so the compiler keeps the registry and the executor in step; error
  messages keep the user's typed spelling.
- **Pure engine.** `Model/Script/Completion/ScriptCompletion.swift` returns the replacement
  range, ranked suggestions and the template; it takes a value snapshot of the
  sketch so tests need no window.
- **One editor.** `View/Script/ScriptEditor.swift` wraps `NSTextView`
  (multi-line in Script View, single-line in the bar), owns caret geometry and
  key handling, and hosts a non-activating suggestion panel so the text view
  keeps first responder.
- **No ML.** Ranking is rules; “recently accepted” is an optional small MRU
  list, not a model.

### Phases

| Phase | Work | Effort |
| --- | --- | --- |
| 1 | Command registry and exhaustive dispatch, no behaviour change | S |
| 2 | Tolerant context scanner, ranking, templates and pure tests | M |
| 3 | `NSTextView` editor and suggestion panel in Script View | M/L |
| 4 | Snippet placeholders, Tab stops, delimiter merging, Run guard | M |
| 5 | Return and Escape routing for the Script View window | S/M |
| 6 | README paragraph and a Help “Script commands” page | S |

### Testing

Pure `ScriptCompletionTests` cover ranking (`se`, `pr`, aliases, subsequence),
contexts, quotes and comments, kind filtering, bound names, template snapshots
for every id, merging and Tab order. `ScriptTests` gains registry parity,
`MeasureKind` coverage and a smoke run per command. UI is checked by hand in
both surfaces, as `AGENTS.md` requires for views; the string catalog and symbol
generation are checked before committing.

### Non-goals

- Inline ghost text or completion in the ⌘K palette (the palette already
  filters fuzzily).
- Natural-language input, learned ranking or a shipped model.
- Completing optional trailing arguments or inventing geometry.

**Exit criteria:** typing a prefix in either surface, pressing Return and
Tabbing through arguments builds the command without touching the mouse, and a
sketch with hundreds of objects still opens the list instantly.

---

# 3D Mathematical Geometry — Plan

## Goal

A sketchpad for spatial geometry, in the sense a solid-geometry course or a
first course in analytic geometry means it: construct objects in three-
dimensional space, measure the distances, angles, areas and volumes they
define, and transform them, with a camera-projected viewport as the display.
The object graph is three-dimensional; projection is only how it is drawn, not
a flattening of the model.

A 3D sketch is its own document and workspace. It is not a mode of the 2D
sketchpad, and it does not treat 2D canvas annotations as part of the scene.
The existing 2D product is untouched; both share the `.gso` container, the
evaluator infrastructure and the export pipeline.

## Non-goals

- **Not a 2D drawing surface with a depth slider.** Every object lives in
  space; a planar construction is a 3D object lying in a plane.
- **Not a CAD or CAS kernel.** No CSG booleans, NURBS, fillets or symbolic
  algebra. Measurements are numeric, like the 2D sketchpad's.
- **Not a renderer for its own sake.** No materials, textures, lighting,
  shadows or post-processing.
- **No AR/VR, no 3D animation of loci.** Animation of a driver point along a 3D
  path is a follow-up, not part of this plan.
- **Hidden-line removal is not in the first release.** Filled faces are
  painter-sorted by depth; an optional depth-tested pass is Phase 4.

## What the mathematics needs

The scope is the vocabulary a solid-geometry course actually constructs and
measures. It is deliberately smaller than a CAD feature list and deeper than a
viewer.

| Family | Objects |
| --- | --- |
| Primitives | free point; point on a line, plane, sphere or planar polygon; segment, ray, line through two points; plane through three points, a point and a line, or two intersecting lines; sphere by centre and point or radius; circle as a sphere cut by a plane, or by centre, normal and radius; planar polygon; convex polyhedron |
| Constructions | midpoint; perpendicular and parallel through a point to a line or plane; foot of a perpendicular; intersection of two lines, a line and a plane, two planes (a line), a line and a sphere, a plane and a sphere (a circle), and a plane with a polyhedron (its section polygon); angle bisector inside a plane; orthogonal projection of a point onto a line or plane; circumcentre and circumsphere in a later phase |
| Measurements | distance between points; point to line and point to plane; distance between skew lines; angle between two lines, a line and a plane, and two planes (the dihedral angle); area of a planar polygon; surface area and volume of a sphere and a polyhedron; coordinates in the chosen frame |
| Transforms | reflection in a plane; rotation about a line; translation by a vector; dilation about a point. Images stay live, as the 2D transforms do |
| Frames | a 3D coordinate frame with axes and a ground grid; the unit and precision come from the document, as they do today |

Sections are a first-class construction, not a display trick: cutting a
tetrahedron or a cube with a plane must produce a polygon other measurements
can reference.

## How it fits the current architecture

The reusable half of the app is the evaluator and the object graph, not the 2D
canvas:

- **`Vec3` and `WorldBox3`** join `Vec2`/`WorldRect` in
  `Model/Geometry/Vec3.swift`: dot, cross, length, normalize, projections and
  the plane/line intersection helpers. The 2D types stay exactly as they are.
- **Evaluation happens in world space.** `GeometryEval` resolves a 3D object to
  3D geometry (a point, a ray, a plane basis, a sphere, a face list), so the
  cache keyed by `objectsRevision` still works and orbiting the camera never
  re-evaluates geometry.
- **A separate projection pass** turns world results into the existing
  `EvalResult` that `CanvasDrawing` and the Metal renderer already draw. It
  runs per frame from the camera, carries a depth for ordering, and clips
  behind the camera. This is what keeps export, print, Quick Look and the
  renderer working without a parallel drawing stack.
- **`Camera3D`** holds azimuth, elevation, distance, target, up vector and an
  orthographic/perspective flag. It lives in a `scene3D` block on
  `SketchDocument` and is excluded from undo, like pan and zoom today.
- **Hit-testing** projects candidates to the screen and compares in screen
  space; overlapping candidates are resolved by depth, then by the existing
  priority order. Labels and measurement cards are UI chrome drawn above the
  scene; they are not selectable geometry.
- **Measurements** reuse `MeasureKind`, `SketchMetrics` units and the label
  cards. New kinds cover 3D distance, skew distance, line/plane and dihedral
  angles, planar area, surface area and volume.
- **Persistence** adds a `scene` marker (`spatial`), the `scene3D` block and
  the new object cases at schema revision 2, with a no-op 1→2 migration. A 2D
  document keeps `scene` unset and decodes unchanged.

### Prerequisite: explicit wire tags

Revision 1 leans on Swift's synthesized enum encoding. Adding a dozen spatial
cases on that footing is fragile: renaming a case or argument label silently
breaks files. Phase 0 lands the explicit `kind` wire tags and the raw-tree
migration ladder first (the work formerly recorded as items 74 and 75 in this
file), with legacy dual-read for revision 1 and fixture files checked in beside
the tests.

## Phases

| Phase | Scope | Effort | Exit criteria |
| --- | --- | --- | --- |
| 0 — Prerequisites | `Vec3`/`WorldBox3`, plane and line algebra, `Camera3D` and the projection pass, the `scene: spatial` marker, explicit kind tags and the migration ladder, revision 2 fixtures | L (~1.5 weeks) | A revision-1 2D file still opens unchanged; a spatial scene decodes and round-trips; projection and plane/line math are covered by pure tests. |
| 1 — Points, lines, planes | 3D point/segment/ray/line/plane, orbit and pan, depth-aware picking, labels, save/open and PNG/PDF export | L (~2 weeks) | A tetrahedron and a cube can be drawn from points, lines and planes, orbited, selected, styled, saved, reopened and exported. |
| 2 — Solids and measurement | Sphere, circle, planar polygon, convex polyhedron, plane sections, painter-sorted faces, distance/angle/area/volume, units | L (~2 weeks) | A cube cut by a plane yields a section polygon whose area is measurable; a sphere reports radius, surface area and volume; a dihedral angle reads live. |
| 3 — Constructions and transforms | Perpendiculars, parallels, feet, intersections, bisectors, reflections in a plane, rotations about a line, translations, dilations; drag constraints; inspector editors; command palette; undo names; construction protocol | L (~2 weeks) | A full solid-geometry construction can be built, edited, transformed, undone and described, with every object reachable from the inspector. |
| 4 — Quality and interchange | Optional depth-tested rendering, camera presets (front, top, right, isometric), GeoGebra 3D import/export with lossy-copy warnings, orbit performance with `--stress`, accessibility descriptions | M/L (~1.5 weeks) | A `.ggb` containing 3D elements imports or reports exactly what was skipped; orbit stays interactive on the stress scene; VoiceOver reads 3D definitions. |

Total: roughly 9 weeks of focused work; solid geometry with measurement is
usable after Phase 2, and the construction/transform depth lands in Phase 3.

## Design decisions to settle before Phase 1

- **Orthographic or perspective default.** Recommended: orthographic, because
  parallel projection keeps the incidence and parallelism a spatial
  construction teaches and makes equal lengths look equal. Perspective is a
  camera option.
- **Own document type.** Recommended: a spatial document marked
  `scene: spatial`, not a flag on a 2D sketch. It keeps the 3D vocabulary out
  of the 2D inspector and makes "3D only" checkable.
- **What a drag changes.** Recommended: the point moves in the plane through
  it parallel to the screen; a modifier locks the drag to its defining plane or
  to one world axis. A drag must never silently change a coordinate the
  construction does not name.
- **Depth ordering.** Recommended: painter order for filled faces, nothing
  reordered for lines and points; labels are always chrome. Hidden-line removal
  is Phase 4 and opt-in.

## Risks and mitigations

- **Depth ambiguities in picking.** Two points can project to one pixel.
  Resolution is front-most depth, then the existing priority order; an optional
  depth indicator in the status bar can name the candidate before selection.
- **Numeric fragility in spatial constructions.** Skew-line distance, dihedral
  angles and plane intersections are ill-conditioned near parallelism. The
  evaluator's epsilon rules apply, and the pure-test suite gets deliberate
  near-degenerate cases.
- **Projection cost during orbit.** Evaluation is cached in world space and
  only projection reruns; the `--stress` harness grows an orbit mode in Phase 4
  and the plan moves to coarser projection only if the numbers demand it.
- **Schema growth.** Phase 0's explicit tags, migration ladder and fixtures are
  the mitigation, as with any new object family.
- **Scope drift toward CAD.** Sections and constructions are in; booleans and
  freeform surfaces stay out. A polyhedron is a face list, not a B-rep kernel.
- **Interchange mismatch.** GeoGebra's 3D vocabulary is wider than this build
  will support; unknown elements keep being skipped with the existing warning
  path.

## Open questions

- Convex polyhedra only, or general simple polyhedra from Phase 2? Recommended:
  convex first, with the face list able to hold general polyhedra later.
- Are cones and cylinders in scope, or is sphere-plus-polyhedron enough for a
  first solid-geometry release? Recommended: defer; a cone is a surface and
  brings a second intersection family.
- Same app target with a second document type, or a separate 3D app? Recommended:
  same target, separate document scene, so transforms, units, export and Quick
  Look stay in one codebase.
- Should a spatial sketch offer a 2D "unfolded net" export for polyhedra?
  Recommended: not in this plan; it is a separate projection feature.

---

## File format — `.gso`

The native document is a deterministic ZIP archive holding a
`document.json` and a stored `preview.png`; the schema is revisioned and the
reader repairs duplicate IDs, invalid values and stale marks. GeoGebra `.ggb`
is a secondary import/export format, and Settings > General > Files chooses
which container new sketches use.

Status: revision 1, implemented. This section is the contract for the app's
native document: the container, the JSON schema, compatibility, and the limits
the reader enforces.

### At a glance

| Item | Value |
| --- | --- |
| Native extension | `.gso` |
| Container | ZIP archive, `document.json` plus stored `preview.png` |
| UTI | `com.geometrystudio.gso`, conforms to `public.zip-archive` |
| MIME | `application/vnd.geometrystudio.gso+zip` |
| Document marker | `"format": "com.geometrystudio.gso"` |
| Schema revision | `"version": 1` |
| Secondary format | GeoGebra `.ggb` (ZIP + XML), import and save |
| Removed format | `.gsp` (no read or write support) |
| Default in new installs | `.gso`; a Settings choice can prefer `.ggb` |

### Container

A `.gso` file is an ordinary ZIP archive. The app writes it with a fixed DOS
timestamp, so encoding the same sketch twice produces identical bytes for a
given preview render.

```text
Sketch.gso
├── document.json      # required, UTF-8, pretty-printed, sorted keys
└── preview.png        # optional, rendered on save for Quick Look
```

The reader looks for `document.json` by name without expanding the other
entries. `preview.png` is rendered on native saves at
`SketchExportMetrics.previewSize` and read only by the bundled
`SketchPreviewExtension` Quick Look provider; loading never reads it, so a
damaged preview cannot refuse the document and archives written before
previews existed simply preview generically. Entries other than these two are
ignored by this reader.

The archive is **not** a directory package. It is a single regular file, so
`DocumentGroup`, autosave, Versions, tabs and the Finder all keep working as a
normal document.

### `document.json`

```json
{
  "format": "com.geometrystudio.gso",
  "version": 1,
  "title": "Untitled Sketch",
  "objects": [],
  "settings": {},
  "marks": {},
  "customTools": []
}
```

| Key | Type | Meaning |
| --- | --- | --- |
| `format` | string | Stable marker. Missing in old files, defaulted to the current marker. A different value is refused. |
| `version` | integer | Schema revision. A newer revision is refused, never downgraded. |
| `title` | string | Sketch title shown in the window and export panels. |
| `objects` | array | The object graph, described below. |
| `settings` | object | Canvas, units, precision and interaction settings. Every key has a default. |
| `marks` | object | Mirror, centre, angle, ratio and vector marks used by transforms. |
| `customTools` | array | Reusable constructions saved with the sketch. |

#### Object

```json
{
  "id": "6E2A5F7C-8B1D-4B7A-9A0B-4E1D2C3B4A59",
  "kind": { "midpoint": { "a": "…", "b": "…" } },
  "label": "D",
  "showLabel": true,
  "visible": true,
  "style": {},
  "arcFill": "none",
  "offset": { "x": 0, "y": 0 },
  "position": { "x": 1.5, "y": -2 },
  "order": 12,
  "isLocked": false,
  "groupID": null
}
```

`id` and `kind` are the only required keys. Every other key has a documented
default, because older sketches predate them.

The object vocabulary is `ObjectKind`. Revision 1 uses Swift's synthesized
enum encoding: the Swift case name is the discriminator, argument labels are
payload keys, and an unlabeled associated value is `_0`.

```json
"kind": { "freePoint": {} }
"kind": { "midpoint": { "a": "…", "b": "…" } }
"kind": { "measurement": { "_0": "distance", "refs": ["…", "…"] } }
"kind": { "construction": { "_0": { "perpendicularBisector": { "a": "…", "b": "…" } } } }
```

Those names are the on-disk schema. **Do not rename a case or an argument
label without a schema revision and a migration.** Adding a new case is also a
reader-visible change and must bump `version` (an older build would otherwise
salvage the file and drop the unknown object).

Coordinates are world units where 100% zoom is 72 points per inch. Units,
precision and scale live in `settings`, never in stored geometry.

#### References

Parents are referenced by UUID inside `kind`. A load-time check counts
references to missing objects but keeps the referring object, because deleting
user data is worse than drawing nothing. Transform marks and custom-tool
outputs are pruned when they name a missing id.

Duplicate object IDs are replaced on load, keeping the first object that
claimed the id. This is what keeps the evaluator's id dictionary total.

### Compatibility policy

- Optional field with a sensible default → no revision bump.
- New object kind or union case, renamed key, changed meaning, new required
  entry → bump `version` and add a migration step.
- A reader refuses a `version` newer than `SketchDocument.currentVersion`.
  It never removes keys it does not understand and then writes the file back.
- Revision 1 is the first `.gso` schema. There is no `.gsp` reader; that
  format was removed deliberately.
- Unknown keys are not preserved by an older reader. Do not use an older
  build to round-trip a file written by a newer one.

### Detection

`SketchSnapshot.decode` decides by content, not by extension:

1. ZIP archive:
   - `document.json` present → native sketch.
   - `geogebra.xml` (or another `.xml`) present → GeoGebra import.
   - anything else → refuse as an unrecognised archive.
2. Bare XML with a `<geogebra>` root → GeoGebra import.
3. Anything else → refuse.

This matters because `.gso` and `.ggb` are both ZIP archives. A `.gso` file
must never be routed into the GeoGebra importer.

### Reading limits

The ZIP reader enforces these limits while inspecting and expanding an
archive:

- at most **4,096** entries;
- at most **64 MiB** per expanded entry;
- at most **256 MiB** total expanded size;
- no duplicate entry names;
- no absolute names, `..` components, backslashes or NUL bytes;
- no encrypted entries;
- no ZIP64 or multi-disk archives;
- store and deflate only;
- CRC-32 verified for every entry read.

These limits are deliberately conservative, and the archive stores no large
assets today.

### Salvage and repair

A damaged `document.json` is salvaged object by object. If at least one object
decodes, the window opens the recovered sketch and explains what happened.
The strict path refuses a newer revision before salvage.

After decoding, the document goes through a repair pass:

- duplicate IDs are replaced;
- non-finite positions, offsets, radii, parameters and graph ranges are reset;
- style widths, sizes, opacity and tick counts are clamped;
- transform marks that name missing objects are cleared;
- custom-tool outputs that name nothing in their template are removed.

A one-shot “Sketch Checked” alert reports repairs. Dangling parent references
are counted but not deleted.

### Interchange

GeoGebra `.ggb` remains a secondary format:

- opening a `.ggb` imports its construction into a native document;
- opening a `.ggb` and saving writes a `.ggb` again;
- File > Export GeoGebra… writes a `.ggb` and reports skipped objects;
- Save As can choose `.ggb`, but it refuses to write when the exporter would
  drop objects. Use the explicit Export command for a warned lossy copy. The
  native `.gso` is the lossless format.

Settings > General > Files selects the default for new sketches and Save As.
The preference key is `documents.defaultFormat`; values are `geometryStudio`
and `geoGebra`; the default is `geometryStudio`.

### Tools

```sh
unzip -l Sketch.gso
unzip -p Sketch.gso document.json
unzip -t Sketch.gso
```

The archive uses standard DEFLATE (ZIP method 8) and has been checked with
`unzip -t`, so any ordinary ZIP tool can inspect it.

### Implementation record

| # | Work | Where | Effort |
| --- | --- | --- | --- |
| 69 | Replace `.gsp` with the `.gso` ZIP container, `document.json` entry, format marker and content-based detection | `SketchFileDocument.swift`, `ZipArchive.swift`, `Info.plist` | M |
| 70 | Harden the archive reader: names-only index, CRC verification, duplicate/unsafe-name checks, size and entry limits, ZIP64 refusal | `Service/Interchange/ZipArchive.swift` | M |
| 71 | Route any ZIP by its entries, so a `.gso` is never mistaken for a `.ggb` | `GeoGebraFile.swift`, `SketchFileDocument.swift` | S |
| 72 | Remove duplicate-ID trap, add the load-time repair pass and the one-shot “Sketch Checked” note | `GeometryEval.swift`, `Document.swift`, `DocumentWorkspace.swift` | M |
| 73 | Add the default-format preference (`.gso` or `.ggb`) and apply it to new documents and Save As | `AppPreferences.swift`, `View/Settings/SettingsView.swift`, `SketchFileDocument.swift` | S |
