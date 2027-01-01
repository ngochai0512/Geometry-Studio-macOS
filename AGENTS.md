# AGENTS.md — Working Agreement

This file instructs AI coding agents working in this repo. Humans: `README.md` is the product doc; this is the collaboration contract. Keep both current — when a rule below is violated and it hurts, fix the code; when a rule is wrong, fix this file.

**Always update the docs when the project changes.** A behavior, layout, file, UI copy or build change is not finished until `README.md`, `AGENTS.md`, `PLAN.md` and `RELEASING.md` — whichever describe it — are updated to match.

## Orientation

Read this before exploring; it saves a full README pass.

- Native macOS SwiftUI app: a dynamic geometry sketchpad (points, lines, circles, polygons, constructions, measurements, transforms, a graph). Built for Apple silicon; macOS 27 floor.
- Build system: two descriptions, one source of truth per job. `Package.swift` defines the executable and test targets and drives `swift build`, `swift test` and `swift run`. `project.yml` (XcodeGen 2.46) generates `GeometryStudio.xcodeproj`, the app target that carries `Info.plist`, the exported `gso` document type and the icon. The checked-in project also carries the settings Xcode writes when it upgrades the file (upgrade check, dead-code stripping, string-catalog symbols, script sandboxing, scheme version). Never hand-edit build settings in either; CI validates and builds the project as checked in, so do not regenerate over an Xcode upgrade. Moving or renaming a source file does require the checked-in project's file list to follow: add or move the files in the target through Xcode's project navigator, which preserves the upgrade settings. After any such change, check that `plutil -convert xml1` reads `project.pbxproj` and that `xcodebuild -list` still resolves the target.
- Entry point: `main.swift` → `GeometryStudioApp.main()` in `App/GeometryStudioApp.swift`. That file must not gain `@main` while `main.swift` exists — two entry points do not compile.
- Layering (model–view–controller–service), one concern per file:
  - `Model/Geometry/` — value types and math, no document state: `Vec2.swift` (`Vec2`, `WorldRect`), `EvalPath.swift` (sampling, distance, bounds), `EvalPath_Intersections.swift`, `EvalPath_Clipping.swift` (`clipLine`, marquee intersection), `Expression.swift`, `Style.swift` (`RGBA`, `ObjectStyle`, dash/shape, `CanvasTheme`/`CanvasPalette`), `MathLabel.swift` (`MathLabel`, label styles and the draw-path cache), `Units.swift` (`LengthUnit`, `AngleUnit`, `SketchMetrics`), `GridMetrics.swift` (grid step, tick plan, label density) and `GridMetrics_Labels.swift` (label and number text).
  - `Model/Objects/` — the object vocabulary the document stores. `ObjectModel.swift` holds `ObjectKind` and `SketchObject`; the kind enum stays in one declaration because Swift cannot split an enum across files and its Codable shape is the on-disk format. The supporting definitions live beside it: `MeasureKind.swift`, `TransformKind.swift`, `TransformSpec.swift` (spec, marks and their point references), `ConstructionKind.swift`, `VectorKind.swift`, `CoordinateKind.swift`, `ArcFill.swift`, `GraphFeature.swift`.
  - `Model/Document/` — `Document.swift` (`CanvasSettings`, `SketchDocument`, revision and salvage), `DocumentRepair.swift` (load-time repair), `SketchTemplate.swift` (the starter sample and its hand-off).
  - `Model/Preferences/` — `AppPreferences.swift` (new-sketch defaults and preference keys), `ToolKeyBinding.swift` (customizable tool shortcuts) and `AppearancePreferences.swift` (`AppearanceFamily` and appearance defaults).
  - `Model/Sketch/` — `State/` holds `SketchModel.swift` (stored state, lifecycle, document accessors), `SketchModel_Objects.swift`, `SketchModel_Undo.swift` and `SketchTool.swift` (tool modes and hints); extensions only add behaviour and live by area: `Interaction/` (`Geometry`, `Snapping`, `SelectionTransforms`, `HitTesting`, `Editing`, `Clipboard`, `Dragging`, `ToolActions`, and the pure `SketchClipboardCodec`) and `Animation/` (`Animation`) and `Construction/` (`Construction`, `ConstructionAvailability`, `ConstructionExtras`, `Graph`, `CustomTools`, `Measurement`, `SelectionMetrics`, `Transforms`). Every extension file is named `SketchModel_<Concern>.swift`.
  - `Model/Evaluation/` — core files at the top: `GeometryEval_Cache.swift` (`EvalResult`, `EvalCacheBox` and its spatial index), `GeometryEval.swift` (dispatch, resolution, intersections and the id/path accessors), `GeometryEval_PlotIntersections.swift` (plot sampling, root refinement and snap previews); one file per evaluation family lives in `Families/`: `GeometryEval_{Shapes,Constructions,Measurements,Formatting,HotText,Transforms,Graphs,Loci,Definition}.swift`.
  - `Controller/` — interaction state and input: `CanvasInteractionState.swift` (observable drag/hover/marquee/handle state) and `CanvasGestures.swift` (pointer, drag and zoom gestures) and `CanvasGestures_Support.swift` (right-click tracker, marquee, handles, cursor and object menu).
  - `Localization/` — `Strings.swift` plus `Strings_{Status,Undo,Script,Help}.swift` (localized status, undo, help and UI strings shared by every layer) and `Copyright.swift` (copyright year derived from the calendar).
  - `Service/` — side effects and I/O: `Document/` (`SketchFileDocument.swift` — the observable SwiftUI `Document` wrapper and snapshot/archive codec; `SketchFileType.swift` — exported `UTType` declarations; `RecoveryStore.swift` — crash-recovery checkpoints), `Export/` (`SketchExportFormat.swift`, `SketchRenderOutput.swift`, `SketchExporter.swift`, `SVGExporter.swift`, `SVGExporter_Objects.swift`, `SVGExporter_Grid.swift`), `Interchange/` (`ZipArchive.swift`, `GeoGebraFile.swift`, `GeoGebraXML.swift`, `GeoGebraElement.swift`, `GeoGebraImporter.swift`, `GeoGebraImporter_Commands.swift`, `GeoGebraExporter.swift`, `GeoGebraExporter_XML.swift`), `Printing/` (`SketchPrinter.swift`, `SketchPrintView.swift`), `Debug/` (`Screenshot.swift` — headless render path, `StressRunner.swift` — evaluation benchmark).
  - `View/` — `Workspace/` (`ContentView.swift` plus `ContentView_{Toolbar,Input}.swift`, `DocumentWorkspace.swift`, `SketchStatusBar.swift`, `FlowChips.swift`, `HostingWindowReader.swift`), `Canvas/` (`SketchCanvas.swift`, `SketchCanvas_Interaction.swift`, `CanvasDrawing.swift` plus `CanvasDrawing_{Grid,Axes,Objects,Overlay,Chrome,Paths,CoordinateSystems,GridPreviews,ChromePreviews,ObjectPreviews}.swift`), `Commands/` (`CommandCatalog.swift`, `ConstructCommand.swift`, `CommandPaletteTypes.swift`), `Inspector/` (`InspectorView.swift`, `InspectorSections.swift` plus `InspectorSections_{Actions,Styling,Layers}.swift`, `InspectorBindings.swift` plus `InspectorBindings_{Predicates,Editors,Points}.swift`), `Script/` (`ScriptSheet.swift`, `ScriptWindowController.swift`, `ScriptEditor.swift`, `ScriptEditorCoordinator.swift` plus `_Completion`/`_Highlighting`, `ScriptEditor_Support.swift`, `ScriptCompletionPanel.swift`), `Sheets/` (one file per sheet or panel: `AddTextSheet.swift`, `FunctionSheet.swift`, `CalculationSheet.swift`, `CircleRadiusSheet.swift`, `CommandPalettePanel.swift`, `UndoHistorySheet.swift`, `ProtocolSheet.swift`, `CustomToolsSheet.swift`, `SheetFooter.swift`, `AboutView.swift`), `Settings/` (`SettingsView.swift`, the five pane views `Settings{General,Appearance,Units,Canvas,Shortcuts}Tab.swift`, plus `LaunchAtLogin.swift`, `ScriptKeyRecorder.swift` and `ToolKeyRecorder.swift`), `Help/`.
  - `Model/Script/` — script text: `Script.swift` (shared types), `Script_Parsing.swift`, `Script_Diagnostics.swift` (live diagnostics), `Script_Writing.swift`, `Script_Running.swift`, `Script_Running_Helpers.swift`, `Script_Syntax.swift`, `ScriptCatalog.swift`, `ScriptKeyBinding.swift` (remappable shortcut chords and their preference codec), and `Completion/` (`ScriptCompletion.swift` plus `_Ranking`, `_Scanner`, `_Templates`, and `ScriptSnippet.swift`).
  - `App/` — the composition root: `GeometryStudioApp.swift` (document scene), `FocusedSketchModel.swift` (active window for menus), `SketchCommands.swift` (menus), `Notifications.swift`; bundle resources in `App/Info.plist` and `App/Assets.xcassets`. Shared localization strings live in `Localization/Strings.swift`.
