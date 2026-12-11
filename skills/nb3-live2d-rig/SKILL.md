---
name: nb3-live2d-rig
description: >-
  End-to-end workflow to turn a single anime character illustration (original.png)
  into a zero-SDK, 60-120+ FPS interactive Live2D-Style WebGL2 Rig Viewer with
  native RGBA layer splitting via Nano Banana 3, automated transparent cropping
  and alignment (rig_config.json), 4 second-order spring-damper physics systems,
  zero-ghosting 70ms blinking, rigid facial subgroup anti-drift rigging, 18 studio
  parameters, OBS transparent mode, and built-in watermark-free video recording.
  Use this skill whenever the user asks to split an anime illustration into
  Live2D layers, rig a 2D character for interactive 2.5D web preview, or fix
  common Live2D web rigging artifacts (eye drift, blink ghosting, collar seams,
  shoulder skating, low FPS).
---

# Nano Banana 3 -> Zero-SDK Live2D Rig Viewer

Turn a single anime illustration (`original.png`) into a production-ready, zero-SDK WebGL2 Live2D Studio web app with built-in 60 FPS video export.

## Directory Layout

- Prompt templates & quota rules: [layer-prompts.md](./references/layer-prompts.md)
- Pitfalls & pixel/render remediation guide: [troubleshooting.md](./references/troubleshooting.md)
- Auto-alignment script: [align_layers.ps1](./scripts/align_layers.ps1)
- Auto-trim & neck feathering script: [trim_assets.ps1](./scripts/trim_assets.ps1)
- Zero-SDK WebGL2 3-column Studio viewer template: [viewer_template.html](./resources/viewer_template.html)

## End-to-End Procedure

### Phase 1: Native 4-Channel RGBA Layer Splitting (Nano Banana 3)
1. Save the source illustration as `original.png` in the target project folder and create `assets/`.
2. Follow the 12-layer manifest and hard rules in [layer-prompts.md](./references/layer-prompts.md) to split the illustration via `image-generator` (Nano Banana 3):
   - Layer `01_bg_sky.png`: opaque inpainted background (character removed).
   - Layers `02` through `10` (11 files): **native 4-channel RGBA transparent PNGs** (`background="transparent"`), no checkerboard, no solid fill, no cast shadows, locked to a consistent portrait/landscape aspect ratio across all layers.
   - **Quota protection**: Instruct each `image-generator` subagent to perform **a single pass only** (no automatic v2/v3 retries) and dispatch in batches of 4-6 to avoid HTTP 503/429 rolling 5-hour quota limits.
3. Verify every generated layer's pixel format (`Format32bppArgb`, background `Alpha == 0`) and build a composite preview comparing directly against `original.png`.
4. If any hair crown is clipped, strands intrude across the eyes/cheeks, or a minor patch (`08_mouth_open.png`) was blocked by quota, apply the zero-quota pixel fixes in [troubleshooting.md](./references/troubleshooting.md) before proceeding.

### Phase 2: Auto-Alignment, Tight Transparent Cropping & `rig_config.json`
1. Measure exact anatomical anchor points (`pivotX`, `pivotY`) on a coordinate-grid composite of the character:
   - `02_hair_back` / ponytail: hair tie / knot.
   - `04_strap`: top attachment point on sleeve/clothing.
   - `06_earrings`: split into independent left/right earlobe `subPivots`.
   - `Head Group` (`05_face_base`, `06_earrings`, `07_eyes_*`, `08_mouth_*`, `09_hair_front`): **buried deep inside the collar/neck base** so turning never exposes a bottom edge.
   - `10_foreground` arm/prop: **locked directly to the shoulder/cuff junction** (prevents shoulder skating).
2. Run [align_layers.ps1](./scripts/align_layers.ps1) to detect drift vs `original.png` and generate the initial `rig_config.json`.
3. Run [trim_assets.ps1](./scripts/trim_assets.ps1) to:
   - Back up full-canvas layers to `assets_full/`.
   - Feather the buried neck base of `05_face_base.png` (`6px` vertical alpha fade) and trim any stray collarbone protruding beyond the collar boundary.
   - Auto-crop all transparent PNGs to their tight opaque bounding box `+ 2px` safety margin and write exact `crop: { x, y, w, h }` coordinates into `rig_config.json` (typically reduces texture VRAM and fragment overdraw by **70-80%**).
4. Scan `07_eyes_open.png` and `07_eyes_closed.png` column-by-column to find the zero-alpha vertical gap between both eyes (`splitX`) for independent left/right eye opening & single-eye Wink.

