# DontsTool × Fog Stack 插件生态全面重构需求规范（PM Spec）

> **文档状态**：已对齐 Fog Stack v0.6.0 主仓设计系统与双仓协议契约，供 `@plugin-designer`（视觉与交互设计）、双仓研发实现与 `@verifier` 独立验收对照执行  
> **覆盖范围**：
> 1. 宿主仓 `/Users/donts/Desktop/DontsTool`（微内核插件运行时、启动器面板插件呈现与交互、设置页「工具与插件」管理与市场）
> 2. 官方插件仓 `/Users/donts/Desktop/DontsTool-Plugins`（`DontsToolPluginSDK`、7 个正式官方插件 + 1 个脚本示例插件、`catalog.json` 与打包脚本）  
> **兼容性红线**：严格保持 `schemaVersion: 1` 向后兼容——所有新增的清单、目录与协议字段均为可选字段，现有已发布 `v1.2.1` 插件零改动即可在新宿主中正常运行；升级后的官方插件在旧宿主上同样平稳降级。

---

## 1. 背景与重构目标

DontsTool 在 `v0.6.0` 已完成主应用的 Fog Stack 视觉与交互重构（冷雾灰画布 `#E9EBEC / #17181A`、磨砂白边叠卡、纯墨水单焦点、全局去蓝、`A · fog-pinned-list` 启动器骨架、`10 → 7` 设置重组），并已在双仓建立了稳固的 NDJSON JSON-RPC 2.0 Sidecar 运行时与两步安全安装器（`inspectPackage` → 权限确认 → 原子替换热重载）。

但经过对宿主插件体系与官方插件仓全部 8 个插件的逐行代码盘点，发现当前插件生态存在 **6 类结构性短板**，使外部插件与 Fog Stack 原生体验产生明显断层：

1. **连续操作体验断裂（Scroll 跳顶 + 刷新边界不清）**：虽然 `kill-process` 与 `chrome` 已在 `execute` 中返回 `refresh: true`，但启动器 `LauncherPanelView` 存在 `onChange(of: model.items.map(\.id))` 强制滚回顶部的逻辑——连续杀第 8 个进程或关第 10 个标签页后，焦点留在原地但视口瞬间跳回顶部，焦点滚出可见区；同时 `ActionPaletteView` 将所有 `keepPanelOpen`（含 `prefill` 与静态提示）误标为 `↻` 原地刷新。
2. **偏好设置（`preferences`）协议与宿主 UI 彻底脱节**：`com.donts.ocr` 已声明 3 个偏好项（`defaultEngine` / `defaultMode` / `autoCopy`）、`com.donts.quick-ai` 已声明 `defaultSystemPrompt`，宿主 `PluginSettingsStore` 与 `PluginHostContext` 也支持普通项与钥匙串 `secret` 读取，但 **`PluginsSettingsTabView` 完全没有配置项编辑界面**（甚至未注入 `SecretStoring`）；且 `OCR` 的 `defaultEngine` 未真正决定默认条目排序。
3. **设置页「工具与插件」长表单堆叠、缺乏现代插件商店心智**：内置工具、已安装插件、添加源与插件源目录全部纵向平铺在超长单页内，缺少「已安装 / 插件市场 / 内置工具」分段、缺少搜索与状态筛选、缺少一键「更新全部」、缺少插件图标/分类/关键词预览与权限只读审查；文案与 `docs/plugins.md` 仍停留在「6 个官方插件」（实际已有 7 个）。
4. **启动器内插件视觉与交互断层**：
   - `LauncherPanelView` 硬编码 `ProviderID.file.rawValue`（`"file"`）判断空参数提示，而拆出后的 `com.donts.file-search` 的 `providerID` 是 `"plugin.com.donts.file-search"`，导致输入 `file ` 显示误导性的「没有找到匹配结果」；
   - `SidecarProvider` 命中 `globalAliases` 时写死 `score: 1800`，低于 `SearchCoordinator` v0.6.0 的精确上浮阈值（`>= 2500`），精确输入 `kill`/`ocr`/`ai`/`chrome` 无法像内置工具一样精准置顶；
   - `PluginTintParser` 仅解析 10 个旧色名，尚未识别 Fog Stack 有机色名（`sage`/`oat`/`milkTea`/`blush`/`mist`）；
   - 插件慢速加载无占位态、插件超时/崩溃返回空列表时落入「没有找到匹配结果」、选中行未透出插件的 `⌘↵` 次动作提示。
5. **官方 7 插件视觉与交互参差不齐**：`ocr` 与 `quick-ai` 存在 5–6 种彩虹色 Badge 违背 Fog Stack 克制美学；`ocr` 未配置文案仍指向已被合并的旧菜单「设置 → 模型服务」；`terminal-finder` 的 `globalAliases` 含拼写错词 `"otty"` 且混入 `"finder"/"ghostty"/"warp"` 等通用应用名干扰全局搜索，且双向跳转的 `⌘↵` 语义不对称；`chrome` 与 `terminal-finder`、`idea-projects` 均存在声明了却从未通过宿主 effect 调用的冗余权限；`idea-projects` 副标题显示未缩写的 `/Users/...` 长路径且主动作未为首页入口记录 Frecency。
6. **新能力未充分释放**：主仓 `v0.6.0` 已在 `SidecarProvider` 支持 `group: "instant"`（`instant // 即时结果`），但 7 个官方插件均未使用；示例插件 `com.example.hello-sidecar` 缺少 `preferences` 实装演示，与 `docs/plugins.md` 示例脱节。

---

## 2. 业界标杆调研与借鉴策略（Raycast Extensions / uTools）

结合 Raycast Extensions Store 与 uTools 插件市场的成熟桌面交互范式，梳理 6 项直接落地的架构与体验标准：

