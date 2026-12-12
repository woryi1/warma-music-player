# 沃玛音乐播放器 · Warma Music Player

> 一个把「沃玛音乐放映室」网页播放器完整搬进游戏引擎的移植作品。
> 12 首完整曲目，每首歌配一套逐帧角色动画，横竖屏自适应，可触屏可键盘。

本仓库是**完整开源**的：游戏源码、全部美术素材、音频、发布物料（图标 / 封面 / 宣传图 / 截图）、设计文档、原始网页包全部包含在内。**任何 AI 或开发者把本仓库下载下来，都应当能直接构建并发布**，无需再补充任何私有文件。

---

## 1. 项目信息一览

| 项目 | 内容 |
|---|---|
| 应用中文名 | 沃玛音乐播放器 |
| 引擎 | UrhoX（Lua 5.4，TapTap 星火编辑器生态） |
| 项目 ID | `m_3ezh` |
| 版本 | `1.0.0` |
| 类型 / 分类 | `music`（音乐 / 播放器） |
| 屏幕方向 | `portrait`（竖屏）· 同时兼容横屏 |
| 原作者 | 于空青 FARGO（原版「沃玛音乐放映室」网页播放器） |
| 移植作者 | woryi2（沃玛音乐之旅 · 1671017398） |
| TapTap App ID | `1154408` |
| TapTap Developer ID | `578775` |
| MiniApp ID | `tapmc14mu2quf08yoy` |
| 玩法演示视频 ID | `6236128` |
| 资源预载 | 默认组 `**` + 音频组 `Warma/Music/**`、`Warma/Scene2/**` |

一句话简介：**把喜欢的歌，放进今天。十二首歌，十二个小小的世界。**

长简介：收录十二首完整曲目与对应的角色动画。探索会呼吸的小小世界，横竖屏自适应，支持触屏播放、歌曲列表与本地收藏。

---

## 2. 发布物料 / 封面一览

所有发布用图都在 [`release/game_material/`](release/game_material/)，并且 `.project/project.json` 里同时记录了**本地路径**与 **TapTap CDN URL**（可直接在新项目里复用）。

| 物料 | 文件 | 说明 |
|---|---|---|
| 图标 ICON | `release/game_material/ICON_2026-12-12T08-45-18_01.png` | 应用图标 |
| 截图 1 | `release/game_material/SCREENSHOT_2026-12-12T08-45-18_01.png` | 竖屏游戏内截图 |
| 截图 2 | `release/game_material/SCREENSHOT_2026-12-12T08-45-18_02.png` | 竖屏游戏内截图 |
| 截图 3 | `release/game_material/SCREENSHOT_2026-12-12T08-45-18_03.png` | 竖屏游戏内截图 |
| 宣传图 PROMO | `release/game_material/PROMO_2026-12-12T08-45-18_01.jpg` | 16:9 宣传横幅 |
| 方形宣传图 | `release/game_material/SQUARE_PROMO_2026-12-12T08-47-11_01.jpg` | 1:1，竖版视频封面 |
| 横版封面 | `release/game_material/COVER_HORIZONTAL_2026-12-12T08-46-15_01.png` | PC 横版封面 |
| 竖版封面 | `release/game_material/COVER_VERTICAL_2026-12-12T08-46-33_01.png` | PC 竖版封面 |

CDN 地址（与 `project.json` 的 `assets.*_url` 一致）：

- 图标：https://img-tc.tapimg.com/market/images/Fs8qWNefb6xds2qvY6yioDV1lHYh.png
- 宣传图：https://img-tc.tapimg.com/market/images/Fl33clwUqMkUMd3oPZYOIi_SnRSD.jpg
- 横版封面：https://img-tc.tapimg.com/market/images/FnHBODyXnKTu6Z81jHunHA78593T.png
- 竖版封面：https://img-tc.tapimg.com/market/images/FhqG_oQrRa4eCFu5YCUrcHpcUDwk.png

`screenshots/` 目录另存有 4 张开发期原始截图（`shot.png` / `port.png` / `land.png` / `exact.png`），供参考。

---

## 3. 目录结构

