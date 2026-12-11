# Battle-Tested Pitfalls & Remediation Cookbook

Nine real production pitfalls encountered while turning single anime illustrations into zero-SDK WebGL2 Live2D avatars, along with exact pixel-level and shader/math fixes.

---

## 1. Nano Banana 3 Rolling Quota Exhaustion (HTTP 429 / 503)
- **Symptom**: Later layers fail with `RESOURCE_EXHAUSTED (code 429)` (~5-hour reset window) or `UNAVAILABLE (code 503)` when launching 12+ parallel subagents that auto-retry v2/v3 passes.
- **Prevention**: Explicitly forbid automatic v2 retries in subagent prompts and dispatch in batches of 4-6.
- **Zero-Quota Remediation**:
  - *Residual artifact on a large layer* (e.g., dangling strap still present on `03_body_base.png`): erase it cleanly using the isolated strap layer's alpha mask or a smooth polygon with `CompositingMode.SourceCopy` transparent fill.
  - *Missing small expression patch* (e.g., `08_mouth_open.png`): read the closed mouth's exact bounding box, head tilt angle, lip tint, and lineart color, then render a 4x supersampled antialiased anime patch downsampled to 1x.

## 2. Aspect Ratio & Generative Drift / Recentering
- **Symptom**: `generate_image` supports discrete aspect ratios (e.g., `3:4` `864x1152`) rather than arbitrary ratios like `4:5`; generative edits on isolated parts (`09_hair_front`) sometimes shift downward and zoom in, covering the eyes.
- **Remediation**: Lock all layers to one consistent aspect ratio, always keep untouched full-canvas copies in `assets_full/`, generate a side-by-side comparison sheet against `original.png`, and calibrate scale/offset/rotation before rigging.

## 3. Flat-Cut Hair Crown, Excess Forehead Gap & Cheek-Overlapping Strands
- **Symptom**: Shifting `09_hair_front.png` upward to clear the eyes slices the rounded top hair crown flat at `y=0` (exposing a sharp horizontal edge when looking down); side bangs may flare outward into raised arms or hook inward across the cheek/jawline.
- **Remediation**:
  - Never clip the crown past `y=0`; keep the rounded crown intact at `y >= 2` and trim stray outward spikes along a smooth feathered contour curve.
  - If the forehead gap looks too bare, clone (`Bitmap.Clone`) a real wispy hair lock from the same NB3 hair asset and tuck it beneath the crown so texture/grain matches 100%.
  - For strands overlapping the cheek/jawline, scan `05_face_base.png` row-by-row for the exact cheek contour `faceRightX[y]` and feather-erase intrusive pixels inward of `faceRightX[y] + 5px` while preserving outer framing locks.
  - In `index.html`, multiply `09_hair_front`'s 2.5D parallax offset by a vertical weight starting at `0` at the top crown (`anchorY`), preventing crown detachment during vertical head tilt.

## 4. Neck/Collar Seam Separation & Flat Inpainted Collarbone Skin
- **Symptom**: Stacking `05_face_base` (`z=5`) above `03_body_base` (`z=3`) covers the collar with bare neck skin and causes the neck to detach from the collar during head turns; NB3-inpainted collarbone skin can look flat.
- **Remediation**:
  - Render `05_face_base` **behind** `03_body_base` so the high collar naturally masks the neck base, while keeping `06_earrings`, `07_eyes_*`, `08_mouth_*`, and `09_hair_front` above `03_body_base`.
  - Bury the `Head Group` rotation pivot deep inside the collar and couple head translation tightly to `bodyTx/bodyTy`.
  - Trim any stray collarbone wing protruding outside the collar edges and apply a **6px soft alpha feather** along the bottom edge of the neck (`trim_assets.ps1`).
  - Overlay a subtle, head-angle-reactive procedural radial shadow (`collarShadowObj`) across the collarbone/collar hollow.