| 维度 | Raycast Extensions / uTools 成熟做法 | DontsTool 现存差距 | 本次重构落地策略 |
| --- | --- | --- | --- |
| **1. 插件发现与市场信息架构** | • **Raycast Store**：清晰区分 `Installed` 与 `Store`，支持即时关键词搜索、分类筛选、一键安装无需重启，卡片前置展示图标、关键词、简介与兼容状态。<br>• **uTools 插件市场**：扁平标签筛选 + 安装态即时反馈 + 一键批量装/更。 | 「工具与插件」将内置开关、已安装、添加源与目录全部堆叠在一页，无搜索/筛选、无分类/关键词预览、无一键「更新全部」。 | 在「工具与插件」顶部建立 **3 段 Fog 分段**（`已安装插件` / `插件市场` / `内置工具`）；市场支持搜索 + 状态/分类胶囊筛选；支持「安装全部推荐（7）」与「更新全部（N）」；扩展 `catalog.json` 可选字段透出关键词、分类与图标。 |
| **2. 声明式配置项（Preferences）** | • **Raycast**：在清单中声明 `textfield` / `password` / `checkbox` / `dropdown` 偏好项（含 `description` 与 `required`），自动生成原生设置表单；缺失必填项时显式提示 `Configure Extension`。<br>• **uTools**：改完即时持久化生效，无需冗余保存弹窗。 | `PluginPreferenceSpec` 仅有 `string`/`secret`，无 `boolean`/`select`/`description`/`placeholder`；宿主设置页完全没有渲染任何配置项编辑器。 | 向后兼容扩展 `PluginPreferenceSpec`（新增 `boolean` / `select` + `options` / `description` / `placeholder`）；在「已安装插件」卡片内提供展开式即时配置面板（普通项写 `PluginSettingsStore`，`secret` 写登录钥匙串），缺失必填项显示 Oat `待配置` 徽章。 |
| **3. 最小权限与安全透明** | • 安装前逐项清晰呈现敏感权限与校验状态；安装后可随时在插件详情中回看已授予权限；系统级权限（macOS 自动化/完全磁盘访问）失败时提供明确路径引导。 | 安装前弹窗完善，但安装后无法在列表回看权限；多个官方插件存在未使用的过宽权限声明；系统权限被拒时引导不够直接。 | 已安装卡片展开区新增只读「已授予权限」胶囊列表；清理 `chrome`/`idea-projects`/`terminal-finder` 全部冗余权限；完善 macOS「自动化」与 Spotlight 权限失败的可读指引文案。 |
| **4. 关键词作用域与空参数引导** | • **Raycast / uTools**：进入关键词作用域（如 `file `）且未输参数时，给出清晰的引导占位与示例，而非冷冰冰的「无结果」；精确输入命令词时优先置顶。 | `LauncherPanelView` 硬编码 `ProviderID.file`，导致 `file ` 外部插件显示「没有找到匹配结果」；全局别名命中分 `1800 < 2500` 无法精确上浮。 | 清单新增可选 `emptyQueryHint` 声明式空参数引导；`SidecarProvider` 全局别名分级计分（精确 `2600` / 前缀 `1800` / 模糊 `1350`）对齐 `ToolKind`；慢速查询空列表时展示轻加载态，异常/超时直接呈现在错误空态卡。 |
| **5. 连续操作（Keep-Open）与肌肉记忆** | • **Raycast**：批处理管理动作（杀进程、关标签）执行后保持面板、原地刷新且**视口与焦点稳定不跳顶**；`↵` 主动作、`⌘↵` 次动作、`⌘⇧C` 复制路径/URL、`⌘K` 全动作抽屉统一且在界面有克制提示。 | 列表变更触发 `proxy.scrollTo(firstSection)` 导致批处理时视口跳顶；`ResultRowView` 未对外部插件显示次动作提示；`ActionPaletteView` 不识别 `.copyPath` 后缀的 `⌘⇧C` 键帽且误标 `prefill` 为 `↻`。 | 修复滚动锚定逻辑（仅焦点重置或越界时滚动，原地刷新严格跟随当前 `focusTarget`）；引入显式 `refreshSearch` effect 与 `refreshesResults` 标志；统一 `⌘↵` 与 `⌘⇧C`（含 `copyPath` / `copyURL`）肌肉记忆与键帽呈现。 |
| **6. 原生一体视觉（Native Feel）** | • **Raycast**：即便插件由外部进程运行，其列表、徽章、图标底托与空态必须 100% 遵循宿主设计语言，绝不出现五颜六色的失控风格。 | `ocr`、`quick-ai` 使用 5–6 种高饱和色名造成视觉杂乱；`PluginTintParser` 不支持 Fog Stack 有机色名。 | `PluginTintParser` 原生支持 Fog 5 有机色名并向后兼容旧 10 色名；制定 7 个官方插件统一的 Fog Stack 文案、Icon、Badge 与 `group: "instant"` 规范。 |

---

## 3. 宿主侧全面重构需求（`/Users/donts/Desktop/DontsTool`）

### 3.1 协议、清单与目录契约扩展（严格保持 `schemaVersion: 1` 向后兼容）

所有以下变更均为**增量可选字段或解析宽容扩展**，旧插件 JSON 与旧 `catalog.json` 100% 无需修改即可解码运行。

#### 1. `PluginManifest.swift` 扩展
1. **`PluginTintParser.parse(_:)` 支持 Fog Stack 有机色名**：
   - 保留全部 10 个既有值（`blue`/`sky`/`teal`/`green`/`amber`/`orange`/`red`/`purple`/`indigo`/`gray`）；
   - 新增 Fog Stack 语义别名解析（不区分大小写，兼容连字符与下划线）：
     - `"sage"` → `.sage`（`.green`）
     - `"oat"` → `.oat`（`.amber`）
     - `"milktea"` / `"milk-tea"` / `"milk_tea"` → `.milkTea`（`.orange`）
     - `"blush"` → `.blush`（`.red`）
     - `"mist"` → `.mist`（`.sky`）
   - 未知值继续安全回退为 `.gray`。
2. **`PluginPreferenceSpec` 升级结构化配置项**（新增均为可选字段）：
   ```json
   {
     "key": "defaultEngine",
     "type": "select",
     "title": "默认识别引擎",
     "description": "输入 ocr 后优先排在首位的识别方式",
     "placeholder": null,
     "required": false,
     "defaultValue": "ai",
     "options": [
       { "value": "ai", "label": "AI 视觉（推荐）" },
       { "value": "local", "label": "Apple Vision 离线" }
     ]
   }
   ```
   - 新增可选字段：`description: String?`、`placeholder: String?`、`options: [PluginPreferenceOption]?`（含 `value: String`、`label: String`）。
   - `type` 支持值：
     - `"string"`（默认，单行文本输入；若 `key` 或 `type` 需长文本可支持可选 `multiline: Bool?`）
     - `"secret"`（钥匙串加密存储 `plugin.<id>.<key>`，需 `secrets` 权限）
     - `"boolean"`（Fog Toggle 开关，序列化为 `"true"` / `"false"` 字符串传入 `params.preferences`）
     - `"select"`（下拉选择器或 2–3 项时的 Fog 分段控件，当 `options` 非空时生效；无 `options` 时自动退化为 `"string"` 保证容错）
3. **`PluginManifest` 新增可选 `emptyQueryHint`（空参数作用域引导）与 `category`**：
   - `emptyQueryHint: PluginEmptyQueryHintSpec?`：
     - `title: String`（如 `"输入文件名开始搜索"`）
     - `subtitle: String?`（如 `"在主目录内通过 Spotlight 检索本地文件"`）
     - `example: String?`（如 `"file 报告"`）
   - `category: String?`：可选分类标识，建议枚举值 `"ai"` / `"developer"` / `"system"` / `"productivity"` / `"example"`，用于设置页分类展示与筛选（缺省归类为 `"other"`）。
4. **`PluginPermission` 描述补全**：
   - 保留全部 11 个枚举值不变，新增 `summary: String` 或 `isSensitive: Bool` 辅助属性供权限审查卡片分层展示（如 `secrets`、`openTerminal`、`openFile`、`openAI` 等标明具体影响范围，而不改变 JSON rawValue）。

#### 2. `PluginProtocol.swift` 与 `PluginHostContext.swift` 扩展
1. **显式刷新语义（`refreshSearch` effect + `refreshesResults` 标志）**：
   - 保持既有 `PluginExecuteResultDTO.refresh: Bool?` 与 `PluginActionEffectDTO.refresh: Bool?`（均受 `refresh` 权限校验）完全有效；
   - 在 `PluginHostContext.executeEffect` 中新增支持 `effect.kind == "refreshSearch"`（同 `"refresh"` 别名）：校验 `refresh` 权限后触发 `refreshSearch()`，语义等价于 `effect: none` + `refresh: true`，便于纯声明式动作使用；
   - 在 `PluginActionDTO` 新增可选字段 `refreshesResults: Bool?`（或在 `SidecarProvider` 中映射 `ItemAction.refreshesResults`）：
     - 当 `dto.refreshesResults == true`、或 `dto.effect?.refresh == true`、或 `dto.effect?.kind == "refreshSearch"`、或（`presentation == "keepPanelOpen"` 且 `callback == true` 且声明了 `refresh` 权限）时，`ItemAction.refreshesResults = true`；
     - 宿主 `ActionPaletteView` 仅当 `action.refreshesResults == true` 时展示 `↻` 微标（彻底消除 `prefill` 回填动作与静态 `hint` 误标 `↻` 的问题）。
2. **`PluginActionDTO.fileAction` 扩展（可选）**：
   - 现有支持 `"reveal"` / `"copyPath"`；建议保持向后兼容的同时，宿主允许 `⌘⇧C` 同时命中 `action.fileAction == .copyPath`、或 `action.id.hasSuffix(".copyPath")`、或 `action.id.hasSuffix(".copyURL")`（且在 `ActionPaletteView` 与 `PanelFooterView` 同步展示 `⌘⇧C` 键帽），让 Chrome 标签页/书签、IDEA 项目、终端目录都能通过 `⌘⇧C` 一键复制路径或网址！