```
warma-music-player/
├── scripts/                 # 游戏源码（Lua 5.4，入口 main.lua）
│   ├── main.lua             # 入口：加载、播放控制、存档、输入分发
│   └── Warma/
│       ├── Tracks.lua       # 12 首曲目元数据（标题 / 配色 / 文案 / 音频路径）
│       ├── Stage.lua        # 画布渲染：逐首动画、控件、滑动切歌、进度条
│       └── MotionData.lua   # 逐帧关键帧动画数据
├── assets/
│   └── Warma/
│       ├── Music/01.ogg … 12.ogg   # 12 首完整曲目（.ogg + .meta）
│       ├── Scene2/                 # 各曲目的背景、角色、发丝、UI 叠加等贴图
│       └── ...                     # 所有用到的 PNG / JPG 美术资源
├── .project/
│   ├── project.json         # 项目与发布信息（ID、分类、图标 / 封面映射）
│   ├── settings.json        # 构建配置（资源目录、忽略项、单机模式）
│   ├── resources.json       # 资源预载分组
│   └── i18n.json            # 多语言配置（默认关闭）
├── release/game_material/   # 图标 / 截图 / 宣传图 / 封面（发布物料）
├── screenshots/             # 开发期原始截图
├── docs/                    # 设计画布数据
├── 沃玛音乐放映室.zip       # 原版网页播放器完整素材包（80MB，素材原始来源）
└── README.md
```

---

## 4. 快速开始（在 UrhoX / TapTap 星火编辑器里构建）

1. **准备环境**：使用 TapTap 星火编辑器（SCE）或 UrhoX 运行时，引擎标签 `stable`，`urhox-libs` 版本 `1.0`。
2. **放置工程**：将本仓库内容放到编辑器工程根目录；`scripts/`、`assets/` 与 `.project/` 保持原样。
3. **检查入口**：`scripts/main.lua` 是唯一入口，必须定义全局 `Start()`（本工程已满足）。
4. **构建**：调用官方构建工具（MCP 工具名 `build`，入口 `main.lua`）完成构建，产物输出到 `dist/`。**不要手写构建脚本。**
5. **预览/发布**：构建通过后即可预览；发布时图标、截图、封面按第 2 节表格重新上传即可（图片文件都在仓库里）。

> 若工具链不认中文路径的 ZIP，可直接忽略 `沃玛音乐放映室.zip`——游戏运行**不依赖**它，它只是留档的原始网页素材。

---

## 5. 功能特性

- **12 首完整曲目**：我家里有蜘蛛、I really like you、行星环、焦糖星、甜蜜魔法、温软宇宙、她追逐着月光的尽头、八珍玉食、泛泛人类不会祈祷、玛德琳娜电塔、心跳叮叮咚、夏天幻游日记。
- **逐曲独立动画**：每首歌有专属背景、角色、发丝、气泡等分层贴图，动画随时间轴（关键帧 `MotionData`）播放，**严格跟随音频进度**，暂停时画面静止。
- **播放控制**：上一首 / 播放暂停 / 下一首；可拖动进度条跳转。
- **切歌转场**：横向滑动切歌，旧画面左滑出、新画面滑入。
- **输入支持**：触屏（按下 / 拖动 / 抬起来区分点按与滑动）+ 键盘（空格播放暂停、←/→ 切歌）+ 鼠标。
- **自适应**：竖屏为主，按原作 1111×1932 画布等比缩放居中，横屏同样适配。
- **本地偏好**：音量等偏好写入 `warma-player.json` 本地存档，下次启动恢复。
- **界面适配**：第 9、11、12 首无独立 UI 叠加图，由画布内自绘控件与时间码补足（见 `Stage.lua` 的 `UI_OVERLAY`）。

---

## 6. 技术说明

- 渲染为 **NanoVG** 直接绘制竖版画布，UI 库仅用于挂载画布容器；控件、进度条、时间码均在画布内自绘，热区坐标与原作 CSS 对齐（`HIT` / `SEEK_RECT`）。
- 音频：每首歌一个 `Sound` 资源，后台预载（`BackgroundLoadResource`），`Update` 中以 `timePosition` 驱动画面时间轴。
- 存档：`cjson` 编码/解码 + 本地文件，仅存音量（`SavePreferences` / `LoadPreferences`）。
- 换歌瞬间声音的 `timePosition` 可能仍是上一首的，代码里做了短时屏蔽回读（见 `main.lua` 相关注释）。

---

## 7. 授权与致谢

- 原版「沃玛音乐放映室」网页播放器及全部美术 / 音乐素材版权归 **于空青 FARGO** 与原作者所有；本仓库仅作**学习、研究与移植存档**用途，请勿商用。
- 移植代码由 **woryi2** 完成，在本仓库中以开源形式提供，供学习参考。
- 若你是原作者并希望调整授权方式或下架内容，请通过 Gitee 仓库 Issue 联系。

---

## 8. 已知问题

- 由于 TapTap 平台的限制，启动流程相对繁琐，且存在少量 bug；欢迎在 Issue 中反馈。