## 5. Eyes Sliding Onto the Nose Bridge (Facial Feature Drift)
- **Symptom**: Applying large independent parallax (`±10-15px`) or full-socket gaze translation to `07_eyes_*` while `05_face_base`'s nose remains unshifted causes the far eye to drift directly onto the nose bridge during turns and Auto Demo.
- **Remediation**:
  - Bind `05_face_base + blush + 07_eyes_* + 08_mouth_*` to one unified rigid facial plane (`fillHeadPlaneSlot`) sharing subtle 2.5D skew (`hSkewX`, `hSkewY`) and foreshortening (`hScaleX`, `hScaleY`).
  - Hard-clamp relative eye/mouth offset to **`±1.5px` max**, and set `gazeX = 0, gazeY = 0` in Auto Demo.
  - Create rich 2.5D depth through back-hair depth lag (`02_hair_back`) and front-hair foreground parallax (`09_hair_front`) rather than sliding eyes across the face.
  - *(Advanced upgrade)*: If true wide eye-tracking is desired, split eyes into 3 layers (`eye_white`, `eye_pupil`, `eye_lash`) and stencil-mask `eye_pupil` strictly inside `eye_white`.

## 6. Double-Image Blink Ghosting
- **Symptom**: Alpha crossfading `07_eyes_open` and `07_eyes_closed` simultaneously shows two overlapping sets of eyelashes mid-blink.
- **Remediation**: Use a mutually exclusive 3-stage blink state machine:
  1. `0-70ms`: draw ONLY `eyes_open`, vertically squished around each eye's center (`scaleY: 1.0 -> 0.15`, ease-in-quad).
  2. `70-115ms`: single-frame swap to draw ONLY `eyes_closed`.
  3. `115-200ms`: single-frame swap back to ONLY `eyes_open`, expanding with `ease-out-back` rebound (`0.15 -> 1.05 -> 1.0`).
  - Find the zero-alpha vertical column gap between left and right eyes (`splitX`) to split both eye textures cleanly for independent Wink control.

## 7. Low Frame Rate (~35 FPS Stuttering)
- **Root Causes**: Full-canvas `864x1152` transparent PNGs (wasting ~75-80% VRAM & fragment fill rate), `preserveDrawingBuffer: true` forcing ANGLE D3D11 per-frame full-surface copies, per-frame `Float32Array`/`Uint16Array` allocations + `gl.bufferData`, clearing an unused full-screen 2D debug canvas every frame, and updating 36 slider DOM nodes at 120Hz.
- **Remediation**:
  1. Run `trim_assets.ps1` to auto-crop all transparent PNGs to tight bounds `+ 2px` margin (typically cuts VRAM by **70-80%**).
  2. Set `preserveDrawingBuffer: false, depth: false, stencil: false, powerPreference: 'high-performance'`.
  3. Pre-allocate one `VAO` + static `UV`/`Index` buffers + reusable `Float32Array` per mesh slot; use `gl.bufferSubData` for dynamic positions only.
  4. Hide `debug-canvas` (`display: none`) and skip `clearRect` when wireframe mode is off; throttle slider DOM syncing to ~15Hz.

## 8. Foreground Hand / Limb "Shoulder Skating"
- **Symptom**: Giving a foreground outstretched arm large horizontal translation (`±48px`) makes the sleeve root slide horizontally off the shoulder.
- **Remediation**: Generate a 40px coordinate-grid crop to pinpoint the exact shoulder/cuff junction pivot, clamp extra horizontal translation to `±6.5px` relative to `bodyTx`, and drive foreground 2.5D drama via **shoulder-anchored rotation (`±6°`) + perspective breathing scale (`±4%`)**.

## 9. Stale Browser Cache & Local Port Collisions
- **Symptom**: Edited PNGs/JSON do not appear on refresh, or another local demo hijacks the same port (`8765`).
- **Remediation**: Append `?v=${Date.now()}` to every `fetch` and image URL in `index.html`, check `netstat -ano` before choosing an HTTP port, and assign a dedicated port per project.
