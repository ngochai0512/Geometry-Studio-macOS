# PLAN — Feature Backlog

Feature plan for Geometry Studio, written 2026-11-16. Effort is rough: **S** ≤ 1 day, **M** 1–3 days, **L** 1–2 weeks. Nothing here is committed to a date.

Anyone adding a new **object family** (arc, mark, vector, table, picture, button) must land it in all four places: `ObjectKind` (`Model/Objects/ObjectModel.swift`), `GeometryEval` (`Model/Evaluation/GeometryEval.swift`), drawing plus hit-testing (`View/Canvas/CanvasDrawing.swift`, `Model/Sketch/SketchModel_Geometry.swift`), and the inspector/measure UI (`View/Inspector/InspectorView.swift`, `View/Workspace/ContentView.swift`). See AGENTS.md §3.

## Status snapshot

Implemented today: 10 tools, construction and measurement commands, 4 transforms, graph with function plots and snapping, an unbounded Core Graphics grid with adaptive per-axis 1-2-5 spacing, a persistent inspector (layers, style, definitions, editable coordinates, radius, length and angle), labels and captions, animation, tracing with fading tails and a configurable length, adaptive loci, calculations, named undo/redo with history menu (80 deep) and an undo history panel, custom tools saved with the sketch, versioned `.gso` archive save/open (a ZIP holding readable `document.json`), document-based windows with autosave, Versions, Open Recent and tabs, crash-recovery checkpoints that reopen where you left off, window restoration and Stage Manager-ready full screen, preferences for new sketches, printing with page setup, export to vector PDF, SVG and PNG, an XcodeGen-built app bundle with exported `gso` type and icon, CI plus tagged GitHub releases, `--screenshot` mode, arc fills, circle by radius, a hand/pan tool, a construction protocol, measurement tables, hot text in captions, a double-click object action menu and a script view with a floating command bar, smart guides, angle snapping, an isometric grid, a persistent layer list with search/filter/lock/order, in-place label editing, on-canvas transform handles, duplicate and cross-document copy/paste, onboarding tips with a built-in triangle sample, a command palette, live drag and creation readouts and selection area/perimeter, a share sheet for PDF and PNG, a Quick Look preview from the stored
preview image, an evaluation cache and hit-test grid, seeding fuzz tests, canvas themes with an automatic dark mode and custom tints, math label markup, VoiceOver object descriptions with keyboard nudging and space-panning, and a presentation mode. GeoGebra `.ggb` remains a secondary import/export format, and Settings can make it the default for new sketches; `.gsp` is no longer read or written.

Missing outright: iterations, pictures, pages, parametric plots.

## Tier 1 — Foundations (unblocks everything else)

| # | Feature | Why it matters | Where it lands | Effort | Done |
| --- | --- | --- | --- | --- | --- |
| 1 | Document schema version + migration | `SketchDocument` is unversioned; one new non-optional field breaks every saved sketch, because synthesized `Decodable` requires keys even when the property has a default | `Model/Document.swift` | S | [x] |
| 2 | Real document app: `DocumentGroup`, autosave, Versions, Open Recent, multiple windows and tabs | A single `WindowGroup` with hand-rolled `NSOpenPanel` gave no autosave, Versions, recents or window tabs | `App/GeometryStudioApp.swift`, `View/Workspace/DocumentWorkspace.swift` | M | [x] |
| 3 | App bundle, Info.plist, exported `gso` UTType, icon | Without it `UTType(filenameExtension: "gso")` returns `nil`, so panels filter as archives; no Dock identity | `project.yml`, `App/` | S | [x] |
| 4 | Preferences window: default units, precision, angle unit, canvas defaults | Preferences were hidden inside the inspector, and every new sketch reset to the same defaults | new `Settings` scene | S | [x] |
| 5 | Printing: `NSPrintOperation`, page setup, print preview | Printing was not implemented at all | `Service/Printing/` | M | [x] |
| 6 | Export: PDF (vector), SVG, PNG @2x| A geometry tool's output goes into papers and slides; currently there is no way to get a picture out | new `Service/Export/` | M | [x] |
| 7 | Undo polish: coalesce drags into one step, name actions, history menu | Every `checkpoint()` was one opaque step, and a click without movement pushed a no-op | `Model/Sketch/SketchModel.swift` | S | [x] |
| 8 | Error handling: alerts for failed open/save, corrupt-file recovery | Errors only reached `statusMessage` and were easy to miss | `Model/SketchFileDocument.swift` | S | [x] |
| 9 | CI and release: build/test on push, signed and notarized `arm64` `.app` to GitHub Releases | Nothing existed; blocks distributing at all. Sparkle updates need an EdDSA keypair and appcast, deferred | `.github/workflows/` | M | [x] |
| 10 | Docs truth pass: README/MECHANICS claimed animation, tracing and loci were absent — they had shipped | Misleading for users and for future agents | `README.md`, `MECHANICS.md` | S | [x] |