3. **移除硬编码，打通宿主 `keepPanelOpen` 原地刷新闭环**：
   - 检查 `LauncherPanelController.swift` L493-506：
     - 内置动作（`app.togglePin`、`notes.pin`、`notes.trash`）改为在创建 `ItemAction` 时显式声明 `refreshesResults: true`，取代 `LauncherPanelController` 中的硬编码 `action.id == ...`；
     - 对于外部插件动作：
       - 若插件已在 `execute` 或 `effect` 中返回 `refresh: true`（或 `effect.kind == "refreshSearch"`），由 `PluginHostContext.apply` 负责调用 `host.refreshSearch()`（去重，**不重复刷新两次**）；
       - 若外部插件声明了 `refresh` 权限、动作 `presentation == .keepPanelOpen` 且 `refreshesResults == true` 但返回体未显式带 `refresh: true` 且未报错，宿主亦可在 `keepPanelOpen` 完成后兜底刷新一次（若已在 `apply` 中刷过则跳过）。
     - `prefill` 动作会直接改写输入框并触发一次 `refreshSearch()`，绝不额外重复刷新。
4. **`PluginHostContext` 权限与错误提示透出**：
   - 当 `SidecarProvider` 在 `execute` 期间收到 `result.error` 且 `presentation == .keepPanelOpen` 时，优先通过 `toast` 展示清晰错误并保留面板；
   - `PluginManifest` 配置项缺失必填项（`required == true` 且当前值为空）时，提供只读辅助属性 `hasMissingRequiredPreferences` 供设置页与启动器提示。

#### 3. `PluginCatalog.swift` 市场元数据扩展（全部可选）
在 `PluginCatalogEntry` 中新增可选字段（兼容旧版 `catalog.json`）：
- `category: String?`（分类标识，如 `ai` / `developer` / `system` / `productivity` / `example`）
- `keywords: [String]?`（触发关键词列表，用于在市场卡片提前展示 `kill` / `ocr` 等标尺胶囊）
- `symbol: String?`（SF Symbol 名称，用于市场卡片左侧 Fog 有机色块图标）
- `tint: String?`（Fog 有机色名或兼容色名，如 `mist` / `sage` / `oat` / `blush`）
- `permissions: [String]?`（供用户在安装前预览权限数量/概况；最终安装审批仍**强制以压缩包内已校验 SHA-256 的 `manifest.json` 为唯一信任源**）

---

### 3.2 `SidecarProvider`、`SearchCoordinator` 与启动器行为修复

1. **修复 `SidecarProvider` 全局别名匹配分值（对齐 `v0.6.0` 精确上浮）**：
   - 现状问题：`SidecarProvider.swift` L78 命中 `globalAliases` 时一律返回 `score: 1800`，永远低于 `SearchCoordinator` L275 的 `>= 2500` 精确上浮门槛。
   - 改造规则（与 `ToolDefinition.matchScore` / `NotesProvider` 完全一致）：
     - 候选池 = `keywords` + `globalAliases`（归一化小写）。
     - **精确相等**（`candidate == query`）：返回 **`2600`**（触发精确上浮，用户打 `kill`、`ocr`、`chrome`、`idea` 不敲空格即可置顶）；
     - **前缀匹配**（`candidate.hasPrefix(query)`）：返回 **`1800`**；
     - **模糊匹配**（`FuzzyMatcher.score` 命中）：返回 **`1350`**。
   - 同时保留 `UsageStore.boost` 叠加（`SearchCoordinator` L180 已对 `.tool` 组生效），让高频插件越用越靠前。
2. **修复 `LauncherPanelView` 列表刷新强制滚回顶部的重大 Bug**：
   - 现状问题：`LauncherPanelView.swift` L202-205 在 `onChange(of: model.items.map(\.id))` 时无条件执行 `proxy.scrollTo("section-\(first.group.rawValue)", anchor: .top)`。
   - 改造要求：
     - **当 `focusTarget` 处于 `.list(index)` 且 `index > 0`**（典型场景：原地刷新列表，如连续杀掉第 6 个进程、关闭第 8 个 Chrome 标签页）时，**禁止滚回顶部**，而是调用 `proxy.scrollTo(currentSelectedItemID)`（不指定 `.top`，仅在不可见时轻柔滚入视口），保证焦点行稳稳留在视野中；
     - 仅当触发了**新查询导致的焦点重置**（`index == 0` 或 `focusTarget == .pinned(...)`）时，才将列表滚动至首分组顶部。
3. **修复 `LauncherPanelView` 空参数作用域提示硬编码**：
   - 删除 L245-249 对 `ProviderID.file.rawValue` 的硬编码；
   - 在 `ToolProvider` 协议新增可选默认实现 `var emptyQueryHint: EmptyQueryHint? { nil }`（`SidecarProvider` 从 `manifest.emptyQueryHint` 读取；对未声明的新旧 `file-search` 也可保底回退）；
   - 当处于关键词作用域且参数为空（`model.isInEmptyArgumentKeywordScope` 或 `queryText.trimming == keyword`）且 `items.isEmpty && !status.isSearching` 时，空态卡片展示该插件的 `emptyQueryHint.title`、`subtitle` 与可点击试用示例胶囊（如 `file 报告`），标尺感与 Fog Stack 完全统一。
4. **完善慢速插件加载态与插件超时/错误空态**：
   - **慢速加载态**：当 `model.status.isSearching`（如 `.searchingPlugin("文件搜索")`）且 `model.items.isEmpty` 时，不再显示空白塌陷列表，而是在列表区呈现 1 行克制的 Fog 骨架加载态（小脉动圆点 + `正在查询 文件搜索…`，维持 `minHeight: 84pt` 减少高度闪跳）；若已有上一次结果或快速阶段结果，则仅在底栏显示 `searching · 正在运行 <名称>…`。
   - **错误/超时空态**：当 `model.items.isEmpty` 且 `model.status` 为 `.message(let notice)` 时（如插件响应超时、进程异常退出、crashLoop、权限被拒），空态卡片切换为 **Blush / Oat 有机嵌块 + `exclamationmark.triangle` 图标**，主标题显示状态归因（如「插件响应超时」或「无法获取结果」），副标题完整呈现 `notice` 原文，并在可用时提供「打开设置」或「重试」快捷提示，不再错误显示「没有找到匹配结果」。
5. **扩展 `ResultRowView` 次动作提示与 `⌘⇧C` 统一**：
   - 选中行时：若条目存在 `secondaryAction` 且非 `fileAction(.reveal)`，在行尾（或紧贴主动作胶囊左侧，宽度充足时）或底栏动态展示次动作提示（如 `强制结束 ⌘↵`、`关闭标签页 ⌘↵`、`复制网址 ⌘↵`、`预填 ⌘↵`），让插件高频次动作可被一眼发现（具体视觉收放节奏由 `@plugin-designer` 裁定，确保单行 680pt 不拥挤截断标题）；
   - `ActionPaletteView`（`⌘K` 抽屉）的 `nativeShortcut` 规则同步兼容 `.copyPath` / `.copyURL` 后缀显示 `⌘⇧C` 键帽，且仅当 `action.refreshesResults == true` 时显示 `↻` 标尺。
6. **修复 `LauncherPanelController` `⌘⇧C` 支持 `copyURL`**：
   - `copyFilePath(for:)` 升级为通用 `copyPrimaryTarget(for:)`：依次匹配 `item.fileAction(.copyPath)` → `id == "app.copyPath"` → `id.hasSuffix(".copyPath")` → `id.hasSuffix(".copyURL")`，并保持所有既有文件/应用/项目路径复制行为 100% 不变。

---

### 3.3 设置页「工具与插件」全面重构需求

将现有纵向堆叠超过 2000pt 的 `ToolsAndPluginsTabView`（`Sources/DontsTool/UI/Settings/Tabs/PluginsSettingsTabView.swift` + `ToolsSettingsTabView.swift`）重构为与「网址与搜索」同源的 **Fog Stack 分段式管理与市场界面**，并将 `secrets: SecretStoring` 与 `onTryQuery: (String) -> Void` 注入至插件页。

