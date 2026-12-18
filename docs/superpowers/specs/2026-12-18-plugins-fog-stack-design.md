# DontsTool × Fog Stack 插件生态视觉与交互设计规范

> **文档角色（Document Role）**：本文件是 DontsTool「插件生态全面重构」的 UI/UX 权威设计规范，严格承接根目录 [DESIGN.md](../../../DESIGN.md)（Fog Stack 桌面端设计系统）与 [2026-12-18-plugins-overhaul-pm-spec.md](2026-12-18-plugins-overhaul-pm-spec.md)（PM 需求规范），供宿主仓研发、官方插件仓研发及 `@verifier` 独立走查对照。
>
> **风格铁律**：全量沿用 Fog Stack 冷雾灰画布（Light `#E9EBEC` / Dark `#17181A`）、磨砂白边卡片（`ultraThinMaterial` + `cardFrost` + `1pt` `cardBorder`）、纯墨水单焦点（`#1C1D1F` / `#F1F2F3`）、**零系统蓝**、小写 SF Mono 标尺（`//`）与 5 款有机低饱和色块（Sage / Oat / Milk Tea / Blush / Mist）。
>
> **兼容性红线**：严格遵守 `schemaVersion: 1` 向后兼容。所有新视觉元数据均通过可选字段或解析宽容层承接，现有 `v1.2.1` 插件包零改动即可平滑融入 Fog Stack 视觉体系。

---

## 1. 设计原则与 Fog Stack 生态视觉基线

外部 Sidecar 插件虽运行于独立进程，但在用户眼中它们就是 DontsTool 原生套件的一部分。为避免「主应用极简克制、插件五颜六色」的割裂感，全插件生态遵循 **5 条设计纪律**：

1. **视觉主权归宿主，语义信号归插件**：插件只声明语义（`symbol`、`tint`、`badge`、`group`、`preferences`），绝不自带硬编码 hex 色值或异构表单样式；所有卡片材质、圆角、字重与间距由宿主 `Theme.swift` / `Metrics.swift` / `FogComponents.swift` 统一渲染。
2. **启动器列表「克制单色底托 + 语义微胶囊」，设置页「有机色块名片」**：
   - 在 **启动器 42pt 高频结果行** 中，`IconTile` 对符号/字形类图标继续采用中性 `fogDeep.opacity(0.65)` 圆角底托 + 单色 `ink` 线形符号（真实 `.app` 与文件图标保持原貌），仅通过 **Badge 胶囊** 呈现低饱和有机色语义——杜绝整列列表变成彩色图标彩虹墙。
   - 在 **设置页「工具与插件」卡片** 与 **权限确认 Sheet / 空态卡片** 中，使用 `32×32pt`（空态 `40×40pt`）的 `FogOrganicSwatchCard` 有机低饱和渐变底托作为插件身份名片，拉开管理界面与高频检索流的视觉节奏。
3. **单焦点与纯墨水主动作（Anti-Blue Gate）**：设置页与启动器内不得出现系统蓝（`#007AFF` / `#0A84FF` / `Color.blue` / `.borderedProminent`）。所有主 CTA（`更新全部`、`一键安装全部推荐`、`确认安装`、`在启动器中选中主动作`）、激活的分段滑块与开启态 Toggle 开关一律使用 **Ink 实体填充**（Light `#1C1D1F` + `#FFFFFF`；Dark `#F1F2F3` + `#1C1D1F`）。
4. **标题字重不越界**：除 `//` 品牌符号与背景 `Ghost Word` 外，卡片标题、分组标题、按钮文字最高仅用 `Medium`（`500`），页面主标题保持 `24pt Regular`（`400`）。
5. **可读次级文本对比度铁律**：所有副标题、描述、路径与权限说明一律使用已校准 WCAG AA（`≥ 5.0:1`）的 `Theme.secondary`（Light `#5E6266` / Dark `#8D9195`）；`Theme.tertiary`（`#8C9093` / `#62666A`）仅用于小写 mono 标尺、版本号、键帽与次级装饰提示。

---

## 2. 设置页「工具与插件」全面重设计（Tab 3）

### 2.1 窗口级导航与 3 段顶层信息架构

将原本纵向堆叠超过 `2000pt` 的表单式 `ToolsAndPluginsTabView` 重构为与「网址与搜索」完全同源的 **Fog Stack 3 段式插件管理与市场工作台**，窗口尺寸沿用 `820 × 580pt`（左侧 `188pt` 磨砂侧栏 + 右侧 `632pt` 主内容区，水平内边距 `22pt`，有效内容宽度 `588pt`）。

#### 1. 左侧栏更新角标（Sidebar Update Badge）
- **位置**：`SettingsRootView` 侧栏「工具与插件」行最右侧，与「同步与备份」冲突角标完全同款几何。
- **触发条件**：当 `pluginInstaller` 已拉取目录中存在 `updateCount > 0`（已安装插件有新版且满足 `minHostVersion`）时显示。
- **视觉规范**：
  - 字体：`10.5pt` SF Mono Medium，显示数字（如 `2`）。
  - 未选中态：背景 `Theme.statusWarning.opacity(0.16)`（Oat-Ochre 柔和底），前景 `Theme.statusWarning`，胶囊内边距 `6pt × 1.5pt`。
  - 选中态（整行为 Ink 实底）：背景 `Theme.onInk`，前景 `Theme.ink`，确保高对比度。
  - 无障碍：`.accessibilityLabel("\(updateCount) 个插件可更新")`。

#### 2. 页面标题与 3 段 `FogSegmentedControl`
- **标题行**（由 `SettingsRootView` 统一渲染）：`工具与插件`（`24pt` Regular `ink`）+ `FogPillBadge("tools_&_plugins", style: .frost, compact: true)`。
- **顶层分段控件**（位于标题行下方 `14pt`，居左贴齐）：使用 `FogSegmentedControl`，轨道 `Theme.fogDeep` + `0.5pt` `Theme.hairline`，激活滑块为 `Theme.ink` 实体胶囊 + `Theme.onInk` 文字：
  1. **`已安装插件`**（默认选中）：当有可更新插件时显示 `已安装插件 · N`（或文字右侧紧跟 `5pt` `statusWarning` 圆点 + mono 数字），不另行撑高控件。
  2. **`插件市场`**：当官方推荐存在未装插件且用户当前已装为 0 时，可在文案后显示极轻 `· 7` 标尺提示。
  3. **`内置工具`**：承载既有 `ToolsSettingsTabView`（`built_in // 内置工具开关`），零学习成本。
- **全局反馈横幅（Status Banner）**：位于分段控件正下方（仅 `statusMessage != nil` 时条件平滑出现，间距 `12pt`）：
  - 成功：`Theme.statusReady`（Deep Sage `8%` 底 + `24%` 边 + `checkmark.circle.fill`）
  - 失败：`Theme.statusError`（Muted Terracotta `8%` 底 + `24%` 边 + `exclamationmark.triangle.fill`）
  - 圆角 `12pt`，内边距 `12pt × 8pt`，右侧配 `×` 关闭按钮。

---

### 2.2 分段一：`已安装插件`（Installed Plugins）

#### A. 顶部状态概览与快捷动作卡（Overview & Actions Bar）
采用单张 `FogSurface(cornerRadius: 14, shadowRadius: 8, shadowY: 2)`，内边距 `14pt × 12pt`，水平左右分栏：
- **左侧状态摘要**：
  - 第一行（`13pt` Medium `ink`）：`本地插件` + 紧随一颗 `FogStatusDot`（全部正常为 `.ready` Deep Sage；有异常为 `.error`；有更新或待配置为 `.warning`）。
  - 第二行（`11pt` SF Mono `secondary`，分段以 ` · ` 连接）：
    - 基础统计：`已加载 7 个`
    - 可更新时追加（`statusWarning` 色）：`2 个可更新`
    - 缺失必填配置时追加（`statusWarning` 色）：`1 个待配置`
    - 加载异常时追加（`statusError` 色）：`1 个加载异常`