- `SketchModel` extensions cannot add stored properties: new `@Published` state belongs in `Model/Sketch/State/SketchModel.swift`; behavior goes in the extension file matching its area under `Model/Sketch/`.
- Object graph: `SketchObject` is identified by `UUID`; parents are referenced by `UUID` inside `ObjectKind` (e.g. `.transformed(source:spec:)`, `.locus(driver:target:)`). `GeometryEval` resolves parents before children on every redraw. Pass IDs, never object references.
- Persisted shape: `SketchDocument { format, version, objects, settings, marks, title, customTools }`, written as pretty-printed, sorted-key JSON inside a `.gso` ZIP archive (`document.json`). The document carries a schema revision (`SketchDocument.currentVersion`) and migrates older revisions while decoding; models decode missing keys with their defaults, so a new field does not invalidate old sketches. Refuse a revision from a newer build instead of dropping keys. `.gsp` is no longer read or written; `.ggb` is a secondary import/export format.
- Object-kind wire tags are part of the file format: `ObjectKind`, `ConstructionKind`, `VectorKind`, `GraphFeature` and `TransformSpec` use synthesized enum coding in revision 1, so renaming a Swift case or argument label breaks saved sketches. Bump the revision and add a migration for any such rename, and for every new enum case an older reader cannot draw.
- Defaults: the original used inches, hundredths and degrees. This build deliberately defaults new sketches to centimetres; keep hundredths and degrees.
- Third-party dependencies: none. Standard library and system frameworks only.