#### 1. 顶层结构：3 段 Fog 分段切换
位于「工具与插件」标题行正下方，使用既有的 `FogSegmentedControl`：
1. **`已安装插件`（默认选中；若有可更新插件，分段内显示极简计数微标如 `已安装插件 · 2`）**
2. **`插件市场`（展示官方插件源与自定义插件源的发现、安装与源管理）**
3. **`内置工具`（微内核 7 项内置工具启停开关）**

同时在设置窗口左侧栏 `工具与插件` 导航项上：当已拉取的目录检测到**可更新插件数 > 0** 时，在右侧展示与 `同步与备份` 冲突角标同款的克制 Oat/Ink 计数微标（`N`），打开「工具与插件」即可一目了然。

#### 2. 分段一：`已安装插件`（Installed Plugins）
- **顶部概览与快捷动作条（磨砂单卡）**：
  - 左侧状态摘要（小写 SF Mono + 中文）：如 `已加载 7 个 · 2 个可更新`（若存在加载失败则附 Blush 错误计数 `1 个异常`；若存在缺少必填配置项的插件则附 Oat 提示 `1 个待配置`）。
  - 右侧动作按钮组：
    - 若存在可更新插件：**纯墨水主按钮 `更新全部（N）`**（走批量下载校验 → `BatchPluginInstallConfirmationSheet` 统一审批安装）；
    - 次级描边按钮：`检查更新`、`重新加载`、`打开目录`（`folder` 图标按钮或紧凑胶囊）。
- **轻量搜索框**：支持按插件名称、ID、触发关键词即时过滤已安装列表（插件数 `>= 4` 时尤为实用）。
- **已安装插件卡片（支持单卡展开详情，不跳转新窗口）**：
  - **收起态（默认一行清晰信息）**：
    - 左侧：`32×32pt` Fog 有机色块图标（优先读插件 `iconPath`，否则读 `homeEntry.symbol` + `tint` 对应的 `OrganicSwatch`，兜底 `puzzlepiece.extension`）；
    - 中间：插件名（`13pt` Medium）+ 等宽版本号 `v1.2.1` + 来源胶囊（`官方` / `本地开发` / `owner/repo`）+ 状态微标（`可更新 v1.3.0` Oat / `待配置` Oat / `加载失败` Blush）；下方展示触发关键词胶囊（最多显示 4 个，超出 `+N`）+ 单行简介；
    - 右侧：有更新时显示 `更新` 按钮 + 展开/配置按钮（带齿轮或微标，若插件声明了 `preferences` 则突出显示 `配置`）+ `FogToggleStyle` 启停开关（加载失败时替换为错误徽章）。
  - **展开态（点击卡片或「配置 / 详情」平滑展开）**：
    1. **偏好设置表单（当 `manifest.preferences` 非空时优先呈现）**：
       - 按 `type` 自动渲染：
         - `string`：Fog 样式 `SettingsTextField`（带 `placeholder`、`description` 副标题与「恢复默认」轻按钮，输入防抖或失焦即时写入 `PluginSettingsStore`）；
         - `secret`：带遮罩的 `SecureField` + 「已存入钥匙串」Sage 状态点 + 清除按钮（直接读写 `PluginSettingsStore.setSecret(..., using: secrets)`，严禁写入 UserDefaults 或日志）；
         - `boolean`：`FogToggleStyle` 开关；
         - `select`：`options` 2–3 项时渲染为 `FogSegmentedControl`（如 OCR 的 `AI 视觉 / 离线 Vision`、`纯文本 / Markdown / 翻译`），4 项及以上渲染为系统 Menu Picker；
       - 必填项（`required == true`）为空时给出克制 Oat 提示；修改后实时生效（无需重启，Sidecar 下次请求直接带入最新 `preferences`）。
    2. **权限与运行信息（只读审查区）**：
       - 以紧凑 Fog 胶囊展示插件申请的全部宿主权限（显示中文名 + hover 展示 rawValue），零权限显示 `无敏感宿主权限`；
       - 一行小写 mono 运行元信息：`id: com.donts.ocr · mode: daemon · timeout: 1500ms · min_host: v0.5.0`。
    3. **快捷操作底栏**：
       - `在启动器中试用`（调用 `onTryQuery("\(firstKeyword) ")`，关闭/切回启动器并自动填入关键词，极佳上手闭环！）；
       - `在访达中显示目录`（便于本地插件开发者调试）；
       - `卸载`（仅 `origin == .user`，触发卸载确认弹窗，强调「已保存的配置与钥匙串设置保留 / 可选择保留」）。
  - **加载失败态卡片**：
    - 明确展示失败原因（如宿主版本过低、manifest JSON 格式错、可执行文件缺失），并保留 `打开目录` 与 `卸载`（用户插件）按钮，避免坏插件卡死无法清理。
- **零插件空态（Fog 物理叠卡 / 有机嵌块引导）**：
  - 展示 Sage/Mist 有机嵌块 + 简明说明 + **Ink 主按钮「前往插件市场一键安装官方套件」**（点击直接切换至「插件市场」分段）。

#### 3. 分段二：`插件市场`（Plugin Store & Sources）
- **顶部搜索与筛选栏**：
  - 搜索框（按名称、简介、ID、关键词即时过滤所有已拉取源中的插件）；
  - 筛选胶囊条：`全部` / `官方推荐` / `未安装` / `可更新`（以及按 `category` 可选筛选，仅在当前源存在多分类时显示）。
- **官方推荐套件横幅卡（仅当官方源存在未安装或可更新的 `official == true` 插件时显示）**：
  - 采用 Fog Stack 磨砂卡 + 左侧 Sage 有机图标块；
  - 明确列出待装/待更数量（全部 **7 个**官方推荐插件），右侧提供 **纯墨水主按钮 `一键安装全部推荐（N）`**（全部已装且最新时自动收起横幅，减少干扰）。
- **插件目录列表（按源分组，官方源置顶）**：
  - 每条市场插件卡片展示：
    - `32×32pt` Fog 有机色块图标（读取 `entry.symbol` + `entry.tint`，旧目录兜底默认图标）；
    - 插件名 + `vX.Y.Z` + `官方推荐`（Sage 胶囊，仅 `official == true`）+ 分类标尺（如 `ai` / `dev` / `sys`）；
    - 简明中文描述（最多 2 行）；
    - 触发关键词胶囊（读取 `entry.keywords`）+ 最低宿主版本提示（若 `hostVersion < minHostVersion`，禁用安装按钮并展示 Blush `需 DontsTool ≥ vX.Y` 提示，不让用户点完下载才报错！）；
    - 右侧状态与操作：
      - 未安装：Ink 或描边 `安装` 按钮（下载校验中显示小进度指示 `校验中…`）；
      - 可更新：Oat `vOld → vNew` 徽章 + Ink `更新` 按钮；
      - 已安装最新：Sage `已安装` 胶囊（可选带「管理」轻链接跳回已安装分段并定位）。
- **底部「插件源管理」折叠/独立卡片**：
  - 添加自定义源输入框（`owner/repo`、GitHub URL 或 HTTPS `catalog.json`）+ `添加源` 按钮；
  - 已订阅源列表（官方源不可移除，自定义源支持 `刷新` / `移除`），展示最近拉取状态、插件数与错误信息（含一键重试）。

#### 4. 权限确认 Sheet（单插件与批量）微调
- 完整保留既有两步安全流程（HTTPS 下载 → 100MiB 上限 → SHA-256 校验 → ditto 解压防符号链接逃逸 → `manifest.json` 校验 → 跨源冲突强制二次勾选 → 原子替换热重载）；
- 修正 `PluginsSettingsTabView.swift` L790 的 `Theme.accent` 语义一致性，全面使用 Fog Stack Token（版本号变更使用 Ink/Oat，SHA-256 通过使用 Deep Sage，跨源冲突使用 Muted Ochre / Blush）；
- 在单插件确认 Sheet 中补充展示「可配置项数量（如有）」与「运行模式（长驻 daemon / 单次 oneshot）」，让用户安装前信息完全透明。