Deferred within Tier 1: window appearance moved to #45, where the canvas theme lives; the Preferences window covers units, precision, angle unit and new-sketch canvas defaults. Sparkle updates remain a follow-up to #9 until an EdDSA keypair and appcast URL exist.

## Tier 2 — Geometry parity

| # | Feature | Where it lands | Effort | Done |
| --- | --- | --- | --- | --- |
| 11 | Arcs: arc on circle, arc through 3 points | four places | M | [x] |
| 12 | Arc interior, sector and segment fills | four places | M | [x] |
| 13 | Arc angle and arc length measurements | `MeasureKind`, `GeometryEval` | S | [x] |
| 14 | Persistent marks: mirror, center, angle, ratio, vector (replacing modal dialogs) | `ObjectKind` + inspector | M | [x] |
| 15 | Circle by center + numeric radius | `SketchModel_Construction` | S | [x] |
| 16 | Parameter / slider objects | `ObjectKind` | S | [x] |
| 17 | Tangents (point→circle, circle→circle), perpendicular bisector, radical axis | `GeometryEval`, `SketchModel_Construction` | S/M | [x] |
| 18 | Polar distance/direction, abscissa/ordinate, coordinate distance | `MeasureKind` | S | [x] |
| 19 | Vector objects, vector sum and difference | `ObjectKind`, canvas arrows | S | [x] |
| 20 | Tick marks, angle-marker styles, richer point shapes and sizes | `Model/Geometry/Style.swift`, `CanvasDrawing` | S | [x] |
| 21 | Construction protocol: ordered list of every construction step | `View/Sheets/SketchSheets.swift` (ProtocolSheet) | S | [x] |
| 22 | Describe / Information tool: click an object, read its definition | `Model/Evaluation/GeometryEval_Definition.swift` + inspector | S | [x] |
| 23 | Measure-all, and label placement rules | `GeometryEval.measurement` | S | [x] |
| 24 | Coordinate systems as objects: multiple axes, polar grid, per-graph units | `ObjectKind` + `CanvasDrawing` | M | [x] |
| 25 | Graph extras: derivative and integral shading, tangent at x, root/intersection solver, value table | `Model/Geometry/Expression`, model extensions | M | [x] |

Item 18: abscissa, ordinate, polar distance/direction and coordinate distance are implemented. Coordinate distance uses the origin and unit of a selected coordinate-system object when one is in the selection; otherwise it uses the document axes and unit.

Item 12 ships as two fill modes on the arc object: Sector (centre wedge) and Segment (chord cap). The three command strings do not map to three distinct regions here.

## Tier 3 — Signature features

