# nb3-live2d-rig

> **Antigravity Skill**: Turn a single anime illustration (`original.png`) into a zero-SDK, 60-120+ FPS interactive **Live2D-Style WebGL2 Rig Viewer** with Nano Banana 3 native RGBA layer splitting, automated tight transparent cropping, 4 independent second-order spring-damper physics systems, zero-ghosting 70ms blinking, OBS transparent mode, and built-in watermark-free video recording.

将单张二次元立绘（`original.png`）一站式拆解为 **零 SDK、60–120+ FPS 高帧率三栏 Live2D-Style WebGL2 预览工作室** 的 Antigravity 技能包（含完整提示词模板、自动对齐/透明裁切脚本、9 大实战防坑手册与完整网页模板）。

---

## 核心特性 / Highlights

- **Nano Banana 3 原生 4 通道 RGBA 拆层规范**：内置 12 层标准分层清单与省配额约束（单次生成防 429、分批调用防 503）。
- **自动化预处理脚本**（`scripts/`）：
  - `align_layers.ps1`：以 `original.png` 为参考自动检测各层偏移与缩放，生成 `rig_config.json`。
  - `trim_assets.ps1`：自动备份原图并紧裁切全部透明 PNG（实测显存直降 **~76%**），自动执行脖子底边 6px 羽化与多余锁骨修边。
- **零 SDK 高帧率 WebGL2 三栏工作室模板**（`resources/viewer_template.html`）：
  - **60–120+ FPS 零分配渲染**：预分配 VAO + 静态 UV/Index + `bufferSubData` 复用缓冲、`preserveDrawingBuffer: false`、非网格模式隐藏 2D 覆盖层。
  - **刚性面部防漂移**：脸底 + 腮红 + 双眼 + 嘴巴共享整体 2.5D 错切与微缩放，五官相对偏移硬限幅 `±1.5px`，彻底杜绝转头时右眼撞鼻梁。
  - **70ms 零双影眨眼 & 单眼 Wink**：按两眼零像素中缝独立分割左右眼，70ms 压扁互斥切换 + 弹性回弹。
  - **防穿帮结构**：脖颈深埋高领下方 + 动态锁骨柔和投影；前景手臂锁死肩部锚点防滑步。
  - **4 组独立二阶弹簧物理**：后发/前发/飘带 2D 三角网格形变（强化尾端摆动）+ 耳坠双耳独立钟摆 + 风力（Wind）。
  - **18 项实时参数滑块 + 6 表情 + 6 动作 + 一键无水印录屏**：内置「● 录制角色 (60FPS Canvas)」、「● 录制界面 (getDisplayMedia)」、「16s 自动表演」及 OBS 原生透明源（`?obs=1`）。

---

## 目录结构 / Directory Structure

```text
skills/nb3-live2d-rig/
├── SKILL.md                      # Antigravity 主技能指令（含 YAML frontmatter）
├── references/
│   ├── layer-prompts.md          # 12 层 Nano Banana 3 拆层模板与省配额规范
│   └── troubleshooting.md        # 9 大实战踩坑与像素/渲染层修复手册
├── scripts/
│   ├── align_layers.ps1          # 自动对齐与 rig_config.json 生成脚本
│   └── trim_assets.ps1           # 透明 PNG 紧裁切、6px 颈部羽化与坐标同步脚本
└── resources/
    └── viewer_template.html      # 零 SDK WebGL2 三栏 Live2D Studio 完整模板
```

---

## 安装与使用 / Installation & Usage

### 方式 1：全局安装（所有 Antigravity 对话自动生效）
将 `skills/nb3-live2d-rig` 复制到全局技能目录：
- **Windows**: `%USERPROFILE%\.gemini\config\skills\nb3-live2d-rig\`
- **macOS / Linux**: `~/.gemini/config/skills/nb3-live2d-rig/`

### 方式 2：单项目安装
将 `skills/nb3-live2d-rig` 复制到目标项目的 `.agents/skills/nb3-live2d-rig/`。

### 触发方式
上传或指定任意二次元立绘 `original.png`，直接对 Antigravity 说：
> “使用 `nb3-live2d-rig` 技能，把这张立绘拆解成 Live2D 独立透明图层，自动裁切对齐并生成高帧率三栏 Live2D 预览网页，启动本地服务发我预览链接。”