---

## 4. 官方插件仓全面盘点与改造规范（`/Users/donts/Desktop/DontsTool-Plugins`）

### 4.1 8 个插件全景改造对比矩阵

> **Fog Stack Tint 统一语义表（全生态严格遵循）**：
> - `mist`（兼容 `blue`/`sky`/`indigo`）：网络、浏览器、AI 在线模型、检索、开发项目
> - `sage`（兼容 `green`/`teal`）：离线就绪、活跃上下文命中（如「当前标签」「当前访达」「当前终端」）、双向跳转
> - `oat`（兼容 `amber`）：书签、中负荷警告、未配置提示、示例模板
> - `milkTea`（兼容 `orange`）：归档/次级暖色标注（极克制使用）
> - `blush`（兼容 `red`/`purple`）：高危破坏操作（结束进程）、高 CPU/内存告警、错误警示
> - `gray`：通用次级标尺、历史记录、命令预设词胶囊（`code`/`fix`/`polish`/`cmd`/`sum`/`img`）

| 插件 ID | 名称 | 分类 `category` | 触发关键词 `keywords` | Home Score（旧→新） | `group: "instant"` 启用策略 | 主/次动作（`↵` / `⌘↵` / `⌘⇧C`） | 连续原地刷新 | 权限变化（最小化） | `preferences` 规划 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `com.donts.quick-ai` | AI 快问 | `ai` | `ai`, `ask`, `问` | `860` → **`940`** | **启用**：有具体提问或预设+内容时，主结果用 `instant`，快捷预设用 `tool`；空参全用 `tool` | `↵` 立即发送 / 开窗<br>`⌘↵` 预填暂不发送 / 附截图<br>`⌘K` 附截图发送 | 否（开窗 / `prefill` 不标 `↻`） | `openAI`, `prefill`（不变） | 保留 `defaultSystemPrompt`（补说明/占位）+ 新增 `autoSendByDefault` (`boolean`) |
| `com.donts.ocr` | OCR 识图 | `ai` | `ocr`, `识图` | `855` → **`935`** | **启用**：输入图片路径（`/` 或 `~/`）时用 `instant`；常规菜单用 `tool` | `↵` 按 `defaultEngine` 首位动作<br>`⌘↵` 切工作台 / 还原 Markdown<br>`⌘K` 全模式 | 否（开窗 / 复制即走） | `openAI`, `prefill`（不变） | 升级现有 3 项为结构化：`defaultEngine`(`select`)、`defaultMode`(`select`)、`autoCopy`(`boolean`)；**修复 `defaultEngine` 影响首位排序** |
| `com.donts.chrome` | Google Chrome | `productivity` | `chrome`, `ch`, `tab`, `tabs`, `标签页`, `bm`, `书签` | `900` → **`930`** | 否（多条目列表保持 `tool`） | 标签：`↵` 切换 / `⌘↵` 关闭(`↻`) / `⌘⇧C` 复制网址<br>书签历史：`↵` 打开 / `⌘↵` 复制网址 / `⌘⇧C` 复制网址 / `⌘K` 无痕 & Markdown | **是**：关闭标签页（`keepPanelOpen` + `refresh: true` + `refreshesResults: true`） | **移除未使用 `openURL`**；保留 `clipboard.write`, `prefill`, `toast`, `refresh` | 暂不强加（保持零配置开箱即用） |
| `com.donts.file-search` | 文件搜索 | `system` | `file` | `895` → **`925`** | 否（固定返回 `group: "file"`） | `↵` 打开<br>`⌘↵` 访达定位（`reveal`）<br>`⌘⇧C` 复制路径（`copyPath`）<br>`⌘K` 终端打开 | 否 | `openFile`, `revealInFinder`, `clipboard.write`, `openTerminal`, `prefill`, `toast`（不变） | **新增** `searchScope`（`string`，默认 `~`，逗号分隔目录）+ **新增 `emptyQueryHint`** |
| `com.donts.terminal-finder` | 终端与访达 | `developer` | `tf`, `ft`, `term`, `终端` | `896` → **`920`** | **启用**：输入路径参数（`tf ~/Desktop`）或前台精准命中 Finder/终端的上下文主项用 `instant`；其余用 `tool` | **统一对称**：<br>`↵` 立即双向跳转<br>`⌘↵` 复制当前路径<br>`⌘⇧C` 复制当前路径<br>`⌘K` 切换其他终端 | 否 | **精简 4 个未使用权限**（移 `openFile`/`revealInFinder`/`openTerminal`/`openApplication`）；保留 `clipboard.write`, `prefill`, `toast` | 复用宿主 `preferredTerminalBundleID`（无需重复配置） |
| `com.donts.kill-process` | 结束进程 | `system` | `kill`, `kp`, `进程` | `899` → **`915`** | **启用**：`:端口` 精准查询或精确 PID 命中时用 `instant`；普通列表与模糊筛选用 `tool` | `↵` 优雅结束 SIGTERM (`↻`)<br>`⌘↵` 强制结束 SIGKILL (`↻`)<br>`⌘K` 结束全部同名(`↻`) / 复制 PID / 复制命令 / 访达显示 | **是**：全部 4 个结束动作（`keepPanelOpen` + `refresh: true` + `refreshesResults: true`） | `clipboard.write`, `revealInFinder`, `prefill`, `toast`, `refresh`（不变） | 暂不强加（零配置开箱即用） |
| `com.donts.idea-projects` | IDEA 项目 | `developer` | `idea` | `898` → **`910`** | 否（项目列表保持 `tool`） | `↵` 用 IDEA 打开<br>`⌘↵` 访达显示<br>`⌘⇧C` 复制路径<br>`⌘K` 终端打开 | 否 | **移除未使用 `openApplication`**；保留 `clipboard.write`, `revealInFinder`, `openTerminal`, `prefill`, `toast` | 可选新增 `customIDEPaths`（`string`，自定义 JetBrains IDE 路径，留空自动探测） |
| `com.example.hello-sidecar` | Hello Sidecar 示例 | `example` | `hello` | `700`（不变） | **启用**：演示 `group: "instant"` | `↵` 复制问候语<br>`⌘↵` 回调刷新测试 (`↻`) | **是**：回调示例演示 `refresh: true` | 补充 `refresh` 权限，保留 `clipboard.write`, `prefill`, `toast` | **新增完整 3 种类型示例**：`greeting`(`string`)、`style`(`select`)、`uppercase`(`boolean`) |

---

### 4.2 逐插件深度审查与具体改造明细

#### 1. `com.donts.quick-ai`（AI 快问）
- **关键词与全局别名**：
  - `keywords`: `["ai", "ask", "问"]`（保持，简短好记）。
  - `globalAliases`: `["ai", "ask", "chat", "gemini", "问答", "大模型", "ai 快问"]`（补充 `"ai 快问"`）。
- **Home Entry**：
  - `title`: `"AI 快问"`，`subtitle`: `"原生流式 AI 问答、代码解释与报错排查"`（精简去括号），`symbol`: `"sparkles"`，`tint`: `"mist"`（兼容 `"blue"`），`score`: `940`。
- **`group: "instant"` 策略**：
  - 空参数（`ai `）：新建对话 + 6 个预设全部为 `"tool"`；
  - 有问题输入（`ai <问题>` 或 `ai code <片段>`）：第 1 条直接发送项返回 `group: "instant"`（置顶强调主意图），下方备选快捷预设返回 `group: "tool"`。
- **主/次动作**：
  - 自由提问：`↵` 发送给 AI（`openWindow`）、`⌘↵` 预填暂不发送（`openWindow`）、`⌘K` 附带剪贴板截图发送；
  - 若用户在偏好设置将 `autoSendByDefault` 设为 `false`，主/次动作自动对调（`↵` 预填、`⌘↵` 立即发送），贴合不同用户习惯；
  - 空参下预设项的次动作 `prefill` 明确 `refreshesResults: false`（不显示 `↻`）。