### Quick Pre-flight

Before saying "done": build, exercise the screenshot path, confirm zero new warnings, and update the docs for every change they describe (see the rule at the top). Full checklist in section 9.

### Codebase Knowledge Graph

A Graphify knowledge graph of this project lives in `graphify-out/`
(`graph.json`, `GRAPH_REPORT.md`).`graph.html` is a human visualization; use the CLI queries instead.

**When to use it.** Use the graph first for structural questions:
- Architecture: "how does X work?", "what are the main components?"
- Dependencies: "what calls/uses/imports X?", "what connects A to B?"
- Impact analysis: before changing a shared component, find everything that depends on it.

Use plain grep or direct file reads for exact strings or a single known file.

**How to query.**
- `graphify query "<question>"` for a scoped subgraph
- `graphify explain "<symbol>"` for one node and its connections
- `graphify path "<A>" "<B>"` for how two things connect
- Read `graphify-out/GRAPH_REPORT.md` only for a broad overview at the start of a task. Don't load `graph.json` directly.

**Trust and verification.**
- Edges tagged `EXTRACTED` come directly from the source.
- Edges tagged `INFERRED` are resolved guesses. Verify them in the actual code before relying on them.
- A missing edge does not prove two components are unrelated (dynamic calls, runtime wiring).
- Use the graph to find where to look, then read those files before editing.

**Keeping it fresh.**
- If you edited code, or pulled or checked out changes, since the graph was built, run `graphify update .` before querying it.
- If a query returns results that contradict the current code, run `graphify update .` and retry.
- For a full rebuild, run `/graphify .`

### Reference Docs

Primary sources for anything unfamiliar. Where a rule below is stricter than a doc, the rule below wins.

| Area | Reference |
| --- | --- |
| Swift language | https://developer.apple.com/documentation/swift |
| API naming & design | https://www.swift.org/documentation/api-design-guidelines/ |
| SwiftUI | https://developer.apple.com/documentation/swiftui |
| AppKit (`NSSavePanel`, `NSOpenPanel`, `NSImage`) | https://developer.apple.com/documentation/appkit |
| Swift Package Manager | https://www.swift.org/documentation/package-manager/ |
| Human Interface Guidelines | https://developer.apple.com/design/human-interface-guidelines/ |
| Core Graphics geometry | https://developer.apple.com/documentation/coregraphics |
| Swift Testing (when a test target exists) | https://developer.apple.com/documentation/testing |