- **右侧动作组**（间距 `8pt`，全部采用胶囊按钮）：
  1. **有可更新插件时前置主 CTA**：`SettingsPrimaryButton(title: "更新全部（\(updateCount)）")`（纯墨水实体胶囊；批量校验中显示 `校验中…` 并禁用）。
  2. **次级描边按钮**（`FogSecondaryButtonStyle(compact: true)`）：
     - `检查更新`（检查中切换 `检查中…`）
     - `重新加载`
     - 目录快捷图标按钮（`folder`，`28×26pt` 胶囊描边，`.help("打开用户插件目录")`，`.accessibilityLabel("打开插件目录")`）——减少按钮文字换行，保持 588pt 宽单行舒朗。

#### B. 轻量搜索框（Installed Search Bar）
- **显示时机**：已安装插件数 `>= 1` 时显示于概览卡下方 `10pt`（或 `>= 4` 时默认展开；推荐只要已安装 `>= 1` 即常驻，保持布局稳定不跳动）。
- **视觉规格**：全宽（`frame(maxWidth: .infinity)`）单行输入槽，高 `32pt`，圆角 `10pt`（`.continuous`），背景 `Theme.fogDeep.opacity(0.62)`，失焦描边 `0.75pt` `Theme.hairline`，聚焦描边 `1pt` `Theme.controlBorder`（35% Ink，零蓝环）。
- **内部元素**：左侧 `magnifyingglass`（`12pt` `tertiary`）+ 输入文本（`12.5pt` Regular `ink`，Placeholder：`搜索已安装插件名称、ID 或关键词…`）+ 右侧有词时显示 `xmark.circle.fill` 清除按钮与匹配计数标尺（如 `2/7`，`10.5pt` SF Mono `tertiary`）。

#### C. 已安装插件磨砂卡片（Collapsible Plugin Card）
每条已安装插件为**独立磨砂白边卡片**（`FogSurface(cornerRadius: 14, shadowRadius: 6, shadowY: 2)`，卡片间距 `8pt`），彻底取代旧版挤在单张大卡内的平铺列表，既支持顺畅展开配置表单，又符合 Fog Stack 卡片呼吸感。

##### 1. 收起态布局（Collapsed Header Row，最小高度 `62pt`，内边距 `14pt × 11pt`）
自左向右 3 栏布局（间距 `12pt`）：
- **左栏（图标名片）**：`32×32pt` `FogOrganicSwatchCard`（圆角 `8pt`）：
  - 若插件有有效 `iconPath`：直接渲染包内图标（`32×32pt`，`8pt` 连续圆角裁剪 + `0.5pt` `cardBorder`）。
  - 否则读取 `manifest.homeEntry?.symbol` 与 `tint` 映射到的 `Theme.OrganicSwatch`（默认 `.mist` + `puzzlepiece.extension`）；若 `record.status` 为 `.failed`，强制采用 `.blush` + `exclamationmark.triangle`。
- **中栏（信息主干，`maxWidth: .infinity`）**：
  - **第一行（标题与徽章流，间距 `6pt`）**：
    - 插件名：`13pt` Medium `Theme.ink`（`.lineLimit(1)`）
    - 版本号：`v1.2.1`（`11pt` SF Mono `Theme.tertiary`）
    - 来源胶囊：`FogPillBadge`（`compact: true`）：官方仓库 `CrxusDonts/DontsTool-Plugins` 简化显示 `官方`（`.fog`）；本地未记录元信息的目录显示 `本地开发`（`.fog`）；第三方源显示 `owner/repo`（`.fog`，mono）
    - 状态微标（按优先级最多显示 1–2 颗，避免溢出）：
      - 有新版：`FogPillBadge("可更新 v1.3.0", style: .organic(.oat), compact: true)`
      - 缺必填配置：`FogPillBadge("待配置", style: .statusWarning, compact: true, showsStatusDot: true)`
      - 加载异常：`FogPillBadge("加载失败", style: .statusError, compact: true, showsStatusDot: true)`
  - **第二行（关键词 + 简介，间距 `6pt`，上距 `4pt`）**：
    - 关键词胶囊：最多展示前 `4` 个 `ShortcutTag(keyword:)`，超出追加 `+\(extra)`（`10.5pt` SF Mono `tertiary`）；
    - 插件简介：`11.5pt` Regular `Theme.secondary`，`.lineLimit(1)` 尾部截断（展开后完整显示）。
- **右栏（操作控件组，间距 `8pt`）**：
  1. 若存在可用更新：独立 `SettingsPrimaryButton(title: isBusy ? "校验中…" : "更新")`（单卡主 CTA 为 Ink 胶囊，或在已有顶部「更新全部」时亦可采用 `FogSecondaryButtonStyle` + Ink 强调；推荐单卡更新按钮用 **Ink 实体紧凑胶囊**，视觉直觉最强）。
  2. 展开/配置切换按钮（`FogSecondaryButtonStyle(compact: true)`）：
     - 若插件声明了 `preferences`：文案为 `配置`（带小齿轮 `slider.horizontal.3` 或展开时 `收起` + `chevron.up`）；若缺失必填项，按钮旁带 `5pt` `statusWarning` 圆点；
     - 无 `preferences`：文案为 `详情` / 图标 `chevron.down`（展开时旋转为 `chevron.up`，跟随 `Motion.switchEasing`）。
  3. 启停开关：`Toggle` 使用 `FogToggleStyle()`（加载失败时不渲染开关，避免无效交互）。

##### 2. 展开态内容区（Expanded Drawer Body，位于主行下方，以 `0.5pt` `Theme.hairline` 分隔）
点击整行非控件区域或「配置 / 详情」按钮，以 `Motion.switchEasing`（`160ms`）平滑展开，支持多卡或单卡手风琴（推荐**单卡同时展开 1 项**，保持页面紧凑不失焦）。内部垂直间距 `12pt`，左右内边距 `14pt`，底内边距 `12pt`：

1. **区块 A：偏好设置表单（`preferences // 偏好设置`，仅 `manifest.preferences` 非空时显示）**
   - 分区头：`FogSectionHeader(prefix: "preferences", title: "偏好设置", trailing: "即时生效")`
   - 内嵌浅雾容器：`Theme.fogDeep.opacity(0.32)` 底 + `10pt` 圆角 + `0.5pt` `Theme.hairline` 描边，行间 `0.5pt` `Theme.hairline` 分隔，每行左右内边距 `12pt`、上下 `9pt`：
     - **`string` 类型**：
       - 左：`title`（`12.5pt` Medium `ink`，若 `required == true` 尾随 `statusWarning` 颜色 `*`）+ 可选 `description`（`11pt` `secondary`）；
       - 右：`SettingsTextField`（宽 `220pt`，带 `placeholder`），当自定义值不等于 `defaultValue` 时左侧附一枚极轻 `恢复默认` 图标按钮（`arrow.counterclockwise`，`11pt` `tertiary`）。若 `multiline == true`，改为 `TextEditor` 风格 `64pt` 高深雾圆角槽（跨全宽位于标题下方）。
     - **`secret` 类型（钥匙串隔离）**：
       - 左：`title` + `description` + 已存储状态标尺（已存显示 `FogStatusDot(.ready)` + `已存入钥匙串`，未存且必填显示 `FogStatusDot(.warning)` + `待填写`）；
       - 右：遮罩 `SettingsTextField(isSecure: true, placeholder: hasStored ? "••••••••（留空保持不变）" : (placeholder ?? "输入密钥"))`（宽 `190pt`）+ `保存` 紧凑按钮（有输入时启用）+ 已存时显示 `清除` 轻图标按钮（`trash`，`11pt` `tertiary`）。
       - 安全提示：底行小字 `存于 macOS 登录钥匙串（plugin.<id>.<key>），不写入导出包或日志`。
     - **`boolean` 类型**：
       - 左：`title` + `description`；
       - 右：`FogToggleStyle()` 开关（即时写入 `"true"` / `"false"`）。
     - **`select` 类型**：
       - `options.count` 为 `2...3`：右侧渲染 **`FogSegmentedControl`**（如 OCR 的 `AI 视觉` / `离线 Vision`，与工作台顶栏体验 100% 同源！）；
       - `options.count >= 4`：右侧渲染 Fog 风格 `Menu` 下拉胶囊按钮（`controlFill` 底 + `0.75pt` `cardBorder` + `chevron.up.chevron.down` `10pt`）；
       - `options` 为空时安全降级为 `string` 输入框。