- **Badge / Tint Fog Stack 收敛**：
  - 彻底取消 6 个预设各自使用 `indigo`/`orange`/`purple`/`teal`/`green`/`blue` 的彩虹配色！
  - 新规范：已配置模型主条目 Badge 为 `模型名`（`mist`），未配置为 `未配置`（`oat`）；6 个预设条目 Badge 统一为极简小写标尺 `code` / `fix` / `polish` / `cmd` / `sum` / `img`，全部采用 **`gray`**（中性冷雾标尺），整体一眼原生感！
- **偏好设置**：
  - `defaultSystemPrompt`（`string`，`description`: `"附加在每次对话的系统提示词末尾，留空按默认行为"`，`placeholder`: `"例如：请优先使用 Swift 6 语法回答"`）；
  - `autoSendByDefault`（`boolean`，`title`: `"回车立即发送"`，`description`: `"关闭后按回车仅打开窗口并预填内容，按 ⌘↵ 立即发送"`，`defaultValue`: `"true"`）。

#### 2. `com.donts.ocr`（OCR 识图）
- **关键词与全局别名**：
  - `keywords`: `["ocr", "识图"]`，`globalAliases`: `["ocr", "识图", "文字识别", "截图识别", "图片转文字", "截屏识字"]`（保持）。
- **Home Entry**：
  - `title`: `"OCR 识图"`，`subtitle`: `"截图识字、Markdown 还原与识图翻译"`，`symbol`: `"text.viewfinder"`，`tint`: `"sage"`（或 `"mist"`，代表识图就绪），`score`: `935`。
- **修复两个真实 Bug**：
  1. **过期设置路径文案**：`OCREngine.swift` L384 将 `"「设置 → 模型服务」"` 修正为 **`"「设置 → AI 与翻译」"`**；
  2. **`defaultEngine` 配置项未生效**：当 `preferences["defaultEngine"] == "local"` 时，剪贴板列表应将「本地快速识字（剪贴板离线）」提升至首位（score `3450`），并将「框选截屏识图」的主动作优先设为离线秒识、次动作设为 AI 视觉；当为 `"ai"` 时保持 AI 视觉首位（score `3400`），离线次位（score `3300`）。
- **`group: "instant"` 策略**：
  - 输入本地图片路径（`ocr ~/Desktop/shot.png`）时，精确命中单文件识别项，返回 `group: "instant"`；常规动作菜单保持 `group: "tool"`。
- **Badge / Tint Fog Stack 收敛**：
  - 消除原 `blue`/`amber`/`green`/`purple`/`teal`/`indigo` 6 色混杂：
  - 离线 Vision 条目：`离线`（`sage`）；
  - AI 视觉主条目：已配置显示模型名（`mist`），未配置显示 `未配置`（`oat`）；
  - AI Markdown / 识图翻译 / 框选 / 工作台等次级条目：使用克制中性标尺（`md` / `tr` / `capture`，`gray`），未配置时仅在主项或副标题提示，不重复堆叠花哨彩色标签。
- **偏好设置结构化升级**：
  - `defaultEngine`：`type: "select"`，`title: "默认引擎"`，`options`: `[("ai", "AI 视觉"), ("local", "离线 Vision")]`，`defaultValue: "ai"`；
  - `defaultMode`：`type: "select"`，`title: "默认输出模式"`，`options`: `[("text", "纯文本"), ("markdown", "Markdown"), ("translate", "翻译")]`，`defaultValue: "text"`；
  - `autoCopy`：`type: "boolean"`，`title: "识别后自动复制"`，`description: "识别完成自动将结果写入剪贴板"`，`defaultValue: "true"`。

#### 3. `com.donts.chrome`（Google Chrome）
- **关键词与全局别名**：
  - `keywords`: `["chrome", "ch", "tab", "tabs", "标签页", "bm", "书签"]`（保持）；
  - `globalAliases`: 补充 `"ch"` 与 `"浏览器"`，即 `["chrome", "ch", "google chrome", "tab", "tabs", "bookmark", "bookmarks", "书签", "标签页", "浏览器历史"]`。
- **Home Entry**：
  - `title`: `"Google Chrome"`，`subtitle`: `"搜索标签页、书签与历史（tab / bm）"`（大幅精简避免单列截断），`symbol`: `"globe"`，`tint`: `"mist"`，`score`: `930`。
- **主/次动作与连续刷新**：
  - 标签页：`↵` 切换到标签页（`openWindow`）、`⌘↵` 关闭标签页（`keepPanelOpen` + `refresh: true` + `refreshesResults: true`）、`⌘⇧C` 复制网址（`chrome.copyURL`）、`⌘K` 复制 Markdown 链接；
  - 书签 & 历史：`↵` 在 Chrome 打开、`⌘↵` 复制网址、`⌘⇧C` 复制网址、`⌘K` 无痕打开 & 复制 Markdown 链接；
  - 配合宿主滚动修复，连续按 `⌘↵` 关闭多个标签页时视口稳定不跳回顶部。
- **Badge / Tint Fog Stack 收敛**：
  - 活跃标签页：`"当前"`（`sage`，替代原蓝底 `"当前标签"`，一眼区分当前焦点的 Tab）；
  - 其他标签页：`"标签页"`（`mist`）；
  - 书签：`"书签"`（`oat`）；
  - 历史：`"历史"`（`gray`）。
- **权限最小化与错误引导**：
  - **移除未使用的 `openURL` 权限**（所有打开操作均经 AppleScript callback 执行）；
  - 读取标签页被拒时，`hintItem` 副标题明确引导：`"请在「系统设置 → 隐私与安全性 → 自动化」允许 DontsTool 控制 Google Chrome（书签与历史仍可正常使用）"`。

#### 4. `com.donts.file-search`（文件搜索）
- **关键词与全局别名**：
  - `keywords`: `["file"]`，`globalAliases`: `["file", "files", "文件", "文件搜索", "搜索文件"]`（保持）。
- **Home Entry 与空参数引导**：
  - `homeEntry`: `title`: `"文件搜索"`，`subtitle`: `"按文件名在主目录内检索本地文件"`，`symbol`: `"doc.text.magnifyingglass"`，`tint`: `"mist"`，`score`: `925`。
  - **新增 `emptyQueryHint`**：
    - `title`: `"输入文件名开始搜索"`
    - `subtitle`: `"通过本机 Spotlight 检索本地文件，支持 ⌘↵ 访达定位与 ⌘⇧C 复制路径"`
    - `example`: `"file 报告"`
- **主/次动作与分组**：
  - 维持 `group: "file"`、`icon: file`、`↵` 打开、`⌘↵` 访达显示（`fileAction: "reveal"`）、`⌘⇧C` 复制路径（`fileAction: "copyPath"`）、`⌘K` 在终端中打开 —— 零瑕疵标杆。
- **偏好设置（新增实用项）**：
  - `searchScope`（`string`，`title`: `"搜索范围目录"`，`description`: `"以英文逗号分隔多个目录，留空默认搜索用户主目录 ~"`，`placeholder`: `"~/Desktop, ~/Documents, ~/Projects"`，`defaultValue`: `""`）。`FileSearchEngine` 解析后传给 `FileSearchService`（路径校验跳过不存在目录，全空回退主目录）。
- **错误引导增强**：
  - 超时或异常时给出具体引导：`"Spotlight 检索不可用，请确认系统聚焦索引已开启或按需授予完全磁盘访问权限"`。
- **文档同步**：`docs/plugins.md` 表格中运行模式由过期的 `oneshot` 修正为 `daemon`。

