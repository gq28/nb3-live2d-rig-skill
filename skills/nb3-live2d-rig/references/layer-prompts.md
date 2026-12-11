# Nano Banana 3 Multi-Layer Split Prompt Templates

Use these templates when splitting a single anime illustration (`original.png`) into Live2D-ready native 4-channel RGBA PNG layers with `image-generator` (Nano Banana 3).

## Hard Rules (Include in Every Subagent Brief)

1. **Native 4-channel RGBA transparency**: Except `01_bg_sky.png`, explicitly require a native 4-channel RGBA transparent PNG (`background="transparent"`). Never draw checkerboard patterns, solid white backdrops, or cast shadows (`No cast shadow`).
2. **Exact canvas registration**: Enforce identical aspect ratio (`3:4` for portrait illustrations, or the closest preset supported by `generate_image`), exact pixel position, and exact scale relative to `original.png`. Explicitly forbid recentering or zooming in on small parts (earrings, eyes, mouth, straps).
3. **Single-pass quota protection**: Built-in `gemini-nano-banana-3` shares an independent 5-hour rolling quota window (~15 generations). Instruct each subagent: **"Single generation pass only — do NOT automatically trigger v2/v3 retries."** Dispatch in 2 batches of 5-6 to prevent transient HTTP 503 capacity errors.

## Standard 12-Layer Manifest

| # | Filename | Layer Role | Isolation & Inpainting Instructions |
|---|---|---|---|
| 1 | `assets/01_bg_sky.png` | Background (opaque) | Keep only the sky/environment; completely remove the character and naturally inpaint occluded background regions. |
| 2 | `assets/02_hair_back.png` | Back hair / ponytail | Keep only back hair, ponytail(s), and ribbons; inpaint occluded hair roots hidden behind the head and shoulders. Transparent RGBA. |
| 3 | `assets/03_body_base.png` | Torso, outfit & collar | Keep torso, jacket/clothes, collar, skirt, and non-foreground limbs; remove head, hair, foreground outstretched limb, and independent swaying straps; inpaint occluded collar/jacket/skirt zones cleanly. Transparent RGBA. |
| 4 | `assets/04_strap.png` | Independent swaying strap / accessory | Keep only the single dangling strap/ribbon/charm; remove everything else without recentering. Transparent RGBA. |
| 5 | `assets/05_face_base.png` | Clean face, neck & ears base | Keep tilted face skin, neck, and ears; completely erase eyes, eyebrows, eyelashes, mouth, earrings, and front bangs; inpaint smooth forehead skin; extend neck naturally into collar without protruding collarbone wings outside collar width. Transparent RGBA. |
| 6 | `assets/06_earrings.png` | Earrings | Keep only earrings hanging from both ears at exact canvas coordinates (do not zoom/recenter). Transparent RGBA. |
| 7 | `assets/07_eyes_open.png` | Open eyes & brows | Keep only open eyes, eyelashes, pupils/highlights, and eyebrows at exact coordinates and head tilt. Transparent RGBA. *(For advanced free pupil movement, optionally split into `eye_white`, `eye_pupil`, and `eye_lash`.)* |
| 8 | `assets/07_eyes_closed.png` | Smiling closed eyes patch | Generate smiling closed eyelashes + matching eyebrows at the exact coordinates, tilt angle, and scale of `07_eyes_open.png`. Transparent RGBA. |
| 9 | `assets/08_mouth_closed.png` | Neutral / smiling closed mouth | Keep only the lips from `original.png` at exact coordinates. Transparent RGBA. |
| 10 | `assets/08_mouth_open.png` | Slightly open speaking mouth patch | Generate softly parted lips (hint of upper teeth & warm pink interior, matching art style) at exact coordinates and tilt of `08_mouth_closed.png`. Transparent RGBA. |
| 11 | `assets/09_hair_front.png` | Front bangs, side locks & hairpins | Keep only front forehead bangs, side framing locks, and hairpins; keep the top hair crown rounded and intact (never cut flat at `y=0`), and keep eyes/cheek jawline clear. Transparent RGBA. |
| 12 | `assets/10_foreground.png` | Topmost foreground arm / prop | Keep only the foreground outstretched hand/arm/cuff/prop in exact position and scale as the topmost layer. Transparent RGBA. |

## All-in-One Reusable Master Prompt (Chinese)

```text
请读取当前目录的 original.png（角色描述：[替换角色特征、服装、动作与前景物体]），调用内置 Nano Banana 3 图像生成能力，按以下清单拆解为独立图层并保存至 assets/：

1. assets/01_bg_sky.png：仅保留背景环境，完全移除人物并自然补全背景（非透明底）。
2. assets/02_hair_back.png：仅保留后发/马尾及丝带，补全被头部和肩膀遮挡的发根，透明底。
3. assets/03_body_base.png：仅保留躯干、服装主体、非前景肢体与衣领；移除头部、后发、前景肢体及独立飘带，自然补全被遮挡的衣领与服装，透明底。
4. assets/04_strap.png：仅保留独立垂坠的[长飘带/挂饰]，透明底。
5. assets/05_face_base.png：仅保留脸部、脖子与耳朵底座；彻底擦除双眼、嘴巴、耳坠与前额刘海，自然补全额头皮肤（脖子底边需自然延伸入衣领内，不要画出超出衣领两侧的多余锁骨），透明底。
6. assets/06_earrings.png：仅保留左右双耳耳坠，透明底。
7. assets/07_eyes_open.png：仅保留原图睁开双眼、睫毛与眉毛，透明底。
8. assets/07_eyes_closed.png：与 07_eyes_open.png 严格同坐标、同倾角的微笑闭眼睫毛补丁，透明底。
9. assets/08_mouth_closed.png：仅保留原图微抿微笑嘴唇，透明底。
10. assets/08_mouth_open.png：与 08_mouth_closed.png 严格同坐标的微张说话嘴型补丁，透明底。
11. assets/09_hair_front.png：仅保留前额刘海、两侧鬓发与发饰（保持发顶完整圆润不裁切、不遮挡双眼与脸颊轮廓），透明底。
12. assets/10_foreground.png：仅保留最顶层前景伸出的[右手/前景道具]及相连袖口，透明底。

硬性要求：
- 除 01_bg_sky.png 外，全部输出原生 4 通道 RGBA 透明 PNG（background="transparent"），绝不画棋盘格、白底或投影（No cast shadow）。
- 所有图层统一画幅比例与物体坐标尺寸，不要自动居中或放大局部部件。
- 【省配额约束】每个图层仅单次生成，禁止自动触发 v2/v3 重绘，分批并发避免瞬时 503；完成后统一叠图对比原图核验对齐。
```