2. **区块 B：已授予权限与运行信息（`permissions // 权限与运行信息`）**
   - 分区头：`FogSectionHeader(prefix: "permissions", title: "已授予权限（\(count)）")`
   - **权限胶囊流式换行排布**（Wrapping HStack，间距 `6pt`）：
     - 若零权限：`FogPillBadge("无敏感宿主权限", systemImage: "checkmark.shield", style: .statusReady, compact: true)`；
     - 有权限：按敏感度微分层展示（不刺眼、零系统蓝）：
       - 敏感权限（`secrets`、`openAI`、`openTerminal`、`openFile`、`openApplication`）：`FogPillBadge(permission.displayName, systemImage: symbol, style: .organic(.mist), compact: true)`（其中 `secrets` 使用 `.organic(.oat)`）；
       - 常规宿主能力（`clipboard.write`、`revealInFinder`、`openURL`、`prefill`、`toast`、`refresh`）：`FogPillBadge(permission.displayName, style: .fog, compact: true)`；
       - 每颗胶囊均带 `.help("\(permission.rawValue)：\(permission.summary)")`，悬停即可查看技术字段与影响范围。
   - **运行元信息单行标尺**（上距 `6pt`，`10.5pt` SF Mono `Theme.tertiary`，`.textSelection(.enabled)`）：
     - 格式：`id: com.donts.ocr · mode: daemon · timeout: 1500ms · min_host: v0.5.0`

3. **区块 C：快捷操作底栏（Action Footer，顶部 `0.5pt` `hairline`，上内边距 `10pt`）**
   - 左侧按钮组（间距 `8pt`）：
     - `在启动器中试用`（`FogSecondaryButtonStyle(compact: true)` + `play.fill` `10pt` 图标，仅 `.loaded` 且启用且有关键词时启用；点击调用 `onTryQuery("\(firstKeyword) ")`，直接唤起启动器并进入该插件作用域！）
     - `在访达中显示目录`（`FogSecondaryButtonStyle(compact: true)` + `folder` `11pt` 图标）
   - 右侧危险按钮（仅 `origin == .user` 时显示）：
     - `卸载`：使用克制 Blush/Terracotta 描边胶囊（前景 `Theme.statusError`，底 `Theme.statusError.opacity(0.08)`，边 `Theme.statusError.opacity(0.24)`），点击唤起卸载确认弹窗。

##### 3. 加载失败态卡片（Failed Plugin Card）
- 左侧图标固定为 `FogOrganicSwatchCard(swatch: .blush, symbol: "exclamationmark.triangle", symbolSize: 15, cornerRadius: 8)`；
- 第二行以 `Theme.statusError` 完整折行展示失败原因（如 `需 DontsTool ≥ v0.7.0` / `manifest.json 格式无效`）；
- 右侧隐藏 Toggle，直接提供 `打开目录` 与（用户插件时）`卸载` 按钮，确保损坏插件可一键清理。

##### 4. 零插件空态（Empty Installed State）
采用 Fog Stack 标志性的 **物理叠卡空态卡**（`FogCardStack(cornerRadius: 16, backLabels: ["01_official_suite"])`，居中最大宽 `440pt`，上下留白 `28pt`）：
- 顶部居中 `48×48pt` `FogOrganicSwatchCard(swatch: .sage, symbol: "puzzlepiece.extension", symbolSize: 22, cornerRadius: 12)`；
- 主标题：`尚未安装任何插件`（`15pt` Medium `ink`）；
- 副标题：`官方插件市场提供 7 个精选扩展（AI 快问、OCR 识图、Chrome、文件搜索、进程管理等），支持一键校验安装与即时热重载。`（`12pt` Regular `secondary`，居中多行）；
- 底部按钮组：
  - 主按钮：**纯墨水实体胶囊 `前往插件市场一键安装`**（点击直接切换至「插件市场」分段）；
  - 次按钮：描边胶囊 `打开本地插件目录`（方便开发者软链接本地插件）。

---

### 2.3 分段二：`插件市场`（Plugin Store & Sources）

#### A. 顶部搜索与筛选栏（Store Toolbar）
1. **搜索框**（与已安装分段 100% 同款，Placeholder：`搜索插件市场名称、简介或关键词…`）。
2. **筛选胶囊条**（搜索框下方 `8pt`，单行水平排列，间距 `6pt`）：
   - **状态筛选组**（互斥单选，选中项采用 **Ink 实体胶囊** `pillActiveFill` + `pillActiveText`，未选中采用 `pillIdleFill` + `pillIdleBorder`）：
     - `全部` / `官方推荐` / `未安装` / `可更新`（若无更新项，可将 `可更新` 置灰或仅显示计数 `0`；推荐始终保持 4 颗固定位置不跳动）
   - **可选分类筛选分隔**：当已拉取目录中存在 `>= 2` 种 `category` 时，右侧以 `0.5pt × 14pt` `hairline` 竖线隔开，展示紧凑分类胶囊（`ai` / `开发` / `系统` / `效率`），再次点击取消分类过滤。

#### B. 官方推荐套件横幅卡（Official Suite Banner Card）
- **显示时机**：仅当官方源已成功拉取、存在未安装或可更新的 `official == true` 插件（共 **7 个**官方推荐插件），且当前搜索框为空时展示；若 7 个推荐插件均已安装且为最新，**自动收起该横幅**，减少视觉噪音。
- **视觉规格**：`FogSurface(cornerRadius: 14, shadowRadius: 8, shadowY: 2)`，内边距 `14pt × 12pt`，左侧搭配 `40×40pt` `FogOrganicSwatchCard(swatch: .sage, symbol: "square.stack.3d.up", symbolSize: 18, cornerRadius: 10)`：
  - 中间标题：`官方精选插件套件`（`13.5pt` Medium `ink`）+ `FogPillBadge("7 个官方推荐", style: .organic(.sage), compact: true)`；
  - 中间副标题：`还有 \(pendingCount) 个推荐插件待安装或可更新 · 全部经 SHA-256 校验与最小权限审查`（`11.5pt` Regular `secondary`）；
  - 右侧唯一主 CTA：**纯墨水实体胶囊 `一键安装全部推荐（\(pendingCount)）`**（校验中切换 `校验中…` 并禁用）。

