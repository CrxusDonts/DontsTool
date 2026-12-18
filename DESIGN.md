# DontsTool × Fog Stack Design System (`DESIGN.md`)

> **文档角色（Document Role）**：本文件是 DontsTool 全应用重构的唯一权威视觉与交互设计规范（Single Source of Truth）。所有 SwiftUI / AppKit 令牌（`Theme.swift`、`Metrics.swift`、`Motion.swift`）、Web 便笺编辑器样式（`Web/NotesEditor/src/editor.css`）、Stitch 视觉稿与独立验收走查（`@verifier`）均以此为准。
>
> **风格来源（Origin & Adaptation）**：忠实适配自 [Fog Stack](https://stringers.io/styles/cards/fog-stack.md)（`#E9EBEC` 冷雾灰画布、磨砂透光白边叠卡、纯墨水实体胶囊焦点、无全局系统蓝、`//` 品牌标记、小写 SF Mono 标尺、Sage / Oat / Milk Tea / Blush / Mist 有机低饱和色块），并结合 macOS 26 桌面级键盘效率工具与多工作台密度进行克制缩放。
>
> **需求对齐（PM Spec Alignment）**：与 [2026-12-18-fog-stack-pm-spec.md](file:///Users/donts/Desktop/DontsTool/docs/superpowers/specs/2026-12-18-fog-stack-pm-spec.md) 完全对齐，采用 `A · fog-pinned-list` 启动器骨架与 7 Tab 设置重组。

---

## 1. Visual Theme & Desktop Adaptation / 视觉主题与桌面端适配原则

Fog Stack 的质感来自「**晨雾中的玻璃标牌**」：一块连贯的冷雾灰画布（Light `#E9EBEC` / Dark `#17181A`）承托着通透的磨砂白边卡片（`ultraThinMaterial` + 72%–88% 雾面底色 + `1pt` 发光白边）。界面本身保持彻底的单色墨水克制，**全局废除系统蓝（`#007AFF` / `#0A84FF`）作为焦点或主按钮色**——所有视觉重心仅通过「**纯墨水实体胶囊（Ink Solid Pill）**」与卡片层叠景深建立。

### 从 iOS Fog Stack 到 macOS 26 桌面端的 5 条适配纪律
1. **比例收敛（Desktop Scale Factor ≈ 0.65×–0.75×）**：iOS 402pt 宽屏的 `30pt` 卡片圆角、`22pt` 内嵌色块与 `16pt` 正文在 macOS 26 高密度桌面窗口下等比收敛为：`22pt` 浮层面板圆角、`14pt` 内嵌工作区卡片圆角、`13pt` 列表行标题、`11pt` 小写等宽标尺。
2. **克制标题字重（No Bold Above Medium）**：除超大背景幽灵字（`Ghost Word`，`Black` 字重）与 `//` 品牌符号外，所有页面标题、窗口标题与列表行标题最高仅使用 `Regular` 或 `Medium`（绝对避免 `.bold` / `.heavy` 造成压迫感）。
3. **单色墨水焦点（Monochrome Ink Focus）**：启动器选中应用胶囊、选中结果行主动作提示、分段控件激活项、主要 CTA 按钮（如「开始使用」「复制译文」「重新生成」）统一采用 **Ink 实体填充**（Light `#1C1D1F` 底配 `#FFFFFF` 字；Dark `#F1F2F3` 底配 `#1C1D1F` 字）。
4. **物理叠卡只在正确位置出现（Intentional Stack）**：不在高频搜索流中强行叠卡干扰阅读；将 Fog Stack 标志性的**物理叠卡**精准落位在三处：① 启动器 `⌘K` 底部动作抽屉（主列表微退、磨砂抽屉升起）；② 首次运行引导页（背后露出 1–2 层叠卡边缘）；③ 空状态 / 未配置态卡片容器。
5. **色彩仅属于有机嵌块与工程语义（Restrained Colour）**：Sage / Oat / Milk Tea / Blush / Mist 低饱和渐变仅用于引导图块、空态徽章、功能指南图标底托与环境徽章（如 `prod` / `test`）；6 色 JSON 语法高亮、Diff 增删改与状态指示圆点保留工程可辨识度，但绝不染指常规按钮或焦点边框。

---

## 2. Color Palette & Material Tokens / 双主题色彩与材质令牌

研发实现时须将原本分裂的 `Theme.swift` 与 `ToolTheme.swift` 合并（或使 `ToolTheme` 成为 `Theme` 的语义别名），确保全应用单一数据源。

### 2.1 Core Foundation & Ink Hierarchy / 核心画布、表面与墨水层级

| Token Name | Role / 职责说明 | Light Mode (`aqua`) | Dark Mode (`darkAqua`) | SwiftUI / AppKit Implementation Notes |
| --- | --- | --- | --- | --- |
| `canvas` | 主画布底色（工作台外壳、设置底色、便笺底布） | `#E9EBEC` | `#17181A` | 不透明主底色；Edge-to-edge 冷雾灰 |
| `fogDeep` | 深雾凹槽（输入框底、未选中胶囊底、进度槽、空态圆点） | `#D9DDDE` | `#202224` | Light 下略深于画布，Dark 下略亮于画布 |
| `card` | 纯实卡片底（Reduce Transparency 回退色、代码块底） | `#FFFFFF` | `#26282B` | 开启「减少透明度」时的实体回退表面 |
| `cardFrost` | 磨砂卡片底（启动器面板、叠卡抽屉、工具内嵌卡、引导卡） | `#FFFFFF` @ 72% (`#FFFFFFB8`) | `#26282B` @ 72% (`#26282BB8`) | 叠在 `.ultraThinMaterial` 之上 |
| `cardElevated` | 高不透明度浮层（Toast、`⌘K` 抽屉、右键/Popover 浮窗） | `#FFFFFF` @ 90% (`#FFFFFFE6`) | `#26282B` @ 92% (`#26282BEB`) | 叠在 `.regularMaterial` 之上，保证高可读性 |
| `cardBorder` | 发光白边 / 暗夜微光边（所有磨砂卡片外描边） | `#FFFFFF` @ 100% (`#FFFFFF`) | `#FFFFFF` @ 12% (`#FFFFFF1F`) | `1pt` 连续圆角描边；Light 模式对 `#E9EBEC` 形成标志性白边发光 |
| `hairline` | 内部分隔线（Header/Footer 线、列表行分隔、设置行线） | `#E3E5E6` | `#2F3235` | `0.5pt`–`1pt` |
| `ink` | 主墨水（主标题、焦点实体胶囊填充、数字指标、`//` 符号） | `#1C1D1F` | `#F1F2F3` | 唯一强焦点色 |
| `onInk` | 墨水胶囊反白文字/图标（用于 Ink 实体底之上） | `#FFFFFF` | `#1C1D1F` | 保证对比度 `> 12:1` |
| `text` | 正文 prose（长文本、AI 回答正文、Markdown 正文、划词译文） | `#3A3C3F` | `#D3D5D7` | 比纯 Ink 略柔和，长时间阅读不刺眼 |
| `secondary` | 可读次级文本（列表副标题、设置说明、文件路径、状态标签；桌面端已校准对比度 `≥ 5.0:1`） | `#5E6266` | `#8D9195` | 适配 macOS 26 桌面阅读（原 iOS `#8C9093` 在 `#E9EBEC` 上对比度仅 `2.66:1`，故调深至 `#5E6266` 保守满足 WCAG AA） |
| `tertiary` | 标尺与装饰性弱提示（小写 SF Mono 分区头、快捷键帽、占位符、时间戳弱标） | `#8C9093` | `#62666A` | 保持 Fog Stack 雾面标尺质感；不可用于关键可操作小字 |
| `quaternary` | 极弱装饰线 / 禁用态占位（空态微图标、禁用控件文字） | `#AEB2B5` | `#4A4D52` | 仅作视觉辅助 |
| `ghost` | 超大背景幽灵字（`Ghost Word` 水印与超弱背景标识） | `#1C1D1F` @ 8% (`#1C1D1F14`) | `#FFFFFF` @ 6% (`#FFFFFF0F`) | 严禁叠加在可交互文本上降低可读性 |

### 2.2 Interactive & Selection States / 交互与选中态令牌

| Token Name | Role / 职责说明 | Light Mode | Dark Mode |
| --- | --- | --- | --- |
| `rowHover` | 列表行 / 按钮悬停底 | `#1C1D1F` @ 5% (`#1C1D1F0D`) | `#F1F2F3` @ 7% (`#F1F2F312`) |
| `rowSelected` | 列表行键盘选中底（柔和雾面选中块，配合右侧 Ink 动作胶囊） | `#FFFFFF` @ 92% (`#FFFFFFEB`) + `1pt` `#FFFFFF` 描边 + 微阴影 | `#2F3236` @ 95% + `1pt` `#FFFFFF1F` 描边 |
| `pillIdleFill` | 顶部常用应用胶囊未选中底 / 静态胶囊底 | `#FFFFFF` @ 58% (`#FFFFFF94`) | `#26282B` @ 65% (`#26282BA6`) |
| `pillIdleBorder` | 未选中胶囊描边 | `#FFFFFF` @ 95% | `#FFFFFF` @ 14% |
| `pillActiveFill` | **唯一主焦点 / 主动作**：实体墨水胶囊填充 | `#1C1D1F` | `#F1F2F3` |
| `pillActiveText` | 墨水胶囊上的文字与图标 | `#FFFFFF` | `#1C1D1F` |
| `controlFill` | 键帽、输入井、次级静音按钮底 | `#1C1D1F` @ 5% (`#1C1D1F0D`) | `#FFFFFF` @ 8% (`#FFFFFF14`) |
| `controlBorder` | 输入框聚焦描边（替代原系统蓝） | `#1C1D1F` @ 35% | `#F1F2F3` @ 35% |
| `scrimDim` | `⌘K` 叠卡抽屉开启时主列表层压暗遮罩 | `#1C1D1F` @ 16% (`#1C1D1F29`) | `#000000` @ 45% (`#00000073`) |

> [!IMPORTANT]
> **启动器选中态视觉对比**：顶部 `pinned_apps` 胶囊选中时采用 **`pillActiveFill`（全墨水实体胶囊 + 反白字）**；下方单列 `ResultRowView` 选中时采用 **漂浮白边卡片面（Light 纯白 `92%` 卡片 + `1pt` 白边 + 微投影 / Dark `#2F3236` 卡片 + `1pt` 亮边）配合右侧迷你 Ink 动作提示（`打开 ↵`）**。这样既保持大面积阅读的呼吸感，又让键盘焦点一眼锁定。

### 2.3 Organic Inset Gradients / 有机低饱和渐变色块（仅内容嵌块与徽章）

严格继承 Fog Stack 五款植物/矿物低饱和渐变色，并补齐 Dark Mode 低眩光适配色：

| Organic Swatch | Light Gradient (`start → end`) | Dark Gradient (`start → end`) | Ink/Glyph Overlay | Designated Usage / 指定用途 |
| --- | --- | --- | --- | --- |
| **Sage 鼠尾草** | `#C9D8CF` → `#9FB5A8` | `#2B3831` → `#1F2924` | Light `#FFFFFF` 85% / Dark `#C9D8CF` 80% | 引导页首卡主视觉嵌块、AI/OCR 就绪与安全语义、本地便笺标识 |
| **Oat 燕麦** | `#EFE6D8` → `#D8C6AC` | `#3A332A` → `#2B251E` | Light `#FFFFFF` 85% / Dark `#EFE6D8` 80% | 文本工具 / 时间戳 / 剪贴板附着内容徽章、`staging`/`test` 环境徽章 |
| **Milk Tea 奶茶** | `#E8DCCF` → `#B99A7E` | `#3B3128` → `#2B231C` | Light `#FFFFFF` 85% / Dark `#E8DCCF` 80% | 历史记录 / 文件归档 / Quick AI 未配置引导嵌块 |
| **Blush 浅绯** | `#F1E2DE` → `#D7B9B1` | `#3C2E2C` → `#2C2120` | Light `#FFFFFF` 85% / Dark `#F1E2DE` 80% | `prod` 生产环境警示徽章、高危操作提示底（如 `kill` / 删除确认） |
| **Mist 雾蓝灰** | `#E4EAEE` → `#B9C6CF` | `#2A3238` → `#1F252A` | Light `#FFFFFF` 85% / Dark `#E4EAEE` 80% | 网页搜索 / Chrome / 网络同步 / 系统权限说明嵌块 |

### 2.4 Status & Engineering Syntax Tokens / 状态指示与工程语法色（严禁作为全局 UI 主色）

| Semantic Role | Light Mode | Dark Mode | Usage Constraint / 使用约束 |
| --- | --- | --- | --- |
| `statusReady` | `#4E7A61` (Deep Sage) | `#8FB39E` | 仅用于 `6pt` 状态圆点（如实时时钟运行中、云同步已连接、模型就绪） |
| `statusWarning` | `#9C7434` (Muted Ochre) | `#D9B675` | 仅用于缺失密钥、时钟暂停、同步冲突徽章与非阻塞警告横幅 |
| `statusError` | `#A34848` (Muted Terracotta) | `#D98A82` | 仅用于 JSON 语法错误点、解码报错与失败提示文字 |
| `syntaxKey` | `#2D5D7B` | `#8BB8D6` | JSON Key（低饱和雾蓝，取代刺眼亮蓝） |
| `syntaxString` | `#3B6E52` | `#86C4A1` | JSON String（深鼠尾草绿） |
| `syntaxNumber` | `#9A6324` | `#E0B472` | JSON Number（暖琥珀） |
| `syntaxBoolean` | `#6B4E8A` | `#BCA3D9` | JSON Boolean（雾紫） |
| `syntaxNull` | `#9E475B` | `#DF96A6` | JSON Null（干枯玫瑰） |
| `syntaxPunctuation` | `#8C9093` | `#74787D` | 括号、冒号、逗号 |
| `diffAdded` / `diffRemoved` / `diffModified` | `#3B6E52` / `#A34848` / `#9C7434` (行背景 10% tint) | `#86C4A1` / `#D98A82` / `#D9B675` (行背景 13% tint) | 仅用于 JSON 结构对比的槽条与行底染色 |

> [!CAUTION]
> **去蓝校验规则（Anti-Blue Gate）**：整个 `Sources/DontsTool/UI/` 与 `Web/NotesEditor/` 中不得残留 `#007AFF`、`#0A84FF`、`0x007AFF`、`0x0A84FF`、`Color.blue`、`.borderedProminent` 默认蓝色系统按钮或 `.tint(.blue)`。所有主按钮必须自定义为 Fog Stack 墨水胶囊风格，或将窗口顶层 `.tint(Theme.ink)`。

---

## 3. Typography & Brand Micro-Copy / 字体层级与 `//` 标尺语义

### 3.1 Type Scale / 桌面端字体层级表

| Role | Font Family | Size | Weight | Tracking | Line Height | Color Token | Usage / 使用场景 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `ghostWord` | `SF Pro Display` | `120–168pt` | `Black` (900) | `-4.5pt` | `0.85` | `ghost` | 仅用于**引导页、独立空态大卡片**边缘裁切水印（如 `DONTS` / `//` / `EMPTY`） |
| `pageTitle` | `SF Pro Display` | `24pt` | `Regular` (400) | `-0.6pt` | `1.15` | `ink` | 设置页主视图标题、引导页卡片主标题（禁止 Bold/Semibold） |
| `windowTitle` | `SF Pro Text` | `14pt` | `Medium` (500) | `-0.2pt` | `1.2` | `ink` | 独立工具窗口 40pt 融合顶栏标题、便笺标题输入框 |
| `searchInput` | `SF Pro Text` | `17pt` | `Regular` (400) | `-0.1pt` | `1.25` | `ink` | 启动器 `SearchField` 主输入字号 |
| `cardTitle` | `SF Pro Text` | `15pt` | `Medium` (500) | `-0.2pt` | `1.25` | `ink` | `⌘K` 抽屉头部标题、附着内容卡片标题、引导页条目头 |
| `rowTitle` | `SF Pro Text` | `13pt` | `Medium` (500) | `0` | `1.3` | `ink` | 启动器单列结果标题、设置项主标题、侧栏会话/便笺名 |
| `pillLabel` | `SF Pro Text` | `12.5pt` | `Medium` (500) | `0` | `1.2` | `ink` / `onInk` | 顶部常用应用胶囊、分段控件标签、胶囊按钮文字 |
| `body` | `SF Pro Text` | `13.5–14pt` | `Regular` (400) | `0` | `1.55` | `text` | Quick AI Markdown 正文、划词译文、便笺 Web 编辑器正文 |
| `rowSubtitle` | `SF Pro Text` | `11.5pt` | `Regular` (400) | `0` | `1.3` | `secondary` | 列表副标题、路径（`.truncationMode(.middle)`）、设置项描述 |
| `monoCaption` | `SF Mono` | `11pt` | `Regular` (400) | `+0.2pt` | `1.25` | `tertiary` / `secondary` | **小写标尺**：`pinned_apps`、`tools // 工具与入口`、`// dontstool`、`ready` |
| `monoFigure` | `SF Mono` | `12.5–15pt` | `Medium` (500) | `0` | `1.25` | `ink` | 时间戳数值、JSON 行号/代码、哈希值、UUID、代码编辑器（必须 `.monospacedDigit()`） |
| `keycap` | `SF Mono` | `10.5pt` | `Medium` (500) | `0` | `1.0` | `tertiary` / `onInk` | 键帽 `⌘1`–`⌘9`、`↵`、`⌘K`、`esc`、`⌥Space` |

### 3.2 `//` Brand Motif & Lowercase Registration Marks / 品牌符号与印刷标尺规范

- **双斜杠品牌标记 `//`**：
  - 取代原本设置侧栏与引导页左上角的蓝色 `DT` 方块；作为 DontsTool 的核心识别符：
  - **启动器 SearchHeader 左侧**：`//`（`15pt` SF Mono Bold，Ink 色）取代或与极简放大镜同源呈现（推荐：常规空查询显示 `//`；输入或路由聚焦时呈现 `//` 微弱呼吸或高亮），传达「指令输入起点」的心智模型。
  - **启动器 Footer 左侧**：`// dontstool`（`11pt` SF Mono lowercase，Secondary/Tertiary）+ `·` + 实时状态词（`ready` / `composing` / `searching` / `update vX.Y`）。
  - **设置侧栏顶部 & 引导页角标**：`// dontstool` + 右侧小写版本标尺（如 `v1.x · macos`）。
- **小写下划线 / 双斜杠分区标尺（Registration Marks）**：
  - 忠实延续 Fog Stack 的印刷定位感，所有分组标尺采用「**小写英文标尺 + `//` + 简洁中文语义**」：
    - 顶部胶囊区：`pinned_apps · 智能常用 ⌄`（默认 `智能常用`，可选 `最近打开 / 使用频率 / 名称`）
    - 即时结果：`instant // 即时结果`
    - 工具与入口：`tools // 工具与入口`
    - 应用列表：`apps // 应用`
    - 网址快捷入口：`shortcuts // 快捷入口`
    - 文件搜索：`files // 文件`
    - 网页搜索：`web // 网页搜索`
    - 附着操作：`actions // 可用操作`
    - `⌘K` 抽屉：`action_stack // ⌘K`

---

## 4. Geometry, Radius, Spacing & Physical Stack / 圆角、间距与物理叠卡规范

### 4.1 Continuous Corner Radius Scale / 连续圆角体系（`.continuous`）

| Component | Radius (`pt`) | Ratio Rationale / 比例说明 |
| --- | --- | --- |
| `panelCornerRadius` | `22pt` | 启动器主面板、引导页主外框（由 iOS 30pt 卡片等比缩放适配 macOS 680pt 浮窗） |
| `drawerCornerRadius` | `18pt` | 启动器 `⌘K` 底部叠卡操作抽屉外圆角（内嵌于 22pt 面板内边距 `8pt`，满足同心圆角 `22 - 8 ≈ 14–18pt`） |
| `floatingCardRadius` | `18pt` | 划词翻译浮卡（360×310pt）外框 |
| `paneCornerRadius` | `14pt` | 工具工作台内嵌磨砂卡片（JSON 代码/树/对比区、OCR 左右卡、时间戳输入卡与 2×3 结果卡）、设置分组卡片 |
| `organicInsetRadius` | `12pt` | 引导页/空态内部 Sage/Oat/Mist 有机色块嵌块 |
| `rowCornerRadius` | `10pt` | 单列结果行选中卡片、AI 消息气泡卡片、内容附着预览卡 |
| `controlCornerRadius` | `7pt` | 静音辅助按钮、设置单行输入框、代码块内部面板 |
| `keycapCornerRadius` | `5pt` | `⌘1`、`↵`、`esc` 等小键帽 |
| `capsuleRadius` | `9999pt` (`Capsule()`) | 顶部 `pinned_apps` 应用胶囊、主动作 Ink 实体按钮、分段开关高亮块、状态徽章 |

### 4.2 Spacing & Layout Grid / 间距与布局网格

- **基准网格**：严格基于 `4pt` 步进（`4 / 6 / 8 / 12 / 14 / 16 / 20 / 24pt`）。
- **工作台窗口统一外框间距**：所有独立工作台（JSON、时间戳、Base64/URL、Hash、UUID、OCR、便笺、Quick AI）画布背景为 `canvas`（`#E9EBEC` / `#17181A`），内嵌卡片之间间距 `8pt`，卡片外距画布边缘 `8pt–12pt`，卡片内边距 `12pt–14pt`。
- **卡片双层描边规范（Frosted Card Recipe）**：
  ```swift
  // 标准的 Fog Stack 桌面磨砂卡片修饰范式
  ZStack {
      if !reduceTransparency {
          RoundedRectangle(cornerRadius: radius, style: .continuous)
              .fill(.ultraThinMaterial)
      }
      RoundedRectangle(cornerRadius: radius, style: .continuous)
          .fill(reduceTransparency ? Theme.card : Theme.cardFrost)
  }
  .overlay(
      RoundedRectangle(cornerRadius: radius, style: .continuous)
          .strokeBorder(Theme.cardBorder, lineWidth: 1)
  )
  .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.07), radius: 22, x: 0, y: 10)
  ```

### 4.3 Physical Stack Specification / 物理叠卡规范

叠卡的本质是「**前卡完整呈现，后卡仅露出顶部边缘并逐级缩小退淡**」：
- **叠层参数**（用于引导页、`⌘K` 抽屉、以及未配置/空态主卡）：
  - **Front Card（前景主卡）**：`scale = 1.00`，`opacity = 1.00`，`offsetY = 0pt`
  - **Back Card 1（次层卡）**：`scale = 0.94`，`opacity = 0.65`（Light）/ `0.55`（Dark），向上露出 `14pt`（`offsetY = -14pt`），仅渲染头部标尺或简化卡头（避免多余文本干扰）
  - **Back Card 2（远层卡，可选）**：`scale = 0.88`，`opacity = 0.35`，向上露出 `26pt`（`offsetY = -26pt`）
- **交互时的景深推进**：当启动器打开 `⌘K` 抽屉时，主结果列表层执行 `scale(0.985)` + `opacity(0.55)` + `scrimDim` 遮罩；底部动作抽屉从 `offsetY: +16pt` 弹簧上浮，上方露出一道 `6pt` 半透明叠卡边缘暗示「抽屉叠于结果之上」。

---

## 5. Per-Surface Specifications / 全端逐界面视觉与交互规范

### 5.1 Launcher Panel / 启动器面板（骨架 `A · fog-pinned-list`）

#### 窗口几何与动态伸缩
- **面板宽度**：`680pt`
- **高度区间**：`minHeight = 168pt`；`maxHeight = min(620pt, currentScreen.visibleFrame.height × 0.68)`
- **锚点**：窗口顶部中心锁定在 `visibleFrame.maxY - visibleFrame.height × 0.16`，水平居中；高度变化仅向下延展。
- **自适应展示**：内容少于 `maxHeight` 时完全展开无滚动条；超出 `maxHeight` 后仅单列列表区内部垂直滚动（隐藏滚动条轨）。
- **IME 组词防抖**：`isComposing == true` 时锁定窗口当前高度与当前可见列表，仅底栏显示 `composing · 输入完成后搜索`。

#### 结构分层（自上而下）
1. **Search Header（`54pt` 高）**：
   - 左侧 `//` 品牌输入引导符（`15pt` SF Mono Bold，`ink` 85%）。
   - 中间 `SearchField`（`17pt` Regular，`ink`；Placeholder：`搜索应用、工具、网址或直接输入算式…`，附着态变为 `筛选可用操作…`）。
   - 右侧紧凑组件组（与主输入框以 `0.5pt × 18pt` `hairline` 竖线隔开）：
     - 清空按钮（仅 `hasQuery` 时显隐，`xmark.circle.fill` `tertiary`）
     - 作用域标尺胶囊（命中 `file` / `chrome` / `json` / `dev` 等路由时显示 `// file`，`11pt` SF Mono，Mist 或 `fogDeep` 胶囊底；参数为空时按 `Backspace` 可一步退出作用域回首页）
     - 热键键帽（如 `⌥Space`）
     - 设置图标按钮（`gearshape`，`26×26pt` 点击区，悬停 `rowHover`）
2. **State 1 · Home 态专属：Pinned App Strip（顶部 1 排常用应用胶囊）**：
   - 分区头（`24pt` 高）：左侧 `pinned_apps · 智能常用 ⌄`（点击下拉切换 `智能常用 / 最近打开 / 使用频率 / 名称`），右侧可选极弱计数 `06`。
   - **「手动固定 + 智能常用」混合排布**：通过 `⌘K` 将常用应用「固定到首页顶部」后，固定项锁定在胶囊条最左侧并保持空间位置不变；胶囊右侧可带一颗极克制的 `8.5pt` `pin.fill` 微标（未选中 `tertiary`、选中 `onInk` 70%）。其余槽位按当前排序补足至 6 个（冷启动自动从已索引应用补全）。若停用「应用启动」，整区隐藏。
   - 胶囊排布：单行横向等分或自适应排列 **5–6 颗胶囊**（上限 6 个，间距 `8pt`，高度 `36pt`，全圆角 `Capsule()`）。
   - 胶囊内部：`18pt` 真实应用图标 + 单行应用名（`12.5pt` Medium，`.lineLimit(1)`）+ 已固定项尾随微小 `pin.fill`。
   - **焦点态**：选中时变为 **`pillActiveFill` 实体墨水胶囊**（Light `#1C1D1F` 底 + `#FFFFFF` 字；Dark `#F1F2F3` 底 + `#1C1D1F` 字）；未选中为 `pillIdleFill` + `1pt` `pillIdleBorder`。
3. **Content Attachment Card（仅 State 3 `⌘V` 附着态显示，顶部应用胶囊收起）**：
   - 置于 Header 下方 `10pt` 外边距处，使用磨砂白边内嵌卡（`14pt` 圆角、`12pt` 内边距）：
   - 左侧类型徽章块（`28×28pt` 圆形或 `8pt` 圆角，使用 **Oat / Mist / Sage** 低饱和底色 + 单色 SF Symbol，如 JSON `{}` = Oat、Image = Mist、Timestamp / Base64 = Sage）。
   - 中间标题 + 概要（如 `JSON 文本 · 1,240 字符` 或 `PNG 截图 · 1440×900 · 320 KB`）+ **原地解码/转换微胶囊**（时间戳即时转换 `→ 2026-01-01 08:00:00` 或合法可读 Base64 `→ 解码预览`）。
   - 下方 `actions // 可用操作` 兼容无窗口直达次动作（如 JSON 附着行右侧可提示 `打开 ↵ · 格式化复制 ⌘↵`；Base64 优先给出 `复制解码结果 ↵`）。
   - 右侧控制：`预览 ⇥` 胶囊键帽按钮（点击或按 `Tab` 展开/收起，文本上限 8,000 字符滚览、图片 `156pt` 大图预览）+ `×` 清除按钮（`Esc` 层级回退 / `⌘⎋` 一步清退回首页）。
4. **Unified Vertical List（全态共用的纯单列结果流，彻底取消 4 列工具网格）**：
   - 分区头（`26pt` 高，首组上边距 `6pt`，组间上边距 `12pt`）：`11pt` SF Mono 小写标尺（如 `instant // 即时结果`、`tools // 工具与入口`、`apps // 应用`、`shortcuts // 快捷入口`、`files // 文件`、`web // 网页搜索`、`actions // 可用操作`）。支持 `⌘↑` / `⌘↓` 跨分组首行跳越。
   - **Web Fallback 三段视觉位置**：零命中时置顶；仅弱命中（`< 1200`）时沉底保留 1 条 `web // 网页搜索` 兜底行；强命中或作用域模式隐藏。
   - 单列 `ResultRowView`（`42pt` 固定行高，左右内边距 `12pt`，横向图标与文本间距 `12pt`）：
     - 左侧图标：`22×22pt`（应用/文件为真实高清图标；内置工具与插件使用克制线形图标 + 极淡 `fogDeep` 圆形/圆角底托，不再强行截断名称）。
     - 中间主副标题：**主标题**（`13pt` Medium `ink`，完整名称如 `JSON 工作台`、`终端与访达`）+ 可选环境徽章（如 `prod` Blush 底 / `test` Mist 底）+ **单行副标题**（`11.5pt` Regular `secondary`，单行不换行；纯文本/工具优先同栏紧接或两行紧致排布）。
     - 右侧标尺与快捷角标：
       - 未选中态：右侧展示小写 mono 关键词胶囊（如 `json`、`note`、`tf`、`kill`）+ 前 9 行带 `⌘1`–`⌘9` 微标（`10.5pt` SF Mono `tertiary`）。
       - 选中态：整行切换为 `rowSelected` 漂浮雾白卡片面，右侧显示 **迷你墨水动作胶囊**（如 `打开 ↵`、`计算 ↵`、`切换 ↵`）+ 副动作微提示（如文件结果额外显现 `定位 ⌘↵`、`复制路径 ⌘⇧C`）。
5. **State 4 · `⌘K` Action Stack Drawer（底部叠卡动作抽屉）**：
   - 触发后主结果区叠加 `scrimDim` 遮罩并微缩退后（`scale: 0.985`）；底部升起 `18pt` 圆角磨砂白边抽屉（左右距面板边缘 `8pt`，底部距 Footer `8pt`），抽屉顶部露出一道 `6pt` 半透明叠卡边（`scale: 0.95`）。
   - 抽屉头部：显示 `action_stack // ⌘K` 小写标尺 + 当前目标图标与名称（如 `Safari` 或 `report.pdf`）。
   - 动作列表：每行 `36pt` 高，展示动作图标、动作名、`1–9` 快捷键徽章（支持 `⌘1–9` 直达）与原生映射快捷键（`↵` / `⌘↵` / `⌘⇧C`）；对于**保持面板原地刷新**的动作（如 `固定到首页顶部`、`结束进程`、`关闭标签页`、`置顶便笺`），右侧可带极轻的 `stay` / `↻` 微标提示（执行后不关窗并原地刷新焦点）。选中行采用实体 Ink 胶囊或高对比雾白高亮。
6. **Panel Footer（`30pt` 高）**：
   - 顶部 `0.5pt` `hairline` 分隔线。
   - 左侧：`// dontstool` + `·` + 状态（`ready` / `composing` / `searching` / 警告提示 / 克制更新胶囊 `● v1.x 可更新`）。
   - 右侧：上下文键位引导（Home 态：`←→` 胶囊 · `↑↓` 选择 · `⌘1–9` 直达 · `⌘K` 操作 · `esc` 关闭；作用域空参数态：`⌫` 退回首页 · `⌘⎋` 归零；附着态：`tab` 预览 · `↵` 执行 · `esc` 返回；`⌘K` 态：`↑↓` 选择 · `↵` 执行 · `esc` 收起）。

---

### 5.2 Tool Workspaces / 独立工具工作台（JSON / 时间戳 / 编解码 / Hash / UUID / 翻译）

所有独立工作台窗口均取消原本硬灰/蓝色系统按钮，改用 **Fog Stack 双层画布架构**：
- **窗口外底**：`canvas`（`#E9EBEC` / `#17181A`），彻底融入屏幕冷雾氛围。
- **融合顶栏（`40pt` 高，贴合 macOS 红黄绿交通灯 `Color.clear.frame(width: 68)`）**：
  - 左侧：窗口标题（`13.5pt` Medium `ink`）+ 状态点胶囊（如 JSON 合法性：Sage 绿点 `有效 JSON` / Blush 红点 `第 12:4 行错误`）。
  - 中央：模式切换器改为 **Fog 分段胶囊**（`fogDeep` 胶囊槽底 + 选中项使用 **Ink 实体胶囊** 或高对比卡片块，无蓝底）。
  - 右侧：置顶图钉（开启时变为 Ink 实心小方/圆胶囊，不用蓝色）、重命名铅笔图标。
- **工作区内容容器**：每个编辑器/结构树/结果卡片均包裹在 **`14pt` 圆角磨砂白边卡片**内，卡片间留 `8pt` 冷雾间距。输入框聚焦边框改为 `controlBorder`（35% Ink），彻底移除蓝色焦点环。
- **各工具专项精简**：
  1. **JSON 工作台**：由 3 层顶栏精简为 **2 层顶栏**（40pt 融合顶栏 + 34pt 上下文操作条：`格式化 / 压缩 / 转义 / 去转义` + `折叠菜单` + `粘贴/复制/清空/送入对比`）。JSONPath 面包屑嵌入代码编辑卡片内部顶部（`28pt` 高），激活层级标签使用 `fogDeep` + `ink` 标尺。对比模式主按钮「对比 ⌘↩」使用 **Ink 实体胶囊**。
  2. **时间戳工作台**：顶部 `44pt` 实时时钟卡片（Sage 状态圆点 + `15pt` 等宽秒数 + 日期 + 复制秒/毫秒 + 暂停键），中间智能输入卡片 + 6 颗 Fog 描边偏移胶囊（`现在 / 今日 00:00 / 昨日 00:00 / -1h / +1h / +1d`），下方 2×3 结构化结果卡片（每卡 `14pt` 圆角，右上角小标尺，左下角大号等宽值，点击整卡复制并闪烁 Sage 对勾）；**底栏移除重复的完整时区 ID**，仅保留 `// timestamp` 与简短提示。
  3. **Base64 / URL / Hash / UUID**：
     - Base64 / URL：移除无意义的静态「实时转换」胶囊，仅在解码非法时显示 Oat-Amber/Blush 内联提示；明确分隔「送回左侧」（`arrow.uturn.left`）与「互换」（`arrow.left.arrow.right`）。
     - Hash：4 行算法卡片（`MD5 / SHA-1 / SHA-256 / SHA-512`）采用 Fog 卡片内嵌分隔线列表，算法名用小写/等宽标尺胶囊，点击行复制。
     - UUID：将顶栏与内容区的两处数量控制**合并为内容区顶条统一控制**（预设胶囊 `1 / 5 / 10 / 20` + 自定义输入框 + `大写 / 连字符` Fog 切换胶囊 + Ink 主按钮 `重新生成 ⌘↩`）。
  4. **独立翻译工作台**：双栏 Fog 卡片（原文 / 译文），主按钮「翻译 ⌘↩」为 Ink 实体胶囊，原「网页翻译」降为次级纯图标按钮（`globe`）。

---

### 5.3 Quick AI Workspace / AI 快问窗口

- **窗口布局**：沿用并统一 `220pt` 左侧 Fog 侧栏 + 右侧工作区（侧栏底色 `canvas` `#E9EBEC` / `#17181A` 叠微磨砂，与本地便笺共享完全一致的 Sidebar 样式：红黄绿避让区 + 新建 `+` / 折叠 `⌘\` + 搜索框 + `today / yesterday / earlier` 小写标尺分组 + 底部会话计数）。
- **40pt 融合顶栏**：对话标题 + 模型状态胶囊（Sage 绿点表示就绪；Oat-Amber 点表示未配置）+ 置顶 + 新窗口 `⌘N` + 设置。
- **消息卡片层次**：
  - **用户消息卡**：`12pt` 圆角，采用 **Mist 极淡雾面底**（Light `#E4EAEE` 45% / Dark `#2A3238` 50%）+ `1pt` 白边/微光边，彻底替代原本的蓝色 `accentFill`。
  - **AI 回答卡**：`12pt` 圆角磨砂白卡（`cardFrost` + `cardBorder`），代码块使用 `fogDeep` 凹槽 + 等宽标尺语言头。
  - **未配置引导卡**：居中放置一张 Fog Stack 磨砂卡，顶部嵌入 **Sage → Mist 有机渐变嵌块**（`64pt` 高，居中白色 `sparkles` 图标），下方说明文字 + Ink 实体按钮「前往模型服务设置」。
- **底部输入槽（Composer）**：磨砂卡片输入框（`12pt` 圆角）+ 图像按钮 + **Ink 实体圆形/圆角发送按钮**（`arrow.up`），流式生成中切换为描边「停止生成 `esc`」胶囊。

---

### 5.4 OCR Studio / OCR 识图工作台

- **40pt 融合顶栏去噪**：
  - 左侧：交通灯避让 + `OCR 识图` + 引擎分段胶囊（`离线 Vision / AI 视觉`）。
  - 中央：**仅当选择 `AI 视觉` 时平滑显示输出模式分段**（`纯文本 / Markdown / 翻译`），选择 `离线 Vision` 时收起该分段，彻底消除灰置占位拥挤。
  - 右侧：紧凑模型状态点胶囊 + 置顶 + 设置。
- **双栏磨砂工作台**：
  - **左卡（原图输入）**：`14pt` 圆角磨砂卡；空态时展示居中 **Mist → Sage 淡雅圆角嵌块**与 `粘贴截图 ⌘V`（Ink 实体主按钮）+ `框选截屏`（描边次按钮）；有图时右下角浮动 `适应 / 100%` Fog 胶囊。
  - **右卡（识别结果）**：`14pt` 圆角磨砂卡；顶部工具条拉开主次层级：
    - **主动作**：右侧 Ink 实体胶囊 `复制 ⇧⌘C`（已复制时瞬变 Sage 对勾提示）。
    - **次动作**：紧凑图标组（`重识别 ⌘R`、`保存至便笺` 下拉、`带图问 AI`、`渲染/源码` 切换）。
- **底栏（`26pt`）**：`// ocr` + 状态提示 + `识别后自动复制` 勾选 + `字符数`（`.monospacedDigit()`）+ `esc` 键帽。

---

### 5.5 Local Notes & Web NotesEditor / 本地便笺与 Web 编辑器

- **原生宿主壳层**：左侧 `220pt` 侧栏与 Quick AI 100% 同源；选中便笺行采用 `rowSelected` 雾白块 + `1pt` 白边；「最近删除」切换按钮置于侧栏底部；编辑区 `40pt` 顶栏标题采用 `14pt` Medium `ink`。
- **Web 编辑器样式同步（`Web/NotesEditor/src/editor.css`）**：
  为消除 WebView 与原生壳的视觉割裂，同步升级 CSS Custom Properties（并按 `make test-editor` 构建至 `Resources/NotesEditor/`）：

```css
/* Dark Mode (:root) — Fog Stack Dark */
:root {
  color-scheme: dark;
  --canvas: #17181A;
  --surface: #202224;
  --card: #26282B;
  --ink: #F1F2F3;
  --text: #D3D5D7;
  --secondary: #8D9195;
  --muted: #62666A;
  --line: #2F3235;
  --hover: rgba(241, 242, 243, 0.07);
  --code-bg: rgba(241, 242, 243, 0.10);       /* 专用于 .tiptap code 行内代码底 */
  --toolbar-active-bg: #F1F2F3;               /* 工具栏按钮激活 Ink 填充 */
  --toolbar-active-fg: #1C1D1F;               /* 工具栏激活态显式前景色 */
  --selection: rgba(143, 179, 158, 0.28);     /* Sage tint selection */
}

/* Light Mode (:root[data-appearance='light']) — Fog Stack Light */
:root[data-appearance='light'] {
  color-scheme: light;
  --canvas: #E9EBEC;
  --surface: #D9DDDE;
  --card: #FFFFFF;
  --ink: #1C1D1F;
  --text: #3A3C3F;
  --secondary: #5E6266;
  --muted: #8C9093;
  --line: #E3E5E6;
  --hover: rgba(28, 29, 31, 0.05);
  --code-bg: rgba(28, 29, 31, 0.06);          /* 专用于 .tiptap code 行内代码底，绝不黑底黑字 */
  --toolbar-active-bg: #1C1D1F;               /* 工具栏按钮激活 Ink 填充 */
  --toolbar-active-fg: #FFFFFF;               /* 工具栏激活态显式前景色 */
  --selection: rgba(159, 181, 168, 0.36);     /* Sage tint selection */
}
```
- **编辑器细节**：`.tiptap code` 使用 `background: var(--code-bg); color: var(--ink);`；`.editor-toolbar button[aria-pressed='true']` 使用 `background: var(--toolbar-active-bg); color: var(--toolbar-active-fg);`（严禁两者共用同一变量）。正文容器置中（`max-width: 768px`），代码块背景用 `--surface` + `1px solid var(--line)` + `10px` 圆角；引用左竖线使用 `--muted`（不再使用蓝色）；Task Checkbox `accent-color: var(--ink)`。

---

### 5.6 Selection Translation Floating Card / 全局划词翻译浮卡

- **尺寸与材质**：`360 × 310pt`（自适应内容，最大 `380pt`），`18pt` 连续圆角，双层磨砂白边（`ultraThinMaterial` + `cardFrost` + `1pt` `cardBorder`）。
- **键盘作用域边界（不劫持前台应用）**：`Esc` 维持全局可关闭浮卡；`⌘C`（复制译文）、`⌘E`（编辑原文）、`⌘P`（固定/取消固定）**仅在用户点击浮卡使其成为 Key Window（`event.window === panel`）时响应**，浮卡以 `.nonactivatingPanel` 首次浮出且未激活前，绝不截获原前台应用的 `⌘C` 等快捷键。
- **顶栏（`38pt`）**：左侧 `// tr` + 目标语言胶囊（如 `简体中文`）；右侧图钉按钮（`⌘P` 切换，激活态为 Ink 实心圆底）+ 关闭按钮（`Esc`）。
- **内容区**：原文区使用 `12pt` `secondary`（限 3 行可滚），中间 `0.5pt` `hairline` 分隔，译文区使用 `14.5pt` Regular/Medium `text`（舒朗行距 `1.5`）。
- **底栏（动作 + 键盘引导）**：
  - 左侧次动作胶囊：`编辑原文 ⌘E`、`重试`
  - 右侧主动作：**Ink 实体胶囊 `复制译文 ⌘C`**（复制成功瞬变 Sage 提示 `已复制 ✓`）
  - 最底部极细标尺：`hold 0.5s · ⌘P 固定 · esc 关闭`（`10pt` SF Mono `tertiary`）。

---

### 5.7 Settings Window / 设置窗口（10 → 7 Tab 重组）

- **窗口尺寸**：`820 × 580pt`，不可缩放或可小幅缩放，背景为 `canvas`（`#E9EBEC` / `#17181A`）。
- **左侧栏（`188pt` 宽）**：
  - 顶部标识：`// dontstool`（取代原蓝色 `DT` 方块），下方小写标尺副标 `settings · local_only`。
  - 7 个一级导航项（`34pt` 行高，`10pt` 圆角）：
    1. `通用` (`gearshape`)
    2. `网址与搜索` (`link`) — 顶部 Fog 分段切换「网址快捷入口」与「搜索引擎」
    3. `工具与插件` (`square.stack.3d.up`) — 上组「内置工具开关」，下组「Sidecar 插件源与安装」
    4. `AI 与翻译` (`sparkles`) — 「场景绑定与模型配置」+「目标语言与划词翻译」
    5. `同步与备份` (`icloud`) — 「Cloudflare R2 同步」+「本地备份与历史快照」
    6. `使用指南` (`book.closed`) — 搜索条 + 分类胶囊 + Fog 指南卡片（图标底托采用 Sage/Oat/Mist/Blush 有机色块）
    7. `关于` (`info.circle`) — 版本、签名状态、Sparkle 更新与隐私边界
  - **导航选中态**：采用 **Ink 实体胶囊/圆角块**（Light `#1C1D1F` 底 + `#FFFFFF` 文字图标；Dark `#F1F2F3` 底 + `#1C1D1F` 文字图标）或漂浮纯白高亮卡片，与未选中 `secondary` 形成清晰主次。
  - **底角**：热键帽 + `呼出启动器`。
- **右侧内容区**：
  - 页面标题：`24pt` Regular `ink`（如 `通用`）+ 右侧小写 mono 标尺（如 `general_prefs`）。
  - 分组容器（`SettingsGroup`）：大写/小写 mono `sectionCaption` + 磨砂白边分组卡（`14pt` 圆角、`cardFrost` + `1pt` `cardBorder`、`hairline` 内部分隔）。
  - **控件去蓝**：Toggle 开关使用 `.tint(Theme.ink)`（或自定义 Ink 开关胶囊），主 CTA（「添加模型」「确认安装」「导出备份」）全部为 **Ink 实体胶囊**，次级按钮为 `controlFill` + `1pt` `cardBorder` 描边胶囊。

---

### 5.8 Onboarding Welcome Stack / 首次运行引导叠卡

- **窗口壳层与尺寸**：`480 × 380pt` **无标题栏透明无边框浮窗**（`OnboardingWindowController` 须移除 `.titled` 原生窗口边框，设置 `isOpaque = false`、`backgroundColor = .clear`、`isMovableByWindowBackground = true`、`hasShadow = false` 由 SwiftUI 自绘叠卡投影），以完整容纳背后 2 张物理叠卡边缘与顶部渐退阴影，同时保留 `Esc` 关闭与 `↵` 触发「开始使用」。
- **构图层次（忠实还原 Fog Stack）**：
  - **画布背景层**：`canvas`（`#E9EBEC` / `#17181A`）右上或左下溢出超大 `140pt` Black 字重 `Ghost Word`（如 `//` 或 `TOOLS`），透明度 `6%–8%`。
  - **背卡层（2 张叠卡边缘）**：前景主卡上方露出 `14pt` 与 `26pt` 两张背卡顶缘（`scale 0.94 / 0.88`，`opacity 0.65 / 0.35`），左角标分别印着 `01_hotkey`、`02_privacy` 小写 mono 字样。
  - **前景主卡**：`22pt` 圆角磨砂白边卡片，内部包含：
    - 顶部标尺：`// welcome` · `macos_26`
    - **Sage → Mist 有机渐变嵌块**（`88pt` 高，`14pt` 圆角，内置轻柔叶子/光影纹理与居中 `36pt` 白色 `command` 图标）。
    - 标题：`欢迎使用 DontsTool`（`22pt` Regular `ink`）
    - 4 条精炼价值要点（`12.5pt` `text`，左配小墨水圆点 `4pt`）：
      1. 按 `⌥Space`（或双击修饰键）随时呼出启动器，支持全键盘与中文拼音；
      2. 在空搜索框按 `⌘V` 粘贴文本或截图，自动匹配格式化、识字、翻译或 AI；
      3. 应用与文件检索、模型密钥与便笺全部本机运行与钥匙串加密存储；
      4. 选中任意文字长按鼠标右键 / 双指停留，即可触发无打扰划词翻译。
    - 底部操作条：左侧次级描边按钮 `打开设置`，右侧 **Ink 实体胶囊主按钮 `开始使用 ↵`**（支持 `↵` 直接完成、`Esc` 关闭）。

---

## 6. Motion & Tactile Rhythm / 动效与物理反馈节奏

所有动效须通过 `Motion.swift` 统一读取 `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`：开启「减弱动态效果」时所有时长收敛为 `0.001s`（瞬切，无位移缩放）。

| Interaction | Duration | Timing Curve / Spring | Visual Behaviour / 视觉细节 |
| --- | --- | --- | --- |
| **Launcher Enter** | `180ms` | `cubic-bezier(0.2, 0.8, 0.2, 1)` | 透明度 `0 → 1`，窗口原点垂直上浮 `+8pt`（`CADisplayLink` 驱动） |
| **Launcher Exit** | `120ms` | `cubic-bezier(0.4, 0, 1, 1)` | 透明度 `1 → 0`，微沉 `-4pt`，完成后异步恢复前一个前台 App |
| **Launcher Height Morph** | `160ms` | `spring(response: 0.22, dampingFraction: 0.88)` | 高度向下方平滑伸缩；**`isComposing == true` 时完全禁用伸缩** |
| **Pinned Strip Collapse** | `150ms` | `easeOut` | 输入首个字符时胶囊条向上淡出并收起高度，过渡平滑不闪烁 |
| **Selection Glide** | `130ms` | `cubic-bezier(0.2, 0.8, 0.2, 1)` | `SelectionBoundsKey` 驱动单列高亮卡片顺滑追踪上下键盘移动 |
| **`⌘K` Drawer Rise** | `180ms` | `spring(response: 0.24, dampingFraction: 0.86)` | 抽屉自底 `offsetY: +16pt` 升起，背景列表同步 `scale(0.985)` + `scrimDim` |
| **Press Tactile** | `90ms` | `easeOut` | 胶囊与列表点击微缩 `scale(0.985)` |
| **Toast Enter / Hold / Exit** | `180ms / 1.4s / 140ms` | `easeOut` | 底部磨砂胶囊浮现与淡出 |

---

## 7. Accessibility, Keyboard & Verification Checklist / 无障碍与视觉走查标准

1. **WCAG 对比度底线**：
   - 正文与主标题（`ink` / `text` vs `cardFrost` / `canvas`）对比度 `>= 7:1`；
   - 可读副标题与设置描述（`secondary` `#5E6266` on `#E9EBEC` ≈ `5.05:1`，Dark `#8D9195` on `#17181A` ≈ `5.64:1`）均满足 WCAG AA `>= 4.5:1`；`tertiary`（`#8C9093` / `#62666A`）仅用于标尺与装饰性弱提示。研发与 `@verifier` 须重点核查设置页副标题与启动器副标题的对比度可读性！
2. **Reduced Transparency（降低透明度）**：
   - 开启系统「降低透明度」时，所有 `.ultraThinMaterial` 必须跳过，表面自动降级为不透明 `card`（Light `#FFFFFF` / Dark `#26282B`）与 `hairline` 边框，不得出现灰糊糊一片。
3. **VoiceOver 与键盘**：
   - 所有纯图标按钮（`//`、设置齿轮、置顶图钉、清除 `×`）须保留清晰的中文 `.accessibilityLabel()`；
   - `pinned_apps` 胶囊与单列 `ResultRowView` 须正确透传 `.accessibilityAddTraits(isSelected ? .isSelected : [])`。
4. **Stitch 视觉校对参考稿位置**：
   - 本设计系统配套的桌面端高保真视觉对照图保存于 `docs/design/fog-stack/`（含启动器 Home 态、搜索态 + `⌘K` 叠卡、独立工作台、设置与引导页参考图及对照说明），供 RD 还原与 `@verifier` 走查比对。