Verify API availability against the macOS 27.0 floor (section 5) before using a symbol; ask first if it is newer.

## 0. Clean-Room and Provenance

This project is an independent implementation, not a port. The code and its tests are the record of the behavior this build implements and the values it uses.

- Do not copy code, strings, artwork or other resources from another application into this repo.
- Do not name or cite another product's internals — symbols, addresses, extracted resources — in code, comments or docs. Record behavior and values only.
- The `.gso` files this app writes are its own ZIP container with a JSON document inside. Never claim a binary format from another app is read or written, and do not add a decoder that pretends to. `.ggb` is the GeoGebra interchange format, not the native format.

## 1. Verify, Don't Assume

- When finding or fixing a bug, inspect carefully — do not guess. Read the actual code path and reproduce or otherwise verify the failure before changing it.
- Read the code before changing it. Never edit from memory of an earlier turn.
- Use the two build paths directly, with no wrapper scripts:

  ```sh
  # Package targets: fast loop, tests and the headless render
  swift build
  swift build -c release
  swift test
  swift run GeometryStudio
  ./.build/debug/GeometryStudio --screenshot /tmp/geometry-studio.png
  # The screenshot runner is compiled into debug builds only.

  # App bundle: Info.plist, exported gso type, icon. Regenerate only after a
  # deliberate project.yml change: this command overwrites Xcode's in-place
  # upgrade settings in the checked-in project.
  xcodegen generate
  open GeometryStudio.xcodeproj
  xcodebuild -project GeometryStudio.xcodeproj -scheme GeometryStudio -configuration Debug build
  ```

  Both paths compile the same `GeometryStudio/` sources; keep both green. The checked-in project is not disposable any more: it holds the settings Xcode wrote when it upgraded it, so build it as checked in and treat regeneration as a deliberate spec change.

- Tests cover the pure-value core: `swift test` runs the `GeometryStudioTests` suite. They use no windows, timers, files or network — keep them that way.
- If a build fails because a nested sandbox blocks SwiftPM's manifest or the compiler's macro plugin server, stop and report it. Do not add sandbox-bypass flags such as `--disable-sandbox` (section 2).
- Automated visual checks use `--screenshot` in a debug build. It must keep working without activating the app or stealing focus; a normal `swift run` does activate it, so don't leave one running in a background job. One `--screenshot <file>` writes one scene, or several scenes (`--scene a,b`, repeated `--scene`, or `--scene all`) write `<scene>.png` inside the directory it names. Debug builds also carry `--stress [count]`, which prints evaluation timings for a synthetic sketch and exits; like the screenshot path it is compiled out of release builds and measures without asserting a budget.
- After any change: rebuild and confirm zero new warnings. The warning bar is zero — today's warning is tomorrow's build error.
- When behavior is in question, the existing code and its tests win over "how other geometry apps do it". Do not quietly substitute a standard convention for a documented behavior.
- If a check fails, investigate the failure itself — don't "fix" it by weakening the check, unless it is provably wrong (then say so explicitly).

## 2. Small, Reversible Steps

- **Do not commit or push until the user says so.** Implement, verify, and stop with the working tree dirty. Committing, amending, rebasing, tagging, stashing and pushing all require an explicit instruction in the turn that asks for them; a request to build, fix or refactor something is not permission to commit. When the work is ready, report it and say what the commit would contain — then wait.
- One idea per change. Refactors stay behavior-identical; features stay minimal; never mix the two in one diff.
- Pure moves before behavior edits: relocate code first (build green), then change it (build green again).
- Never commit secrets, credentials, or local-only config. Respect `.gitignore` (`.build/`, `.swiftpm/`, `DerivedData/`, `opencode.json` are already ignored).
- Never run destructive or irreversible git commands (e.g. `git reset --hard`, `git clean -fd`, `git checkout -- .`, `git push --force`, `git branch -D`, `git stash drop`, `git rebase` on pushed commits or on main). If one seems necessary, stop and ask first, and describe what would be lost.
- Never try to disable, bypass, escape or loosen the sandbox such as "-disable-sandbox" or any equivalent parameters like that.
- Never skip hooks or amend someone else's commit.
- Never run `sudo`, `rm -rf`, or `defaults write` / `defaults delete`. Don't touch system settings or files outside the repo.
- Only touch files/folders explicitly named in the task or a path the user gives you. If a task seems to require anything outside that scope, stop and ask rather than assuming it is in bounds.
- Off-limits without an explicit ask: `Package.swift` (target layout and manifest), `project.yml` (bundle identity, resources and app settings), `.gitignore`. Structural changes here invalidate the build or the record of what was verified.

