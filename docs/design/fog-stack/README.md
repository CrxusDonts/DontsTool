# DontsTool × Fog Stack 视觉稿与研发走查对照指南

> **权威规范**：根目录 [DESIGN.md](../../../DESIGN.md) ｜ **PM 规范**：[2026-12-18-fog-stack-pm-spec.md](../../superpowers/specs/2026-12-18-fog-stack-pm-spec.md)  
> **Stitch 画布**：[Open in Stitch Canvas](https://stitch.google.com/projects/834021413935229558)（Project ID: `834021413935229558`）

本目录保存由 Stitch 生成并经设计师人工审阅校对的 7 张 Fog Stack 桌面端关键态视觉参考图（含 01–05 主应用全端稿与 06–07 插件生态重构稿），供 RD 实现与 `@verifier` 截图走查对照。

---

## 视觉参考稿清单

| 序号 | 文件 | 主题 | 覆盖界面与核心验证点 | Stitch Screen |
| --- | --- | --- | --- | --- |
| 01 | [01-launcher-home-light.png](01-launcher-home-light.png) | Light `#E9EBEC` | 启动器 Home 态（`A · fog-pinned-list`）：54pt 搜索头 `//` + 1 排 6 颗 `pinned_apps` 胶囊（第 1 项 `#1C1D1F` 墨水实体胶囊）+ 单列 `tools // 工具与入口`（带关键词胶囊与 `⌘1–9`）+ `shortcuts // 快捷入口` + `30pt` 底栏 | [Screen 01](https://stitch.google.com/projects/834021413935229558?node-id=d22c73e4e2e1430d9256956c17acbd39) |
| 02 | [02-launcher-action-stack-dark.png](02-launcher-action-stack-dark.png) | Dark `#17181A` | 启动器搜索态 + `⌘K` 叠卡抽屉：顶部胶囊收起，背景列表 `instant // 即时结果` + `apps // 应用` 压暗退后，底部升起带背卡边缘的 `action_stack // ⌘K` 磨砂抽屉，第 1 行采用 `#F1F2F3` 纯白墨水聚焦 | [Screen 02](https://stitch.google.com/projects/834021413935229558?node-id=f12ca315b1b74f84b10e784e02dbee12) |
| 03 | [03-settings-7tab-light.png](03-settings-7tab-light.png) | Light `#E9EBEC` | 设置窗口（10 → 7 Tab 重组）：`188pt` 侧栏顶部 `// dontstool` + `settings · local_only`，7 个一级 Tab（`通用` 为 `#1C1D1F` 墨水胶囊选中态），右侧 24pt Regular 标题 + 14pt 磨砂白边分组卡 + 墨水开关（零蓝色） | [Screen 03](https://stitch.google.com/projects/834021413935229558?node-id=aaf6676f326b4145b4520786e48854da) |
| 04 | [04-ocr-workbench-light.png](04-ocr-workbench-light.png) | Light `#E9EBEC` | OCR 识图双栏工作台：40pt 融合顶栏（`离线 Vision / AI 视觉` + `纯文本 / Markdown / 翻译` 墨水胶囊分段 + Sage 点模型胶囊），14pt 圆角磨砂左右卡（左卡 Mist→Sage 衬底 + `适应 / 100%`；右卡主动作 Ink `复制 ⇧⌘C` + 次动作图标组） | [Screen 04](https://stitch.google.com/projects/834021413935229558?node-id=bef0928738764867bfef3792c65e0bf1) |
| 05 | [05-onboarding-stack-light.png](05-onboarding-stack-light.png) | Light `#E9EBEC` | 首次运行引导物理叠卡：右上角 8% Ink 超大 `//` 幽灵水印，背后 2 张叠卡边缘露出，前景 `22pt` 圆角磨砂卡内含 Sage→Mist 有机渐变嵌块 + 白色 `⌘` 符号 + 4 条要点 + 单一 Ink 实体主按钮 `开始使用 ↵` | [Screen 05](https://stitch.google.com/projects/834021413935229558?node-id=dfd54cf4d0254ee794a98eee19fbe41d) |
| 06 | [06-plugins-settings-light.png](06-plugins-settings-light.png) | Light `#E9EBEC` | 设置页「工具与插件」Fog Stack 重构：侧栏更新角标 `2` + 3 段 `FogSegmentedControl`（`已安装插件 · 2` / `插件市场` / `内置工具`）+ 概览卡 `更新全部 (2)` Ink 主按钮 + 搜索条 + 展开态 `OCR 识图` 磨砂卡片（Sage 图标底托、Oat 更新徽章、`select`/`boolean` 偏好表单、已授予权限胶囊、mono 元信息与底部试用/目录/卸载操作栏） | [Screen 06](https://stitch.google.com/projects/834021413935229558?node-id=94f407db2cfa48048301ab2dccc5a268) |
| 07 | [07-launcher-plugin-scope-dark.png](07-launcher-plugin-scope-dark.png) | Dark `#17181A` | 启动器插件作用域态：`// kill` 作用域胶囊 + `instant // 即时结果` 与 `tools // 工具` 分组 + 4 级低饱和有机 Badge（Mist `:3000 · 428 MB` / Blush `1.42 GB` / Oat `680 MB` / Gray `96 MB`）+ 选中行雾面浮卡与单一 Ink 主动作胶囊 `结束进程 ↵` + 原地刷新 Toast + 底栏动态次动作图例 `↵ 结束 · ⌘↵ 强制结束 · ⌘K 操作 · esc 清空` | [Screen 07](https://stitch.google.com/projects/834021413935229558?node-id=1dcbb83e1d05499186fc229355db0ded) |

---

## 研发还原与验收校对纠偏提示（必须遵守 `DESIGN.md` 权威条款）

AI 生成的视觉参考稿在个别细节上与真实工程规格存在微差，**以下条款以 `DESIGN.md` 与 PM Spec 为最终准绳**：

1. **单焦点原则（对照 `01-launcher-home-light.png`）**：
   - 参考图同时高亮了 `WeChat` 胶囊和 `JSON 工作台` 第一行；**实际 SwiftUI 实现全启动器同一时刻只允许一个焦点**——Home 态默认聚焦顶部 `pinned(0)` 时，下方 `list(0)` 保持未选中态；按 `↓` 切入 `list(0)` 后，顶部 `pinned` 胶囊恢复未选中磨砂态。
   - 若某应用已在顶部固定（`⌘K → 固定到首页顶部`），胶囊标题旁需带极克制 `8.5pt` `pin.fill` 微标；`pinned_apps` 下拉默认文案为 `pinned_apps · 智能常用 ⌄`。
2. **OCR 标题字重与条件分段（对照 `04-ocr-workbench-light.png`）**：
   - `DESIGN.md §3.1` 规定所有页面/内容标题最高为 `Medium`（`500`），OCR 右侧渲染 Markdown 的 H1/H2 标题应采用 `Medium` / `Semibold` 克制字重，避免过粗。
   - 切换为「离线 Vision」时，顶栏中央的「纯文本 / Markdown / 翻译」分段应折叠隐藏而非灰占空间。
3. **引导页版本角标与窗口边界（对照 `05-onboarding-stack-light.png`）**：
   - 右上角版本角标须动态读取 `CFBundleShortVersionString`（如 `v1.0`），勿写死示例中的 `v2.6`。
   - 透明浮窗内需完整容纳背卡叠层与底部阴影，避免 `NSHostingView` 边界裁剪背卡顶部圆角。
4. **WCAG 对比度校准（全界面）**：
   - Light 模式下所有**可读副标题与描述文本**使用 `DESIGN.md` 校准后的 `secondary` (`#5E6266`，对比度 `≥ 5.0:1`)，仅将 `#8C9093` 用于装饰性标尺与键帽提示。
5. **设置页「工具与插件」细节对齐（对照 `06-plugins-settings-light.png`）**：
   - `SettingsRootView` 标题行保持现有统一布局（`tools_&_plugins` 标尺紧随 `工具与插件` 标题右侧 `10pt`，不推至最右边缘）；
   - 侧栏「工具与插件」选中态下的更新计数角标遵循 `SettingsRootView` 既定规则：选中时使用 `Theme.onInk` 亮底配 `Theme.ink` 文字（高对比度），未选中时使用 `Theme.statusWarning.opacity(0.16)` 配 `Theme.statusWarning` 文字；
   - 展开卡片内的偏好设置表单建议使用极淡 `Theme.fogDeep.opacity(0.32)` 内嵌容器，增强与头部和底部操作栏的层次区分。
6. **启动器插件作用域实景说明（对照 `07-launcher-plugin-scope-dark.png`）**：
   - 视觉稿在同一画面中同时展示了 `instant // 即时结果`（端口命中）与 `tools // 工具`（高/中/低负载进程）以一图覆盖 4 级有机 Badge 样式；实际运行 `kill :3000` 时只返回监听 `:3000` 的进程；
   - 实际运行时 `Google Chrome Helper` / `IntelliJ IDEA` 等 `.app` 进程渲染真实系统应用图标，仅命令行进程使用 `terminal` 单色圆角底托；Toast 对勾图标沿用 `ToastView` 的 Deep Sage（`Theme.statusReady`）。