#### C. 市场插件目录列表（Grouped by Source，官方源置顶）
每个已订阅源以 `FogSectionHeader(prefix: source.isBuiltIn ? "official_source" : "custom_source", title: source.name, trailing: "\(count) 个插件")` 为区头，下方每条插件采用磨砂卡片容器（可合并为同源一张 `SettingsGroup` 磨砂卡加 `SettingsDivider`，或独立卡片；**推荐使用同源分组 `SettingsGroup` 卡片 + `SettingsDivider` 紧凑列表**，单屏可同时扫视 4–5 个插件，避免过碎）：

每条市场行（内边距 `14pt × 11pt`，最小高度 `68pt`）：
- **左侧**：`32×32pt` `FogOrganicSwatchCard`（根据 `entry.symbol` + `entry.tint` 渲染，旧目录无此字段时兜底 `.mist` + `puzzlepiece.extension`）。
- **中间**：
  - 第一行（间距 `6pt`）：插件名（`13pt` Medium `ink`）+ `v1.3.0`（`11pt` SF Mono `tertiary`）+ 若 `entry.official == true` 显示 `FogPillBadge("官方推荐", style: .organic(.sage), compact: true)` + 若有 `entry.category` 显示分类小写标尺胶囊（如 `ai` / `dev` / `sys` / `prod`，`.fog` 紧凑态）。
  - 第二行（上距 `3pt`）：`entry.summary`（`11.5pt` Regular `secondary`，最多 2 行）。
  - 第三行（上距 `5pt`，间距 `6pt`）：
    - 关键词胶囊（读取 `entry.keywords`，最多 4 个 `ShortcutTag`）；
    - 若存在 `entry.permissions` 预览：极弱标尺 `\(permCount) 项权限`（`10.5pt` SF Mono `tertiary`）；
    - 兼容性预检查：若 `entry.minHostVersion` 高于当前 `hostVersion`，显示 **`FogPillBadge("需 DontsTool ≥ v\(minHost)", style: .statusError, compact: true, showsStatusDot: true)`**，并直接禁用右侧安装按钮（绝不让用户点完下载才报错！）；兼容时仅在 hover 或弱标尺中显示 `≥ v\(minHost)`。
- **右侧状态与按钮**（固定对齐，间距 `8pt`）：
  - **未安装**：
    - 兼容：`SettingsPrimaryButton(title: isBusy ? "校验中…" : "安装")`（官方推荐项用 Ink 实心主按钮，非官方/示例项可用 `SettingsButton` 描边次按钮，主次一目了然）；
    - 不兼容：禁用态描边胶囊 `不兼容`。
  - **可更新**：
    - `FogPillBadge("v\(installed) → v\(latest)", style: .organic(.oat), compact: true)` + `SettingsPrimaryButton(title: isBusy ? "校验中…" : "更新")`。
  - **已安装且最新**：
    - `FogPillBadge("已安装", style: .statusReady, compact: true, showsStatusDot: true)` + 轻链接按钮 `管理`（`11.5pt` Medium `secondary`，hover 变 `ink`，点击切回「已安装插件」分段并展开/定位该插件）。
- **目录拉取态与错误态**：
  - 拉取中：行内显示小号 `ProgressView().controlSize(.small)` + `正在拉取插件目录…`；
  - 拉取失败：显示 `Theme.statusError` 错误原因 + 右侧 `重试` 描边胶囊按钮。

#### D. 底部「插件源管理」分组卡（Source Management）
置于市场列表最底部，标题标尺 `sources // 插件源管理`（默认展开或超过 1 个自定义源时清晰列出）：
1. **添加自定义源行**：
   - `SettingsTextField(placeholder: "owner/repo 或 https://…/catalog.json", width: 290)` + `SettingsButton(title: "添加源")`（输入非空时可升格为 Ink 紧凑按钮）。
2. **已订阅源列表行**（每源一行，以 `SettingsDivider` 分隔）：
   - 左：源名称 + `官方`（Deep Sage 点徽章）或 `单插件仓`（`.fog`）+ mono 仓库地址 `source.location` + 插件数；
   - 右：`刷新` 描边按钮 +（仅非官方源）`移除` 描边按钮。

---

### 2.4 分段三：`内置工具`（Built-in Tools）

复用既有 `ToolsSettingsTabView`（`built_in // 内置工具开关`），展示微内核 7 项内置工具（应用启动、文本工具、网页搜索、翻译、本地便笺、计算器、快速打开）及 `FogToggleStyle` 开关。底部可加一行极克制的说明标尺：`// 微内核内置热路径工具零外部进程依赖，可按需启停`。

---

### 2.5 安全确认 Sheet 与卸载确认弹窗

#### 1. `PluginInstallConfirmationSheet`（单插件安装/更新审查，宽 `480pt`）
- **画布背景**：`Theme.canvas` + `.tint(Theme.ink)`，内边距 `18pt`，彻底消除 L790 原残留的语义模糊着色（版本号升级 `v1.2.1 → v1.3.0` 使用 `Theme.ink` Medium + Oat 微底，绝不用蓝色）。
- **头部**：`36×36pt` `FogOrganicSwatchCard`（取待装插件 `homeEntry` 对应有机色与符号，兜底 `.mist` + `puzzlepiece.extension.fill`）+ 标题 `确认安装插件` / `确认更新插件`（`15pt` Medium `ink`）+ 副标题 `\(name)（\(id)）`。
- **分组 1：`meta // 插件信息`**（`SettingsGroup` 磨砂卡）：
  - `版本`：`v1.3.0`（更新时 `v1.2.1 → v1.3.0` 带 Oat 胶囊强调）
  - `来源仓库`：mono `staged.sourceRepo`
  - `运行模式`：`长驻进程（daemon）` 或 `单次调用（oneshot）`（新增透明信息）
  - `触发关键词`：关键词胶囊预览
  - `可配置项`（仅当 `manifest.preferences` 非空时显示）：`\(count) 项（含钥匙串密钥）` 或 `\(count) 项，安装后可在插件卡片内配置`
  - `SHA-256 校验`：`checkmark.shield.fill` Deep Sage `校验通过`（或 Muted Ochre `目录未提供哈希`）+ 前 12 位 mono 哈希（hover 显示完整 64 位）。
- **分组 2：`permissions // 申请的宿主权限（N 项）`**：
  - 逐行展示权限中文名 + 简短影响说明（`11pt` `secondary`）+ 右侧 mono `rawValue`；零权限显示 Deep Sage `此插件未申请敏感系统权限。`
- **跨源冲突警示卡（仅 `hasSourceConflict == true` 时显示）**：
  - 使用 `Theme.statusWarning.opacity(0.10)` 底 + `1pt` `Theme.statusWarning.opacity(0.40)` 描边 + `12pt` 圆角；
  - 明确对比旧源与新源，提供强制二次确认 Checkbox（`.tint(Theme.ink)`），未勾选前主按钮 `确认安装` 禁用（`ink.opacity(0.35)`）。
- **底栏按钮**：右对齐 `取消`（描边）+ **`确认安装` / `确认更新`（纯墨水 `SettingsPrimaryButton`）**。

#### 2. `BatchPluginInstallConfirmationSheet`（批量推荐安装 / 批量全部更新，宽 `500pt`）
- 兼容两种标题语义：
  - 批量安装推荐：`安装全部推荐插件（\(items.count) 个）`（左侧 `.sage` 有机图标卡）
  - 批量全部更新：`更新全部已安装插件（\(items.count) 个）`（左侧 `.oat` 有机图标卡）