### File Deletion Policy

- Always ask for permission (via the dialog in OpenCode) before deleting a file that has become unnecessary after a refactor.
- If the user says no, do not delete it.
- If the user says yes, don't hard-delete — move it to the parent folder of the project it came from.
  - *Illustrative example:* a superseded `GeometryModel.swift` goes to `~/Desktop`, not the bin. Apply the same pattern (project folder → its parent) to whatever project you are in.

## 3. Architecture Hygiene

- **Reuse before writing.** Code should be reusable, and new code must not overlap something that already exists: search first, then call or extend the existing helper, type, switch, formatter or view instead of copying or re-implementing it. If two blocks differ only in a small detail, parameterise the shared one rather than forking the body. One concept has one home (for example `ObjectKind.kindWord`, `SketchScript.describe`, `Strings`).
- Geometry math lives in `Model/Geometry/`. Views never do geometry: `CanvasDrawing` draws what `GeometryEval` returns and `SketchModel_Geometry` owns screen↔world conversion; `ContentView` presents.
- Adding an object kind touches four places, and all four are part of the change: an `ObjectKind` case (`Model/Objects/ObjectModel.swift`), a `GeometryEval` branch (`Model/Evaluation/`, by family), drawing plus hit-testing (`View/Canvas/CanvasDrawing*.swift`, `Model/Sketch/Interaction/SketchModel_Geometry.swift`), and the inspector/measure UI (`View/Inspector/`, `View/Workspace/ContentView*.swift`). Adding the enum case alone ships a half-object that Codable accepts and the canvas cannot draw.
- Units, precision and scale have single sources: `SketchMetrics`, `LengthUnit`, `AngleUnit`, `CanvasSettings`. Never re-derive `72`, `2.54`, or `0.01` at a call site.
- Undo: mutate through `SketchModel`; call `checkpoint()` before a change that should be undoable. Snapshots capture `objects` and `selection` only — settings and `title` are outside history, so don't promise undo for them. Views must not append to model arrays directly.
- Persistence: property names in `SketchDocument`, `SketchObject`, `CanvasSettings`, `ObjectStyle` are the on-disk keys. Renaming one silently discards user data. Add a new property **with a default** instead; the decoder runs without a version field to migrate against.
- Coordinate space: model coordinates are world points where 100% zoom is 72 points per inch. Screen↔world conversion lives in `SketchModel_Geometry`; don't bake zoom or pan into stored geometry.
- Viewport vs document: pan and zoom live in `SketchModel.viewport` (`@ObservationIgnored`) and are announced only through `viewportRevision`, which just the canvas and the zoom menu read. Actions read the merged `model.settings`; only `commitViewportToDocument()` (debounced after movement pauses) writes the viewport into `document.settings`, and callers that persist or serialise early use `model.documentWithViewport`. Don't read `settings.scale`/`.center` in another view body — it would not observe viewport changes, and reading the document there would re-introduce per-tick re-renders. The evaluation cache keys on `EvalCacheBox.SettingsKey` (units, angle mode, precision, zoom), never on view-only settings. SwiftUI's `Canvas` renderer is not re-run merely because an `@Observable` body invalidates, so `SketchCanvas` captures its `observedDrawingState` in the renderer closure (every viewport or drawing-input change must reach that tuple). Offscreen renderers and tests pass `tracksPointer: false` so no AppKit overlay is created inside `ImageRenderer`.
- `Model/Geometry/Style.swift` imports SwiftUI and AppKit for the `color`/`nsColor` bridges and the canvas tokens, and `Model/Geometry/MathLabel.swift` imports SwiftUI for the attributed math-label builder; `Model/Geometry/Vec2.swift` imports CoreGraphics for `cg`. Keep new math types in `Model/Geometry/` free of view types so the core stays testable without a window.
- `--screenshot` is a debug-build contract used by automated checks; release builds compile the runner out. Keep the flags, the frame count, and the no-activation behavior working.
- No dead code, no commented-out code, no "temporary" hacks without a one-line note saying when they go away. Delete rather than comment out.