### Phase 3: Zero-SDK High-FPS WebGL2 Studio Viewer (`index.html`)
Copy and adapt [viewer_template.html](./resources/viewer_template.html) to `index.html` in the project root, updating canvas dimensions, eye `splitX` / vertical centers (`cyL`, `cyR`), mouth center, blush coordinates, and collar shadow position for the character. Preserve these mandatory engineering invariants:

1. **60-120+ FPS Zero-Allocation WebGL2 Pipeline**:
   - Context flags: `alpha: true, premultipliedAlpha: false, depth: false, stencil: false, preserveDrawingBuffer: false, powerPreference: 'high-performance'`.
   - Pre-allocate one `VAO` + static `UV`/`Index` buffers (mapped to `crop`) + reusable `Float32Array` per mesh slot; upload dynamic positions via `gl.bufferSubData` only (zero per-frame heap allocations).
   - Keep the 2D debug overlay canvas hidden (`display: none`) and skip `clearRect` whenever wireframe mode is off. Throttle right-panel slider DOM updates to ~15Hz.
   - Append `?v=${Date.now()}` to `rig_config.json` and all image fetches to prevent stale browser caching.
2. **Anti-Drift Rigid Facial Subgroup & Seam-Free Collar**:
   - Render `05_face_base` **behind** `03_body_base` (so the collar naturally masks the neck base) while keeping `06_earrings`, `07_eyes_*`, `08_mouth_*`, and `09_hair_front` above `03_body_base`.
   - Overlay a subtle head-angle-reactive soft radial shadow at the collar/collarbone junction.
   - Bind `05_face_base + blush + 07_eyes_* + 08_mouth_*` to one unified rigid facial plane (`fillHeadPlaneSlot`) sharing subtle 2.5D skew (`hSkewX`/`hSkewY`) and foreshortening (`hScaleX`/`hScaleY`). Hard-clamp relative eye/mouth shift to **`±1.5px` max** (and set `gaze = 0` in Auto Demo) so eyes never slide onto the nose bridge.
   - Pin `09_hair_front` crown parallax weight to `0` at the top edge so hair never detaches when looking down.
3. **Zero-Ghosting 70ms Blink & 4 Independent Springs**:
   - Never crossfade `eyes_open` and `eyes_closed` simultaneously. Use a mutually exclusive 3-stage state machine: `70ms` vertical squish of `eyes_open` (`scaleY: 1.0 -> 0.15`) -> single-frame swap to `eyes_closed` (`45ms`) -> swap back to `eyes_open` with `85ms` `ease-out-back` rebound.
   - Pin `10_foreground` tightly to its shoulder/cuff pivot (`±6.5px` max translation), driving foreground 2.5D depth via shoulder-anchored rotation + perspective breathing scale.
   - Attach 4 second-order spring-damper ODEs (`ponytail` 6x12 mesh, `hair_front` 6x10 mesh, `strap` 4x10 mesh with boosted tail whip weight, `earrings` dual pendulums) plus Wind force.
4. **3-Column Studio UI & Watermark-Free Video Export**:
   - Top bar: FPS badge, Mouse Follow, 16s Auto Demo, Mesh & Pivots toggle, 50% `original.png` overlay, 4 backgrounds (`sky`, `black`, `green`, `transparent` + `?obs=1` clean mode), Reset View/Params, **`● Record Character`** (`canvas.captureStream(60)`) & **`● Record Studio UI`** (`getDisplayMedia`).
   - Left panel: 6 expressions, 6 procedural motions, interactive Part Layer visibility checklist, wheel zoom & right-drag pan.
   - Right panel: 18 real-time parameters (Head X/Y/Z, Eye L/R, Gaze X/Y, Mouth, Blush, Body X/Z, Breath, Foreground Parallax, Spring Elasticity, Ponytail/Strap/Earrings amplitude, Wind) + single-layer X/Y/Scale calibration & `rig_config.json` export.

### Phase 4: Verification & Local Preview Server
1. Start a local HTTP server on an unused port (check `netstat -ano` first to avoid colliding with other local demos):
   ```powershell
   python -m http.server 8766 --directory "<project-dir>"
   ```
2. Verify both preview URLs:
   - Full Studio: `http://localhost:8766/index.html`
   - Clean OBS Browser Source (true alpha transparency): `http://localhost:8766/index.html?obs=1`
3. Visually verify composite alignment (rest, blink, open mouth, and extreme head tilt) before handing off.