- **待处理列表**：逐行显示插件名、版本号（更新条目显示 `vOld → vNew`）、关键词、SHA-256 校验盾牌；
- **合并申请权限清单**：去重排序展示全部权限；
- **底栏**：`取消` + **`确认安装（N）` / `确认更新（N）`（纯墨水 `SettingsPrimaryButton`）**。

#### 3. 卸载确认弹窗（Uninstall Confirmation）
- 保持原生系统确认弹窗或 Fog Sheet，明确说明：「将从用户插件目录移除 `\(record.id)` 并立即停用其进程，已保存的插件偏好设置与钥匙串凭据不会被删除。」
- 确认按钮为破坏性样式「卸载」，默认焦点不在危险按钮上防误触。

---

## 3. 启动器内插件条目与全状态交互规范

### 3.1 外部插件 Icon 与 Badge `tint` 语义映射规范

#### 1. `PluginTintParser` 双色名兼容表（宿主 `Theme.swift` + `PluginManifest.swift`）
宿主端新增支持 Fog Stack 5 款有机色名（大小写不敏感，兼容连字符/下划线），同时 100% 保留原有 10 个色名向下兼容：

| Fog 有机色名（推荐新写） | 兼容旧协议色名 | Light 背景 / 前景 / 描边 | Dark 背景 / 前景 / 描边 | 生态统一语义（严禁混用） |
| --- | --- | --- | --- | --- |
| **`mist`** | `blue`、`sky`、`indigo` | `#E4EAEE` 80% / `#394D5C` / 15% | `#2A3238` 80% / `#C6D5E0` / 18% | 网络、浏览器标签、AI 在线模型、本地检索、开发项目、目录/端口定位 |
| **`sage`** | `green`、`teal` | `#C9D8CF` 72% / `#2F523E` / 15% | `#2B3831` 80% / `#B8D0C2` / 18% | 离线引擎就绪、当前活跃上下文（「当前」标签 / 「当前访达」 / 「当前终端」）、双向跳转、官方推荐 |
| **`oat`** | `amber` | `#EFE6D8` 80% / `#6B5335` / 15% | `#3A332A` 80% / `#E5D5BC` / 18% | 书签、中负荷告警（≥300MB / ≥30% CPU）、未配置提示、可更新/待配置微标 |
| **`milkTea`** / `milk-tea` / `milk_tea` | `orange` | `#E8DCCF` 80% / `#6A4E37` / 15% | `#3B3128` 80% / `#DEC9B4` / 18% | 极克制暖色归档标注（日常 7 插件尽量不启用，留给用户自定义或归档场景） |
| **`blush`** | `red`、`purple` | `#F1E2DE` 80% / `#7A423C` / 15% | `#3C2E2C` 80% / `#E8C8C1` / 18% | 高危破坏操作（结束进程）、高负载告警（≥1GB / ≥80% CPU）、超时/异常错误警示 |
| **`gray`** / `fog`（默认） | `gray` / 未知值 | `#D9DDDE` 66% / `#5E6266` / 15% | `#26282B` 80% / `#B0B4B8` / 18% | 历史记录、IDE 版本号、AI/OCR 预设标尺（`code`/`fix`/`md`/`tr`）、常规方向标签 |

> [!IMPORTANT]
> **双仓发版向后兼容发射建议**：
> 旧版 DontsTool 宿主（`≤ v0.6.0`）的 `PluginTintParser` 仅识别旧 10 色名，遇到 `"mist"`/`"sage"` 会回退为 `.gray`；而新宿主已将旧 10 色名无损映射至 Fog 5 有机色。
> 因此：**宿主 `PluginTintParser` 必须同时解析新旧两套色名**（服务第三方新插件），而官方插件仓 `v1.3.0` 在不抬高旧 `minHostVersion`（`0.2.14` / `0.4.0` / `0.5.0`）的前提下，JSON 发射值优先使用 **旧宿主也能准确渲染的规范色名**（`sky` → Mist、`green` → Sage、`amber` → Oat、`red` → Blush、`gray` → Neutral Fog），确保新旧宿主双端零退化！

#### 2. 启动器列表行内 Icon 与 Badge 视觉克制规则
- **`IconTile`（22×22pt）**：
  - `.application` / `.file`：原汁原味展示 macOS 真实高清应用/文件图标（如 Google Chrome、IntelliJ IDEA、Ghostty、PDF 文件）。
  - `.symbol` / `.glyph`：在 `42pt` 启动器列表行内**保持单色克制**（`Theme.fogDeep.opacity(0.65)` 圆角 `6pt` 底托 + `Theme.ink.opacity(0.84)` 符号），绝不对每个列表行的图标底托上彩色，防止出现刺眼的彩色方块列阵。
  - `.image`：包内自定义图标按 `6pt` 连续圆角裁切。
- **`Badge` 胶囊（`ResultRowView`）**：
  - 字号 `10pt` Medium，圆角 `Capsule()`，内边距 `6pt × 1.5pt`，最大宽 `132pt` 尾部截断，使用 `badge.tint.style` 的低饱和有机背景/前景/描边。
  - **单行最多 1 颗 Badge**；文案严格控制在 `2–12` 字符内（如 `当前`、`书签`、`离线`、`:3000 · 428 MB`、`2025.1`、`code`），严禁把整句说明塞进 Badge。

---

### 3.2 `680pt` 单行行尾与底栏次动作收放裁定（回答 PM Spec §3.2 #5）

在 `680pt` 启动器宽度下，一行 `ResultRowView`（有效内宽 `636pt`）已包含 `22pt` 图标 + 标题 + Badge + 主动作 Ink 胶囊（约 `90–120pt`）+ `⌘1` 键帽（`30pt`）。若对所有外部插件再强行在行尾塞入第二个次动作胶囊（如 `强制结束 (SIGKILL) ⌘↵`），会严重挤压中文标题与 Badge 导致大量截断。

**权威收放裁定如下**：
1. **文件类条目（`item.fileAction(.reveal)` / `.copyPath`）**：沿用现有专属快捷胶囊设计（`定位 ⌘↵`、`复制路径 ⌘⇧C`），因其标题多为短文件名且无 Badge，空间充裕。
2. **附着内容条目（`providerID == "content"`）**：沿用现有行尾次动作胶囊（如 `格式化复制 ⌘↵`），因其为短固定标题。
3. **普通外部插件条目（`kill-process` / `chrome` / `quick-ai` / `ocr` / `terminal-finder` / `idea-projects`）**：
   - **行尾（Trailing）**：选中/悬停时**仅展示 1 颗纯墨水主动作胶囊**（如 `结束进程 ↵`、`切换 ↵`、`发送 ↵`、`打开 ↵`，主动作文案建议精炼至 `2–6` 字）+ `⌘1–9` 键帽；未选中时展示关键词胶囊（仅首页/全局入口）+ `⌘1–9` 键帽。
   - **底栏动态次动作图例（`PanelFooterView` 右侧）**：当处于关键词作用域或选中含 `secondaryAction` 的插件行时，底栏右侧**动态渲染当前选中行的真实快捷键语义**（取代泛泛的 `↑↓ 选择 · ↵ 执行`）：
     - 有 `primaryAction`：`↵ <简短动作名>`（最多 6 字，如 `结束` / `切换` / `打开` / `发送`）
     - 有 `secondaryAction`：`⌘↵ <简短次动作名>`（如 `强制结束` / `关闭标签` / `复制路径` / `暂不发送` / `访达显示`）
     - 匹配 `⌘⇧C`（`fileAction(.copyPath)` / `.copyPath` / `.copyURL`）且与 `secondaryAction` 不同项时：`⌘⇧C <复制路径/复制网址>`
     - 末位固定：`⌘K 操作` · `esc 清空`（若总宽超过 `410pt`，优先省略次动作超长后缀为 `4` 字并保留 `⌘K` 与 `esc`）。
   - **结论**：行内保持 Fog Stack 极简呼吸感，零标题截断；底栏像专业终端状态栏一样精准反馈当前选中行的 `↵ / ⌘↵ / ⌘⇧C / ⌘K` 肌肉记忆！