#### 5. `com.donts.terminal-finder`（终端与访达）
- **关键词与全局别名（修复脏词与误触）**：
  - `keywords`: `["tf", "ft", "term", "终端"]`（保持）；
  - `globalAliases`：**删除拼写错误 `"otty"`，并移除 `"finder"`、`"terminal"`、`"ghostty"`、`"warp"`、`"iterm"`、`"iterm2"`、`"访达"`、`"终端"` 等会干扰正常应用启动搜索的通用 App 名**；收敛为：`["tf", "ft", "term", "terminal finder", "终端与访达", "访达转终端", "终端转访达"]`。
- **Home Entry**：
  - `title`: `"终端与访达"`，`subtitle`: `"访达与终端双向跳转当前目录"`，`symbol`: `"terminal"`，`tint`: `"sage"`，`score`: `920`。
- **`group: "instant"` 策略**：
  - 当用户输入路径参数（如 `tf ~/Desktop`）时，返回 `group: "instant"`；
  - 当空参数 `tf ` 且成功感知前台上下文（`isFromFinder == true` 或 `frontmostTerminal != nil`）时，最匹配当前场景的第 1 条跳转动作返回 `group: "instant"`（如前台是访达时「在 Ghostty 中打开当前访达目录」置顶即时区），其余 3 条返回 `group: "tool"`。
- **修复主/次动作不对称**：
  - `makeFinderToTerminalItem` 动作顺序调整为：
    1. `↵` 在 `<首选终端>` 中打开访达目录（`openWindow`）
    2. `⌘↵` 复制当前访达路径（`id: "tf.finder.copyPath"`，同时匹配 `⌘⇧C`！）
    3. 其余已安装终端「改用 `<其他终端>` 打开」收纳于第 3 项及以后（`⌘K` 抽屉直选）
  - `makeTerminalToFinderItem` 动作同步规范 `id: "tf.terminal.copyPath"`（同步匹配 `⌘↵` 与 `⌘⇧C`），实现两边完全对称的肌肉记忆！
- **Badge / Tint 收敛**：
  - 上下文精准命中：`"当前访达"` / `"当前终端"` 用 `sage`；
  - 常规双向项：`"访达→终端"` / `"终端→访达"` 统一用 `gray`（克制标尺）；
  - 路径打开项：`"目录"` 用 `mist`。
- **权限最小化**：
  - **移除 4 个从未通过宿主 effect 调用的冗余权限**（`openFile`、`revealInFinder`、`openTerminal`、`openApplication`），仅保留真实使用的 `clipboard.write`、`prefill`、`toast`。

#### 6. `com.donts.kill-process`（结束进程）
- **关键词与全局别名**：
  - `keywords`: `["kill", "kp", "进程"]`，`globalAliases`: `["kill", "kill process", "kp", "结束进程", "杀进程", "进程"]`（保持）。
- **Home Entry**：
  - `title`: `"结束进程"`，`subtitle`: `"按进程名、PID 或 :端口 筛选并结束进程"`，`symbol`: `"xmark.octagon"`，`tint`: `"blush"`，`score`: `915`。
- **`group: "instant"` 策略**：
  - 输入 `:端口号`（如 `kill :3000`）命中监听进程，或输入纯数字精确匹配单个 PID（如 `kill 12345`）时，返回 `group: "instant"`，凸显「已精准锁定目标」；
  - 空参数列表与常规模糊筛选保持 `group: "tool"`。
- **主/次动作与连续刷新**：
  - `↵` 结束进程（SIGTERM，`keepPanelOpen` + `refresh: true` + `refreshesResults: true`）；
  - `⌘↵` 强制结束 SIGKILL（`keepPanelOpen` + `refresh: true` + `refreshesResults: true`）；
  - `⌘K` 结束全部同名 / 强制结束全部同名 / 复制 PID / 复制启动命令 / 在访达中显示；
  - 配合宿主滚动修复，连续杀多个同名/高占用进程时列表原地更新且焦点稳定不跳顶。
- **副标题与 Badge 微调**：
  - 副标题中的可执行路径使用 `PathDisplay.abbreviate` 缩写主目录 `~` 提升信息密度；
  - Badge 沿用既有极佳分级（端口 `mist` / 高占用 ≥1GB 或 ≥80% CPU `blush` / 中占用 ≥300MB 或 ≥30% CPU `oat` / 常规 `gray`）。
- **权限检查**：5 项权限（`clipboard.write`, `revealInFinder`, `prefill`, `toast`, `refresh`）全部真实使用，无冗余。

#### 7. `com.donts.idea-projects`（IDEA 项目）
- **关键词与全局别名**：
  - `keywords`: `["idea"]`，`globalAliases`: `["idea", "intellij", "jetbrains", "idea 项目"]`（保持）。
- **Home Entry**：
  - `title`: `"IDEA 项目"`，`subtitle`: `"快速打开 IntelliJ IDEA 最近项目或目录"`，`symbol`: `"folder"`，`tint`: **`"mist"`**（修正原 `"purple"` 映射到 Blush 高危色的语义错位！），`score`: `910`。
- **副标题与 Badge 重排（修复长路径截断）**：
  - 现状：`"/Users/donts/Desktop/DontsTool · IntelliJ IDEA 2025.1"`（完整路径未缩写，版本号常被裁掉）；
  - 改造：`subtitle` 改为 **`PathDisplay.abbreviate(project.url)`**（如 `"~/Desktop/DontsTool"`），应用版本放入克制 `badge`（如 `2025.1`，`tint: "gray"`），单行信息清晰度大幅提升。
- **主/次动作与 Frecency 修复**：
  - `↵` 用 IDEA 打开、`⌘↵` 在访达中显示、`⌘⇧C` 复制路径（`idea.project.copyPath`，宿主修复后在 `⌘K` 同步显示 `⌘⇧C` 键帽）、`⌘K` 在终端中打开；
  - **修复 Frecency 记录**：`idea.project.open` 执行后记录 `Self.entryCanonicalKey`（或确保首页入口能享受 Frecency 上浮，同时项目自身仍按最近打开时间排序）。
- **权限最小化**：
  - **移除未使用的 `openApplication` 权限**，仅保留 `clipboard.write`, `revealInFinder`, `openTerminal`, `prefill`, `toast`。
- **偏好设置（可选增强）**：
  - `customAppPath`（`string`，`title`: `"自定义 IDEA 路径"`，`description`: `"留空自动探测系统与 JetBrains Toolbox 中的 IntelliJ IDEA"`，`placeholder`: `"/Applications/IntelliJ IDEA.app"`，`defaultValue`: `""`）。

#### 8. `com.example.hello-sidecar`（Hello Sidecar 示例）
- **定位升级**：成为第三方开发者拷贝即用的 **Fog Stack + `schemaVersion: 1` 完整协议黄金范本**（保持 `official: false`）。
- **具体补齐**：
  - `manifest.json` 补充 `category: "example"`、`emptyQueryHint`、`refresh` 权限、以及覆盖 `string` / `select` / `boolean` 三种类型的 `preferences`（`greeting`、`style`、`uppercase`）；
  - `bin/run` 真实读取 `params["preferences"]` 格式化问候语，主结果使用 `group: "instant"`、Fog 有机 `tint: "sage"`，次动作 `hello.echo` 演示 `callback: true` + `keepPanelOpen` + `refreshesResults: true` 返回 `refresh: true` 与 `toast`；
  - 同步更新主仓 `docs/plugins.md` 与 `docs/examples/plugins/hello-sidecar/`，消除文档与代码差异。

---

### 4.3 SDK、打包脚本与发版流水线同步要求

1. **`DontsToolPluginSDK/PluginProtocol.swift`**：
   - 在 `PluginActionDTO` 同步新增可选字段 `refreshesResults: Bool? = nil`（默认 `nil`，编码时为空省略或可选解码，与宿主 `PluginProtocol.swift` 100% 同步）。