## 4. Dependencies

- The project has no third-party dependencies, and that is a feature: it builds with Xcode command-line tools alone. A new SPM dependency requires explicit approval before adding — propose it with a one-line reason, don't add one silently while solving an unrelated problem.
- Prefer the standard library or system frameworks. Pin any approved dependency to an exact version range; never "latest" or unbounded.
- Removing a dependency is its own reviewable step — don't bundle it with a feature or refactor commit.

## 5. Toolchain

- `swift-tools-version: 6.4`; Swift 6 language mode (strict concurrency); minimum deployment target macOS 27.0; builds `arm64` on Apple silicon. Keep `MACOSX_DEPLOYMENT_TARGET` at 27.0: Xcode's "recommended" upgrade rewrites it to `$(RECOMMENDED_MACOSX_DEPLOYMENT_TARGET)`, which is the SDK's floor (14.0 under Xcode 27), not the app's. CI fails if that happens.
- XcodeGen 2.46 generates `GeometryStudio.xcodeproj` from `project.yml`; `project.yml` is the scaffold, but the checked-in project is authoritative for the settings Xcode writes during an in-place upgrade. Build and commit the project as Xcode leaves it; do not regenerate over an upgrade. CI validates the checked-in `objectVersion` (77 floor, no upper bound) and deployment target, and generates only the spec, into a scratch directory. Run `xcodegen generate` only after a deliberate `project.yml` change, then re-apply Xcode's upgrade prompts.
- Xcode 27 or later builds the app target (`objectVersion` 77 or newer), because only it ships the macOS 27 SDK. Xcode is still optional for the package targets: `swift build` and `swift test` must keep working without opening the project, and both paths compile the same sources.
- The compiler expression-time threshold is pinned to 110 seconds: `Other Swift Flags` in `project.yml` for the app target, and `-Xswiftc -Xfrontend -Xswiftc -solver-expression-time-threshold=110` on the CI and release `swift build` / `swift test` steps. Keep those in sync. If an expression still times out, split the expression; do not raise the threshold to hide it.
- If local Xcode and the command line differ, say which one you built with rather than silently reporting a result from the other.
- The app bundle declares `com.geometrystudio.gso` (conforms to `public.zip-archive`) and owns `.gso` files. It also embeds `SketchPreviewExtension` (in `PreviewExtension/`), a Quick Look preview extension for that type returning the archive's `preview.png` entry; the extension target compiles `ZipArchive.swift` from the app sources and nothing else. `UTType.geometryStudioArchive` mirrors that declaration so the open and save panels filter correctly under `swift run` too. Bundle identifier `com.geometrystudio.GeometryStudio` and marketing version `0.1.0` are provisional.
- The app target has no entitlements and no App Sandbox yet. The Quick Look extension is sandboxed (`com.apple.security.app-sandbox` and read-only user-selected files) because Quick Look hosts preview extensions in its sandbox, and its `Info.plist` sets `QLIsDataBasedPreview` so the system calls the `QLPreviewProvider` instead of expecting a view controller. Signing is automatic/ad-hoc, and notarization is not set up (item #9). Do not claim the app itself is sandboxed or notarized. Printing uses AppKit's print panels; enabling App Sandbox later also needs the printing entitlement. Ad-hoc debug builds log an App Intents registration error (`com.apple.linkd.autoShortcut`, NSCocoaErrorDomain 4097) at launch: macOS attempts optional Shortcuts registration, an ad-hoc signature has no team application identifier, and linkd rejects it. It does not affect the app, and a Development Team signature makes it disappear.

## 6. Conventions

- **Indentation:** 4 spaces, one level per nesting. No tabs, no trailing whitespace. (This codebase uses spaces; do not convert it to tabs.)
- **No one-line code** where it hurts readability. Chains of modifiers, multiple statements, and closures with a real body go multi-line, one modifier per line. 
- **Exceptions — one-line is allowed only for these:**
  - A single trailing closure with a short body, e.g. `.filter { !$0.isLocked }`.
  - Subscript or optional-chaining access, e.g. `item?.position ?? .zero`.
- **Style for SwiftUI properties:**

  Good:
  ```swift
  Image(nsImage: icon)
      .resizable()
      .frame(width: 96, height: 96)
      .clipShape(RoundedRectangle(cornerRadius: 20))
  ```

  Bad:
  ```swift
  Image(nsImage: icon).resizable().frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 20))
  ```

- **Style for conditional statements and control flows if there are more than 3 conditions**:
```
if condition1,
   condition2,
   condition3,
   condition4 {
    // ...
} else {
    // ...
}
```

- **Style for enum cases:**
  Good:
```swift
    case distance
    case length
    case perimeter
    case circumference
    case angle
```

  Bad:
```swift
    case distance, length, perimeter, circumference, angle
```

- **Style for computed variables with switch-statement:**
```swift
var title: String {
    switch self {
    case .distance:
        return "Distance"
    case .length:
        return "Length"
    case .perimeter:
        return "Perimeter"
    }
}
```
Exception: if multiple cases return to the same value, you can use commas to separate them:
```swift
var typeCheck: Bool {
    switch kind {
    case .freePoint, .pointOnPath, .midpoint, .intersection:
        return true
    case .segment, .ray, .line, .perpendicular, .parallel, .angleBisector,
        .circle, .polygon, .functionPlot, .transformed, .locus:
        return true
    default:
        return false
    }
}
```

- **Files and types:** `UpperCamelCase` types, one primary type per file where the file is named after it. A new subsystem gets its own file; `SketchModel` behavior belongs in the extension file matching its area. A type split across several files names them `Type_Concern.swift` with an underscore — never `Type+Concern.swift`, which is awkward in paths and in the project file. New folders follow the model–view–controller–service tree above; a view does not import a service, and a service does not mutate the model.
- **Comments:** every function, method and initializer has a `///` doc comment that says what it does in plain language: a short summary, then how only where that helps the reader. Aim for 1–3 lines; a genuinely complex function may use up to 4. Keep the technical values a reader needs (units, tolerances, limits, named constants), drop the rest. A function with several responsibilities gets a one-line `//` comment before each block, named after that piece of work (for example `// Resolve the object under the pointer.`). Never restate a line of code. When a value comes from a fixed default, cite the constant that defines it (`CanvasSettings.default`, `SketchMetrics.pixelsPerCentimetre`) instead of re-explaining the derivation. No process markers (`NEW`, ownerless `TODO`, conditional-free `FIXME`).
  Each file header contains a small comment that covers what the file does.
- **Magic numbers:** name them in `SketchMetrics` or the relevant enum. A literal is acceptable only where the surrounding expression is the definition.
- **Accessibility:** icon-only controls get labels; selection state is exposed; nothing clips at larger text sizes — prefer minimum sizes over fixed frames.
- **UI text:** user-facing copy is product copy — don't "improve" wording unprompted; flag inaccuracies instead.
- **API currency:** do not use deprecated or soon-to-be-deprecated APIs. Prefer current alternatives; check the symbol against macOS 27 availability.
- **#Preview macros:** every SwiftUI files should have them. 

## 7. Error Handling

- SwiftUI's `DocumentGroup`/`Document` owns opening and saving. `SketchSnapshot.decode(from:)` throws on unreadable files and falls back to `SketchDocument.salvage` for partly damaged ones; the window surfaces that once. Do not reintroduce hand-rolled open/save panels. Interactive failures still report through `statusMessage`. Never crash and never fail silently.
- `try?` and empty `catch` blocks require a one-line comment explaining why ignoring the error is safe.
- Decoding must tolerate a missing new field. Never add a non-optional `Codable` property without a default value; that turns every previously saved sketch into an error. When a change cannot be additive, bump `SketchDocument.currentVersion` and add a step to its migration ladder.
- No force-unwraps or `try!` in model or math code. `!` is acceptable only where the invariant is local and obvious within a few lines.
- Don't dump raw `localizedDescription` into a panel without review; it is technical text, not product copy.

## 8. Testing

- The test target is `GeometryStudioTests`, built from `GeometryStudioTests/` and linked with `@testable import GeometryStudio`. Do not add a second test target without a reason.
- Keep the suites pure-value: `EvalPath` intersections (line/line, line/circle, circle/circle), `Expression` parsing and evaluation, unit conversion, `GeometryEval` parent ordering and its evaluation cache, document round-trip. Construct `SketchObject` values directly.
- Fuzz tests live in `FuzzTests.swift` and take a fixed seed, so a failing case reproduces exactly and no run depends on the system generator or the clock.
- A new pure type arrives with a test in the matching suite. UI behavior is verified with `--screenshot`, never by adding test infrastructure that needs a window.
- Determinism: no windows, no timers, no wall-clock, no filesystem.
- Compare doubles with a tolerance of `1e-7`, matching the dedupe threshold already used in `EvalPath`.
- Rendering is verified with `--screenshot` and an eyeball check, never with pixel assertions or performance timing.

## 9. Definition of Done

Before reporting a change as finished, confirm all of the following:

- [ ] `swift build` succeeds with zero new warnings.
- [ ] `project.yml` still generates into a scratch directory, and the checked-in app target builds with zero new warnings.
- [ ] `swift test` passes — or the report says which suite could not run and why.
- [ ] The screenshot path still runs in a debug build: `--screenshot /tmp/geometry-studio.png` writes a non-empty PNG.
- [ ] No dead code, commented-out code, or unexplained temporary hacks left behind.
- [ ] New code calls or extends existing helpers instead of duplicating them (see §3 “Reuse before writing”).
- [ ] Persisted `Codable` shape changed additively only, or not at all.
- [ ] New object kinds are wired through all four places in section 3.
- [ ] No new dependency added without approval (section 4).
- [ ] No deprecated API introduced (section 6).
- [ ] Docs updated for every change they describe (`README.md`, `AGENTS.md`, `PLAN.md`, `RELEASING.md`) — always update the docs when the project changes.
- [ ] Nothing committed, amended, tagged or pushed unless the user asked for it in this turn (section 2).
- [ ] Commit message follows the Conventional style in section 11 — drafted in the report, not applied until asked.

If any box can't be checked, say so explicitly in the report rather than omitting or hiding it.

## 10. Communication

- Plan mode means read-only: observe, analyze, propose. Never edit, run write-shaped commands, or change configs while planning.
- Ask when scope is ambiguous (granularity, defaults, irreversible choices); otherwise decide and state assumptions briefly.
- If stuck on a requirement that can't be resolved by stating an assumption — especially anything irreversible or security-relevant — stop and ask rather than guessing.
- Report in this shape: what changed (files), why, how verified (build result, screenshot path), what's left. Short and factual.
- Push back when asked to do something harmful — deleting or weakening checks to go green, committing secrets, claiming compatibility with another app's file format, or copying another app's resources in. Explain why, and offer the safe alternative instead of just refusing.

## 11. Commits & PRs

- Nothing here happens until the user asks. Prepare the change, leave it uncommitted, and offer the message (section 2).
- Suggesting is not committing. When the user says 'suggest commit message', it means suggesting.
- Conventional style: `type(scope): imperative summary` — e.g. `feat(locus): sample the driver path into a traced target`.
- Types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`.
- Body (when non-trivial): what moved, why, verification line. Pure refactors state "no behavior change" explicitly.
- One logical change per commit — don't bundle a refactor and a feature, and don't spread one change across unrelated commits. You need to split commits when there are features and refactors mixed together.
- PRs: one logical change, targeting `main`, with what/why/how-verified and any unchecked DoD boxes.

## 12. Shipping Status

A bundle target exists: `project.yml` generates the Xcode app with `Info.plist`, the exported `gso` document type, an icon, and version `0.1.0`. CI (`.github/workflows/ci.yml`) builds the package, runs the tests, builds the app, packages a DMG and runs the screenshot check. Tagged `v*` releases archive the checked-in project, sign and notarize when the secrets exist, and otherwise publish a clearly marked unsigned zip plus a DMG; see `RELEASING.md`. Still missing: a signing identity and notarization secrets in this repo, Sparkle updates and a versioning policy beyond tags. The bundle identifier, icon and marketing copy are provisional, and `project.yml` is a design decision — propose structural changes before building them. The product name, icon and marketing copy still need their own trademark and legal review before distribution.