---

### 3.3 慢速插件加载态、超时/异常空态与空参数作用域引导态

#### 1. 慢速插件加载态（Slow Loading State）
解决慢速插件（如 `file-search` Spotlight 查询、首次拉起 daemon 进程）期间列表空白塌陷或无反馈的问题：
- **场景 A：已有快速结果或上次列表结果（`!model.items.isEmpty`）**：
  - 列表区保持当前内容不闪动；
  - `PanelFooterView` 左侧状态切换为：`// dontstool · searching · <插件名>…`（配一颗轻微脉动 `5pt` `Theme.tertiary` 圆点，Respect `Motion.reduceMotion` 时静止）。
- **场景 B：列表为空且正在查询慢速插件（`model.items.isEmpty && model.status.isSearching`）**：
  - 列表区渲染 **Fog 轻量加载占位态**（高度固定 `88pt`，避免面板先塌陷再暴涨）：
    - 居中水平排列：`ProgressView().controlSize(.small)`（或 `6pt` Fog 脉动点）+ `正在查询 \(pluginName)…`（`12.5pt` Regular `Theme.secondary`）；
    - 下方一行极弱标尺：`// slow_phase · 随时继续输入可中断本次查询`（`10.5pt` SF Mono `Theme.tertiary`）。
  - 面板高度自动保留此 `88pt` 区域，结果返回时以 `Motion.heightMorphEasing`（`160ms`）顺滑展开。

#### 2. 插件超时与异常空态（Timeout / Error Empty State）
当 `model.items.isEmpty && !model.status.isSearching`，且 `model.status` 为 `.message(let notice)`（如 `文件搜索 响应超时`、进程 crashLoop、macOS 自动化权限拒绝）：
- **严禁落入「没有找到匹配结果」**！改为渲染 **Fog 错误/警告空态卡**（高度 `148pt`，居中布局，内边距 `20pt × 14pt`）：
  - **顶部有机图标嵌块（`40×40pt`，圆角 `12pt`）**：
    - 超时/进程崩溃/不可用：`FogOrganicSwatchCard(swatch: .blush, symbol: "exclamationmark.triangle", symbolSize: 18)`；
    - 权限引导/未配置：`FogOrganicSwatchCard(swatch: .oat, symbol: "hand.raised", symbolSize: 18)`（或 `slider.horizontal.3`）。
  - **主标题（`13pt` Medium `Theme.ink`）**：自动按关键词归类为「插件响应超时」「无法获取插件结果」或「需要权限或配置」。
  - **副标题（`11.5pt` Regular `Theme.secondary`，最多 2 行居中）**：完整呈现 `notice` 原文（如 `Spotlight 检索不可用，请确认系统聚焦索引已开启或按需授予完全磁盘访问权限`）。
  - **底部轻量动作提示**（上距 `6pt`，间距 `8pt`）：
    - 描边胶囊按钮 `重新查询`（点击重新触发 `refreshSearch()`）；
    - 描边胶囊按钮 `插件设置`（点击关闭面板并直达「设置 → 工具与插件」）。

#### 3. 声明式空参数作用域引导态（Declarative `emptyQueryHint`）
当处于插件关键词作用域且参数为空（`isInEmptyArgumentKeywordScope` 或 `queryText.trimming == keyword`），`items.isEmpty && !status.isSearching && status == .idle`（典型场景：`file `），且该插件声明了 `emptyQueryHint`（或对旧版 `com.donts.file-search` 兜底）：
- **居中引导容器**（高度 `144pt`）：
  - **顶部有机图标嵌块**：`40×40pt` `FogOrganicSwatchCard`，读取该插件 `homeEntry` 对应的 `OrganicSwatch` 与 `symbol`（如 `file-search` 为 `.mist` + `doc.text.magnifyingglass`）；
  - **主标题**：`emptyQueryHint.title`（`13pt` Medium `Theme.ink`，如 `输入文件名开始搜索`）；
  - **副标题**：`emptyQueryHint.subtitle`（`11.5pt` Regular `Theme.secondary`，如 `通过本机 Spotlight 检索本地文件，支持 ⌘↵ 访达定位与 ⌘⇧C 复制路径`）；
  - **可交互示例胶囊**（仅当 `emptyQueryHint.example` 非空时显示，上距 `6pt`）：
    - 样式：`FogPillBadge("试试：\(example)", style: .frost, compact: true)`（或带小箭头 `arrow.turn.down.right`），悬停变 `rowHover`，**点击直接调用 `prefill(example)` 填入搜索框并立即执行搜索**！
- **底栏键位图例**：自动进入 `isInEmptyArgumentKeywordScope` 模式，展示 `⌫ 退回首页 · ⌘⎋ 归零 · esc 清空`。

---

### 3.4 `⌘K` 动作抽屉与 `keepPanelOpen` 原地刷新反馈节奏

#### 1. `ActionPaletteView`（`⌘K` 叠卡抽屉）精确标尺规则
沿用 `DESIGN.md §5.1` 的 `18pt` 磨砂叠卡抽屉 + 顶部 `6pt` 背卡边缘 + 背景列表 `scale(0.985)` 与 `scrimDim`，修正两项插件关键标识：
- **原地刷新标尺 `↻`**：**仅当 `action.refreshesResults == true` 时**在快捷键帽左侧显示 `↻`（`11pt` SF Mono，`selected ? onInk.opacity(0.75) : tertiary`，`.help("执行后保持面板并原地刷新")`）。`prefill` 回填与静态 `hint` 提示彻底移除 `↻`。
- **原生快捷键帽 `nativeShortcut` 完整映射**：
  - `index == 0` → `↵`
  - `action.fileAction == .reveal` → `⌘↵`
  - `action.fileAction == .copyPath` 或 `action.id == "app.copyPath"` 或 `action.id.hasSuffix(".copyPath")` 或 `action.id.hasSuffix(".copyURL")` → **`⌘⇧C`**
  - `index == 1` 且未与 `.reveal` 冲突 → `⌘↵`
  - 所有前 9 项同时保留 `⌘1`–`⌘9` 直达键帽（若与原生键帽同排，间距 `4pt`）。

#### 2. `keepPanelOpen` 连续操作反馈节奏（杀进程 / 关 Chrome 标签页）
以用户在 `kill ` 列表选中第 7 行（`index = 6`）并按下 `↵`（结束进程）或 `⌘↵`（强制结束）为例，定义从触发到原地刷新的精准时序：