2. **`scripts/build-release.sh`**：
   - 生成 `dist/catalog.json` 与根 `catalog.json` 时，自动从各插件 `manifest.json` 提取可选字段并写入对应 `PluginCatalogEntry`：
     - `category`
     - `keywords`
     - `symbol`（取 `homeEntry.symbol`）
     - `tint`（取 `homeEntry.tint`）
     - `permissions`
   - 确保上述字段仅在非空时输出，完全兼容旧宿主解码器（Swift `JSONDecoder` 自动忽略未知字段）。
3. **`.github/workflows/release.yml`**：
   - 保持 8 个插件包构建、Universal 签名、Python Smoke Test 校验，Smoke Test 顺带校验新增可选字段格式合法。
4. **插件仓发版版本号与 `minHostVersion` 策略**：
   - 宿主仓新能力随下一版本（`v0.6.x` / `v0.7.0`）发布；
   - 插件仓本次全面优化发布 **`v1.3.0`**（所有新增字段对旧宿主 `v0.2.14` / `v0.4.0` / `v0.5.0` 均为向后兼容的可选字段，旧宿主会安全忽略未知 JSON 键并正常工作，因此 **无需强行抬高旧插件的 `minHostVersion`**，保护存量用户平滑升级！仅注意在 `tint` 策略上：为兼容尚未升级到新宿主的旧版 DontsTool，`PluginTintParser` 支持新名，但插件仓若要向下兼容旧宿主 `v0.5.0`，在 `manifest.json` / `Engine` 中仍优先传兼容色名或确认旧宿主解析行为——**决策建议**：旧宿主 `PluginTintParser` 只认旧 10 色名，未知色名会回退 `.gray`；而新宿主 `Theme.swift` 已把旧 10 色名自动映射为 Fog 5 有机色（`blue/sky/indigo → mist`、`green/teal → sage`、`amber → oat`、`orange → milkTea`、`red/purple → blush`）！因此**宿主端 `PluginTintParser` 支持新旧两套色名（便于第三方新插件直接写 `sage`/`mist`），官方 7 插件在兼容旧宿主期间可在 JSON 中使用规范对应的标准色名（`sky`→Mist、`green`→Sage、`amber`→Oat、`red`→Blush、`gray`→Gray），或在 `minHostVersion` 升级后再切有机色名**，确保新旧宿主零退化！）。

---

## 5. 验收清单与交付边界（供 `@plugin-designer`、RD 与 `@verifier` 对照）

### 5.1 实施边界
- **不破坏现有存储与迁移**：保留 `PluginSettingsStore` 既有 `UserDefaults` Key（`dontstool.plugins.disabledIDs`、`dontstool.plugins.preferences`）、钥匙串命名规范（`plugin.<id>.<key>`）与 `PluginSourceStore`（`dontstool.plugins.sources`）。
- **不削弱安全模型**：禁止向插件透传 API Key、禁止放宽路径穿越/符号链接逃逸校验、禁止跳过安装前权限确认与跨源冲突二次确认。
- **职责交接**：
  - `@plugin-designer` 基于本 Spec 输出 `docs/superpowers/specs/2026-12-18-plugins-fog-stack-design.md` 与 Stitch 关键视觉稿（`06-plugins-settings-light.png`、`07-launcher-plugin-scope-dark.png`）；
  - 宿主 RD 与插件 RD 并行按两仓规范实施并补全单测；
  - `@verifier` 对两仓单测、构建、实机运行与视觉稿进行端到端验收。

### 5.2 核心验收标准

#### A. 宿主侧验收（`/Users/donts/Desktop/DontsTool`）
- [ ] **协议与解析兼容**：`PluginTintParser` 同时解析 10 个旧色名与 5 个 Fog 有机色名；`PluginManifest` 支持可选 `emptyQueryHint`、`category` 及 `PluginPreferenceSpec` 的 `boolean`/`select`/`description`/`placeholder`/`options`；`PluginCatalogEntry` 支持可选 `category`/`keywords`/`symbol`/`tint`/`permissions`；旧版 `v1.2.1` 插件包零改动正常加载与安装。
- [ ] **原地刷新与滚动不跳顶**：在 `kill ` 或 `chrome ` 长列表中向下选中第 6+ 项，执行 `↵`（杀进程）或 `⌘↵`（关标签）后，面板保持开启、列表自动原地刷新、焦点保持在当前索引（或钳位末项）且**滚动视口不跳回顶部**；`ActionPaletteView` 仅对真正刷新的动作显示 `↻`，`prefill` 与静态提示不再误标 `↻`。
- [ ] **启动器插件发现与状态完整**：
  - [ ] 输入 `kill` / `ocr` / `ai` / `chrome` / `idea` / `tf` / `file`（不带空格）时，对应插件入口因精确匹配 `score == 2600` 正确上浮；
  - [ ] 输入 `file `（空参数）展示声明式空参数引导卡片而非「没有找到匹配结果」；
  - [ ] 慢速插件查询空列表时展示轻量加载态；超时或异常退出空列表时展示清晰的 Blush/Oat 错误卡片而非「没有找到匹配结果」；
  - [ ] `⌘⇧C` 支持 `fileAction == .copyPath`、`.copyPath` 后缀与 `.copyURL` 后缀，且在 `⌘K` 抽屉中准确显示 `⌘⇧C` 键帽。
- [ ] **设置页「工具与插件」体验验收**：
  - [ ] 顶部具备 `已安装插件` / `插件市场` / `内置工具` 3 段 Fog 分段切换，去蓝彻底（零系统蓝），侧栏显示可更新数量角标；
  - [ ] 已安装插件支持搜索、展开查看权限胶囊、即时编辑 `string` / `secret`（写入钥匙串）/ `boolean` / `select` 配置项、「在启动器中试用」与一键「更新全部」；
  - [ ] 插件市场支持搜索、状态筛选、展示图标/关键词/简介/最低宿主版本兼容检查、「一键安装全部推荐（7 个）」及自定义源增删刷新；
  - [ ] 两步安装权限确认 Sheet 与跨源冲突强制勾选保护全部完好。
- [ ] **测试门禁**：`make test` 与 `make test-bridge` 100% 通过。

#### B. 官方插件仓验收（`/Users/donts/Desktop/DontsTool-Plugins`）
- [ ] **8 个插件逐项达标**：
  - [ ] `quick-ai`：有提问时主结果 `group: "instant"`、预设 Badge 统一收敛为中性 Fog 标尺、支持 `autoSendByDefault` 配置项；
  - [ ] `ocr`：修正「设置 → AI 与翻译」文案、`defaultEngine == "local"` 真实决定首项顺序、路径输入用 `group: "instant"`、3 项配置结构化升级、消除彩虹 Badge；
  - [ ] `chrome`：精简首页副标题、移除未用 `openURL` 权限、标签 Badge 区分「当前」(Sage) 与「标签页」(Mist)、关闭标签 `refreshesResults: true`、`⌘⇧C` 复制网址、补充自动化权限指引；
  - [ ] `file-search`：新增 `emptyQueryHint` 与 `searchScope` 配置项、完善异常提示；
  - [ ] `terminal-finder`：删除 `"otty"` 与通用应用名脏别名、上下文主项与路径输入用 `group: "instant"`、双向跳转 `⌘↵` 统一为复制路径、精简 4 个未使用权限；
  - [ ] `kill-process`：`:端口` 与精确 PID 命中用 `group: "instant"`、4 个结束动作全部标注 `refreshesResults: true`、路径副标题缩写 `~`；
  - [ ] `idea-projects`：修正 `tint` 不再用 Blush、路径副标题缩写 `~` + 版本号移入克制 Badge、移除未使用 `openApplication` 权限、修复打开项目记入入口 Frecency；
  - [ ] `hello-sidecar`：补齐 `string`/`select`/`boolean` 偏好项演示、`group: "instant"` 与 `refresh: true` 回调示范。
- [ ] **打包与文档同步**：`swift test` 全绿；`scripts/build-release.sh` 正确输出含扩展元数据的 `catalog.json` 与 8 个签名 zip；主仓 `docs/plugins.md` 同步更新（7 个官方插件、最新运行模式与可选扩展字段说明）。