| # | Feature | Where it lands | Effort | Done |
| --- | --- | --- | --- | --- |
| 26 | Custom tools: save a construction as a reusable tool, toolbox of user tools, persisted in the document | `Model/Document/Document.swift` + `SketchModel_Construction` + Tools sheet | L | [x] |
| 27 | Script View: textual script of a construction, copy/print script, run script | new `Model/Script.swift` | M/L | [x] |
| 28 | Iterations: iterate a construction to depth, iterated images, increase/decrease depth, final-orbit view | new `Model/Iteration.swift` | L | [ ] |
| 29 | Measurement tables: sample a driver point along its path and tabulate the selected measurements | `ObjectKind`, `GeometryEval` | M | [x] |
| 30 | Object action menu: double-click an object for edit, hide, lock, duplicate, layering, animate, trace and delete | `Controller/CanvasGestures.swift` | S/M | [x] |
| 31 | Hot text: measurements embedded in prose, live-updating | `GeometryEval`, `SketchSheets` | M | [x] |
| 32 | Pictures: embed PNG/JPEG, move, scale, rotate, transform | `ObjectKind` + asset storage (needs #1) | M | [ ] |
| 33 | Multiple pages per document, page thumbnails | `SketchDocument`, document UI | M | [ ] |
| 34 | Parametric plots and plotted points | `EvalPath`, `Expression` | M | [ ] |
| 35 | Motion controller: play/pause, speed, direction, animate along a path | `SketchModel_Animation` | S/M | [x] |
| 36 | Locus upgrades: adaptive sampling, gooseneck handling, trace fade and length | `SketchModel_Animation`, `GeometryEval_Loci` | S/M | [x] |
| 37 | Hot links and hyperlinks inside text | text object | S | [ ] |

Item 29 ships as a sampled table: six rows across the driver's path, with the driver's coordinates and each selected measurement. Item 30 ships as the object action menu on double-click rather than a canvas button object. Item 31 embeds values with `{{name}}`: the name is a measurement, calculation, parameter or angle's label, or its printed card name plus a short id suffix when it has no label, and Insert Value in the Add Text sheet writes the token. Item 36 samples a locus adaptively around curved and gooseneck intervals, and traces fade with a configurable length in both the Core Graphics and Metal renderers.

## Tier 4 — Modern macOS

| # | Feature | Effort | Done |
| --- | --- | --- | --- |
| 38 | iCloud Drive sync (ubiquitous container) | M | [ ] |
| 39 | Shortcuts and App Intents: New sketch, Open sketch, Export PNG | S | [ ] |
| 40 | Share sheet (`ShareLink`) for PNG and PDF | S | [x] |
| 41 | Services menu, and drag and drop in/out (drop an image becomes a picture object) | S | [ ] |
| 42 | AppleScript / JXA dictionary (`sdef`) | M | [ ] |
| 43 | Quick Look preview for `.gso` (`QLPreviewProvider`) | M | [x] |
| 44 | Spotlight indexing of sketch titles | S | [ ] |
| 45 | Dark-mode-aware canvas, theme presets, custom paper tints | S | [x] |
| 46 | Full localization via String Catalog; RTL canvas mirroring | M | [ ] |
| 47 | Accessibility: VoiceOver object descriptions, keyboard-only construction, high contrast | M | [ ] |
| 48 | Window state restore, tabs, Stage Manager behaviour | S | [x] |
| 49 | Math labels: superscripts, subscripts, Greek, overline, arc notation | M | [x] |
| 50 | Presentation mode: hide chrome, full screen, page through | S | [x] |

Item 47 is partial: VoiceOver object descriptions and the Escape/arrow/Space keyboard support are in; high contrast and full keyboard-only construction are not. Item 43's extension is a data-based preview (`QLIsDataBasedPreview`) and is sandboxed, both of which Quick Look requires before it calls the provider.

## Tier 5 — Editing and UX depth

| # | Feature | Effort | Done |
| --- | --- | --- | --- |
| 51 | Smart guides: snap to midpoints, intersections, parallels, perpendiculars while drawing | M | [x] |
| 52 | Angle snapping increments, adjustable grid types (square, polar, isometric) | S | [x] |
| 53 | Object browser: search, filter by kind, groups, lock, layer reorder | M | [x] |
| 54 | In-place label editing with drag handles | S | [x] |
| 55 | On-canvas transform handles (rotate, scale) instead of dialogs | M | [x] |
| 56 | Duplicate (⌘D), copy/paste across documents, paste in place | S | [x] |
| 57 | Templates and New Document gallery: blank, grid, polar, triangle demo | S | [ ] |
| 58 | Onboarding, tips, sample gallery | M | [x] |
| 59 | Command palette (⌘K) for constructions and measurements | S | [x] |
| 60 | Undo history panel | S | [x] |
| 61 | Live measurement HUD while dragging | S | [x] |
| 62 | Selection info bar: area and perimeter of the current selection | S | [x] |

Item 55 collects the free-point ancestors of the selection, so a selected polygon, circle or measurement also shows handles; derived geometry follows those points. Item 53 provides front/back layer order rather than free drag-reordering. Item 60 lists named steps and travels through them with the existing undo/redo stack. Item 57's gallery was removed at request; the welcome sheet still offers one built-in triangle sample.

## Tier 6 — Performance and robustness

| # | Feature | Effort | Done |
| --- | --- | --- | --- |
| 63 | Spatial index for hit-testing (was a linear scan on every drag) | S/M | [x] |
| 64 | Incremental evaluation cache keyed by object revision (was recomputed per redraw) | M | [x] |
| 65 | Stress harness: 10k objects, evaluation timing report (`--stress`) | M | [x] |
| 66 | Fuzz tests for `Expression` and `EvalPath` | S | [x] |
| 67 | Golden-image rendering tests (the screenshot path already exists) | M | [ ] |
| 68 | Crash-safe autosave and reopen-last-document | S | [x] |

Items 63 and 64 share one `EvalCacheBox`: it holds the evaluated results and each
object's conservative extent, keyed by `objectsRevision` and the canvas settings.
An unchanged sketch reuses both, and the hit test narrows its scan through a
uniform grid built from the finite extents; text, angles, rays and function plots
have no finite box, so they are always considered rather than risk a missed hit.
Nothing is skipped until the box holds an extent for every object. Item 65 is a
debug-only reporter (`--stress [count]`) that prints evaluation timings; it
asserts no budget, because §8 keeps timing out of the test suite, and item 67
stays open for the same reason. Item 66's fuzz tests use fixed seeds so a failure
reproduces exactly.

Item 68 writes a recovery checkpoint in Application Support five seconds after
the last edit, keyed by a stable hash of the file path (or `untitled`), and
offers it on the next launch only when it is newer than the file and differs
from what the window shows; a normal exit clears every checkpoint, so one that
survives means the previous run ended abnormally. The same first window of a
launch reopens the last file-backed sketch when window restoration restored
nothing, using the SwiftUI `openDocument` action and closing its own
placeholder; a second titled window suppresses that, so a restored session is
never duplicated.

## File format — `.gso`

The native document is a deterministic ZIP archive holding a
`document.json` and a stored `preview.png`; the schema is revisioned and the reader repairs duplicate
IDs, invalid values and stale marks. GeoGebra `.ggb` is a secondary
import/export format, and Settings > General > Files chooses which container
new sketches use.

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
previews existed simply preview generically. Future revisions may add
`assets/<uuid>.<ext>` without changing the document schema; a revision that
does must state the new entry contract here.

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

These limits are deliberately conservative. Pictures will need a reviewed
increase, and preferably an incremental archive writer, before large assets
are stored.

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

### Implementation backlog

| # | Work | Where | Effort | Done |
| --- | --- | --- | --- | --- |
| 69 | Replace `.gsp` with the `.gso` ZIP container, `document.json` entry, format marker and content-based detection | `SketchFileDocument.swift`, `ZipArchive.swift`, `Info.plist` | M | [x] |
| 70 | Harden the archive reader: names-only index, CRC verification, duplicate/unsafe-name checks, size and entry limits, ZIP64 refusal | `Service/Interchange/ZipArchive.swift` | M | [x] |
| 71 | Route any ZIP by its entries, so a `.gso` is never mistaken for a `.ggb` | `GeoGebraFile.swift`, `SketchFileDocument.swift` | S | [x] |
| 72 | Remove duplicate-ID trap, add the load-time repair pass and the one-shot “Sketch Checked” note | `GeometryEval.swift`, `Document.swift`, `DocumentWorkspace.swift` | M | [x] |
| 73 | Add the default-format preference (`.gso` or `.ggb`) and apply it to new documents and Save As | `AppPreferences.swift`, `SettingsView.swift`, `SketchFileDocument.swift` | S | [x] |
| 74 | Explicit `kind` wire tags with a legacy dual-read and a revision bump | `ObjectModel.swift`, `Document.swift` | M | [ ] |
| 75 | Raw-tree migration ladder and embedded revision fixtures | `Document.swift`, `DocumentTests.swift` | M | [ ] |
| 76 | `assets/`, pictures and pages inside the archive | `SketchFileDocument.swift`, new asset store | L | [ ] |
| 77 | Quick Look, Spotlight and App Intents over the documented schema | `Service/`, `App/` | S/M | [ ] |

## Deliberately not building

- **DRM, activation, purchase licensing.** Zero product value for a sketchpad.
- **Java applet export.** Superseded by the vector and SVG export in #6.
- **A binary document schema inside `.gso`.** The container is a standard ZIP; the document inside is JSON. `.gso` is not a binary geometry format.
- **A legacy AppKit bridge.** SwiftUI covers the same surface.
- **Real-time multi-user editing.** Cost far exceeds the value for a sketchpad.

## Recommended sequence

1. **Phase A — shippable (Tier 1, ~2 weeks).** Versioning → document app → bundle and UTType → preferences → printing → export → undo/error handling. Everything else depends on these.
2. **Phase B — parity (items 11–20, ~2 weeks).** Arcs and their fills, marks, tangents, vectors, missing measurements. Closes the gap in the geometry vocabulary.
3. **Phase C — signature (items 26–33, ~4 weeks).** Custom tools, scripts, tables, action buttons, pictures, pages. This is what makes it a sketchpad rather than a geometry editor.
4. **Phase D — differentiators (items 34–50).** iCloud, Shortcuts, Quick Look, accessibility, localization, presentation mode.

## Best value per day of work

#1 versioning · #3 bundle and UTType · #21 construction protocol · #22 describe tool · #26 custom tools · #39 App Intents · #51 smart guides · #56 duplicate and paste · #63 spatial index.