| 时间节点 | 视觉与焦点行为 | 禁止事项（Regression Guard） |
| --- | --- | --- |
| **`T = 0ms`（按键触发）** | 面板保持开启不关闭、不闪烁；若当前开启了 `⌘K` 抽屉，抽屉以 `Motion.paletteEasing`（`180ms`）顺滑收起回到列表。 | 绝不隐藏再重开面板；绝不清空当前列表造成白屏。 |
| **`T ≈ 100–140ms`（execute 返回）** | 1. 底部浮出高不透明度磨砂 `ToastView`（Deep Sage `checkmark.circle.fill` + `已结束 node（PID 4821）`，停留 `1.4s`）；<br>2. 宿主静默调用一次 `refreshSearch()`（去重，绝不触发两次）。 | 绝不因 `keepPanelOpen` 和 `refresh: true` 同时触发而发送双倍 RPC 请求。 |
| **`T ≈ 150–200ms`（新列表到达）** | 1. `model.items` 原地差分更新（被结束的 PID 消失）；<br>2. **焦点稳定**：`shouldResetFocus == false`，焦点留在同一索引 `list(6)`（紧邻的下一进程自然顶上，方便连续按 `↵` 批处理；若原为末项则安全钳位至 `list(count - 1)`）；<br>3. **视口防跳顶**：仅当 `index == 0` 触发焦点重置时才滚回首分组顶部；`index > 0` 原地刷新时只对 `currentSelectedItemID` 执行惰性可见保障（`proxy.scrollTo(selectedID)` 不强制 `.top`），视口纹丝不动！ | **彻底禁止**在 `onChange(of: model.items.map(\.id))` 中无条件 `scrollTo(firstSection, anchor: .top)`！ |
| **执行出错时** | 保持面板开启，底部以 `ToastView`（可支持 `isError: true` 时图标切为 `exclamationmark.triangle.fill` + `Theme.statusError`）展示可读错误，焦点与列表不变。 | 不静默吞错，也不意外关闭面板。 |

---

## 4. 7 个官方插件 + 示例插件统一视觉指南

### 4.1 全景视觉标识矩阵（确保启动器与设置页高度一体）

> 下表同时列出 **Fog 语义色** 与 **向后兼容旧宿主发射值**（供插件仓 `v1.3.0` JSON 直接填入，新宿主自动渲染为对应 Fog 有机色）。

| 插件 ID | 显示名 | 分类标尺 | Home Icon Symbol | 设置页有机色卡（兼容发射值） | Home 副标题（精炼无括号） | `group: "instant"` 触发场景 |
| --- | --- | --- | --- | --- | --- | --- |
| `com.donts.quick-ai` | `AI 快问` | `ai` | `sparkles` | **Mist** (`sky`) | `原生流式 AI 问答、代码解释与报错排查` | 有具体提问或预设+内容时的主结果 |
| `com.donts.ocr` | `OCR 识图` | `ai` | `text.viewfinder` | **Sage** (`green`) | `截图识字、Markdown 还原与识图翻译` | 输入本地图片路径（`/` 或 `~/`） |
| `com.donts.chrome` | `Google Chrome` | `productivity` | `globe` | **Mist** (`sky`) | `搜索标签页、书签与历史（tab / bm）` | 不启用（列表流保持 `tool`） |
| `com.donts.file-search` | `文件搜索` | `system` | `doc.text.magnifyingglass` | **Mist** (`sky`) | `按文件名在主目录内检索本地文件` | 不启用（固定使用 `group: "file"`） |
| `com.donts.terminal-finder` | `终端与访达` | `developer` | `terminal` | **Sage** (`teal`) | `访达与终端双向跳转当前目录` | 输入目录路径；或空参命中前台访达/终端的主项 |
| `com.donts.kill-process` | `结束进程` | `system` | `xmark.octagon` | **Blush** (`red`) | `按进程名、PID 或 :端口 筛选并结束进程` | `:端口号` 命中或纯数字精确 PID 命中 |
| `com.donts.idea-projects` | `IDEA 项目` | `developer` | `folder` | **Mist** (`sky`) *(纠偏原 Blush)* | `快速打开 IntelliJ IDEA 最近项目或目录` | 不启用（项目列表保持 `tool`） |
| `com.example.hello-sidecar` | `Hello Sidecar 示例` | `example` | `sparkles` | **Oat** (`amber`) | `输入 hello 体验脚本型 Sidecar 完整协议` | 有输入内容时的主问候结果 |

---

### 4.2 逐插件启动器视觉与文案精细规范

#### 1. `com.donts.quick-ai`（AI 快问）
- **去彩虹收敛原则**：彻底移除 6 个预设的 `indigo / orange / purple / teal / green / blue` 六色标签，所有预设统一采用中性冷雾标尺。
- **启动器条目样式**：
  - **主项（自由提问 / 新建对话）**：Icon `sparkles`；Badge：已配置显示模型名如 `gpt-4.1-mini`（**Mist** `sky`），未配置显示 `未配置`（**Oat** `amber`）；有输入时主项归入 `instant // 即时结果`。
  - **6 个预设项**：Icon 保持对应极简线形符号（`chevron.left.forwardslash.chevron.right`、`wrench.and.screwdriver`、`wand.and.stars`、`terminal`、`text.alignleft`、`photo.badge.plus`）；Badge 统一小写等宽风格词 **`code` / `fix` / `polish` / `cmd` / `sum` / `img`**，色名全部为 **`gray`**（中性冷雾标尺）。
  - **动作文案精炼**：主动作 `发送给 AI`（关闭默认发送时为 `预填对话`），次动作 `预填暂不发送`（对调时为 `立即发送`），`⌘K` 附 `附截图发送`。空参预设的 `prefill` 次动作不标 `↻`。

#### 2. `com.donts.ocr`（OCR 识图）
- **去彩虹收敛原则**：仅区分「离线就绪（Sage）」「AI 已配置模型（Mist）」「AI 未配置（Oat）」「功能标尺（Gray）」，绝不再出现 6 色混杂。
- **启动器条目样式**：
  - **AI 识别剪贴板**：Icon `sparkles`；Badge：模型名（**Mist** `sky`）或 `未配置`（**Oat** `amber`）；未配置副标题修正为 `尚未配置模型，回车前往「设置 → AI 与翻译」绑定视觉模型`。
  - **本地快速识字（离线）**：Icon `bolt.fill`；Badge：`离线`（**Sage** `green`）。当设置 `defaultEngine == "local"` 时置顶首位。
  - **AI 还原 Markdown / 识图翻译 / 框选截屏 / 打开工作台**：Badge 统一收敛为极简标尺 `md` / `tr` / `框选` /（工作台不加冗余 Badge），色名统一 **`gray`**（仅框选默认离线时可用 `离线` Sage）。
  - **本地图片路径（`ocr ~/Desktop/shot.png`）**：归入 `instant // 即时结果`，副标题使用 `PathDisplay.abbreviate` 缩写主目录 `~`。

#### 3. `com.donts.chrome`（Google Chrome）
- **图标**：优先真实 Google Chrome `.app` 图标（兜底 `globe`）。
- **4 级语义 Badge（一眼分层）**：
  - 当前活跃标签页：**`当前`**（**Sage** `green`，替换原蓝底「当前标签」，立刻区分焦点 Tab）；
  - 其他已打开标签页：**`标签页`**（**Mist** `sky`）；
  - 书签：**`书签`**（**Oat** `amber`），副标题 `文件夹 · url`；
  - 历史记录：**`历史`**（**Gray** `gray`）。
- **动作与底栏图例**：
  - 标签页：主动作 `切换`（`↵`），次动作 `关闭标签`（`⌘↵`，`keepPanelOpen` + `refreshesResults: true`，`⌘K` 带 `↻`），复制动作 `复制网址`（`⌘⇧C`），`⌘K` 含 `复制 Markdown`。
  - 自动化权限拒绝空态：副标题清晰写明 `请在「系统设置 → 隐私与安全性 → 自动化」允许 DontsTool 控制 Google Chrome（书签与历史仍可用）`。

#### 4. `com.donts.file-search`（文件搜索）
- **分组与图标**：固定 `group: "file"`（`files // 文件`），真实系统文件图标，**不加额外 Badge** 保持原生文件流纯净度。
- **空参数引导态（`emptyQueryHint`）**：
  - 标题：`输入文件名开始搜索`
  - 副标题：`通过本机 Spotlight 检索本地文件，支持 ⌘↵ 访达定位与 ⌘⇧C 复制路径`
  - 示例胶囊：`file 报告`
- **动作**：`↵ 打开` / `⌘↵ 定位`（行内按钮）/ `⌘⇧C 复制路径`（行内按钮）/ `⌘K 在终端中打开`。

#### 5. `com.donts.terminal-finder`（终端与访达）
- **图标**：访达→终端项优先使用目标终端真实 `.app` 图标（Ghostty / Warp / iTerm2 / 终端）；终端→访达项使用 `folder` 符号（或 Finder 图标）。
- **上下文 Instant 与对称动作**：
  - 当检测到前台为访达或终端时，匹配当前方向的跳转项归入 `instant // 即时结果`，Badge 为 **`当前访达`** 或 **`当前终端`**（**Sage** `green`）；
  - 非前台命中方向归入 `tools // 工具`，Badge 为 **`访达→终端`** / **`终端→访达`**（**Gray** `gray`）；
  - 输入目录路径（`tf ~/Desktop`）归入 `instant // 即时结果`，Badge 为 **`目录`**（**Mist** `sky`），副标题为 `~` 缩写路径；
  - **双向对称快捷键**：无论访达→终端还是终端→访达，主动作皆为 `↵ 打开`，次动作皆为 `⌘↵ 复制路径`（同 `⌘⇧C`），其他终端收纳于 `⌘K` 抽屉。

#### 6. `com.donts.kill-process`（结束进程）
- **图标**：有 `.app` 包路径的进程显示真实应用图标；命令行后台进程显示 `terminal` 克制单色底托。
- **精准 Instant 与资源负载 Badge**：
  - `:端口号` 查询或纯数字精确 PID 命中时归入 `instant // 即时结果`；普通列表归入 `tools // 工具`；
  - **Badge 分级（完全契合 Fog Stack 风险语义）**：
    - 端口命中：`:3000 · 428 MB`（**Mist** `sky`）
    - 高负载（内存 `≥ 1 GB` 或 CPU `≥ 80%`）：`1.42 GB`（**Blush** `red`）
    - 中负载（内存 `≥ 300 MB` 或 CPU `≥ 30%`）：`680 MB`（**Oat** `amber`）
    - 常规进程：`96 MB`（**Gray** `gray`）
- **副标题**：`PID 4821 · CPU 12.4% · ~/Projects/…`（主目录路径统一以 `~` 缩写）。
- **动作**：全部 4 个结束动作（`↵ 结束进程`、`⌘↵ 强制结束`、`⌘K 结束全部同名` / `强制结束全部同名`）均启用 `keepPanelOpen` + `refresh: true` + `refreshesResults: true`，在 `⌘K` 中统一标注 `↻`。

#### 7. `com.donts.idea-projects`（IDEA 项目）
- **图标与色值纠偏**：项目条目显示真实 IntelliJ IDEA `.app` 图标；Home Entry 与设置页名片修正为 **Mist**（`sky`），彻底修正旧版 `purple` 误映射到高危 Blush 色的错位。
- **信息排版升级**：
  - 主标题：`project.name`（如 `DontsTool`）
  - Badge：IDE 短版本号如 **`2025.1`**（**Gray** `gray`），不再挤占副标题空间
  - 副标题：`PathDisplay.abbreviate(project.url)`（如 `~/Desktop/DontsTool`），整洁易扫视
- **动作**：`↵ 用 IDEA 打开` / `⌘↵ 在访达中显示` / `⌘⇧C 复制路径`（`idea.project.copyPath`）/ `⌘K 在终端中打开`。

#### 8. `com.example.hello-sidecar`（Hello Sidecar 示例）
- **定位**：给第三方插件开发者的 Fog Stack + `schemaVersion: 1` 协议全特性示范模板（保持 `official: false`）。
- **覆盖展示**：`group: "instant"` + `tint: "sage"`（`green` 兼容）+ `emptyQueryHint` + `preferences` 三种类型（`string` / `select` / `boolean`）+ `callback` 动作带 `refreshesResults: true` 与 `refresh: true`。

---

## 5. 动效、无障碍与 Stitch 视觉稿走查标准

### 5.1 动效与无障碍约束
- 所有展开/收起卡片、分段切换、空态切换、Toast 与抽屉均经 `Motion.swift` 驱动，遵循系统「减弱动态效果」（Reduce Motion 下瞬切 `0.001s`）。
- 遵循系统「降低透明度」（Reduce Transparency 下所有 `FogSurface` 自动降级为不透明 `Theme.card` + `Theme.hairline`）。
- VoiceOver 无障碍检查点：
  - 侧栏更新计数角标：`"\(count) 个插件可更新"`
  - 已安装插件卡片展开按钮：`"展开 \(name) 配置与详情"` / `"收起 \(name) 配置与详情"`
  - 纯图标目录按钮：`"打开用户插件目录"`
  - 权限胶囊：朗读中文名与简短影响范围
  - 空参数示例胶囊：`"尝试示例查询：\(example)"`

### 5.2 Stitch 关键视觉参考稿清单

本规范配套 2 张高保真桌面视觉参考稿（生成于同一 DontsTool Stitch 项目 `834021413935229558`），导出于 `docs/design/fog-stack/` 并同步登记于 [docs/design/fog-stack/README.md](../../design/fog-stack/README.md)：

| 序号 | 文件 | 主题 | 核心验收对照点 | Stitch Screen |
| --- | --- | --- | --- | --- |
| 06 | [06-plugins-settings-light.png](../../design/fog-stack/06-plugins-settings-light.png) | Light `#E9EBEC` | 设置页「工具与插件」3 段 Fog 分段、侧栏更新角标、概览卡 `更新全部` Ink 主按钮、已安装搜索条、OCR 卡片展开态（`select` 分段 + `boolean` 开关 + 权限胶囊 + mono 元信息 + 底部操作栏）与折叠态卡片（零系统蓝） | [Screen 06](https://stitch.google.com/projects/834021413935229558?node-id=94f407db2cfa48048301ab2dccc5a268) |
| 07 | [07-launcher-plugin-scope-dark.png](../../design/fog-stack/07-launcher-plugin-scope-dark.png) | Dark `#17181A` | 启动器插件作用域态：`// kill` 作用域胶囊、`instant // 即时结果` + `tools // 工具` 分组、Fog 低饱和有机分级 Badge（Mist / Blush / Oat / Gray）、选中行浮卡 + 单一 Ink 主动作胶囊、底部原地刷新 Toast 与底栏动态 `⌘↵ 强制结束` 次动作图例 | [Screen 07](https://stitch.google.com/projects/834021413935229558?node-id=1dcbb83e1d05499186fc229355db0ded) |

### 5.3 研发与 `@verifier` 视觉走查门禁
1. **零蓝色门禁**：扫描 `Sources/DontsTool/UI/Settings/Tabs/PluginsSettingsTabView.swift` 及相关新增视图，确认零 `#007AFF`、`#0A84FF`、`Color.blue`、`.borderedProminent` 或未覆盖系统蓝的 `.checkbox` / `Toggle`。
2. **双主题完整走查**：Light（`#E9EBEC`）与 Dark（`#17181A`）均需核查已安装展开表单、市场筛选态、权限确认 Sheet、启动器作用域空参数/加载/错误态与连续刷新不跳顶。
3. **单行不截断验收**：在 `680pt` 启动器宽度下测试 `kill :3000`、`chrome `、`ocr `、`ai code `、`idea `、`tf ` 与 `file `，核查行内主动作、Badge、副标题与底栏动态键位图例无重叠裁切。
