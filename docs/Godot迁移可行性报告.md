# RM 自走棋 → Godot 引擎迁移可行性报告

- 日期：2026-11-10
- 评估对象：`RM自走棋联盟赛-2.1.2-测试台.html`（最新版，单文件 Web 原型）
- 目标引擎：Godot **4.7.2.stable**（本机已装，`Godot_v4.7.2-stable_win64.exe`，GL Compatibility 渲染器）
- 结论：**可行，推荐"规则内核先迁、正式 UI 后迁"的分阶段方案**。核心规则在 Godot 里已跑通竖切原型（405 行 GDScript，含自检与截图），剩余风险集中在 UI 重写工作量与 Web 导出模板，而不是规则可行性。

---

## 1. 迁移对象盘点

### 1.1 现有资产

| 文件 | 大小 | 说明 |
| --- | --- | --- |
| `RM自走棋联盟赛-2.1.2-测试台.html` | 152 KB / 约 2,800 行 | 当前主版本，单文件离线可跑 |
| 2.0.0 → 2.1.1 五个历史版本 | 116–151 KB | 回滚参照 |
| `RM自走棋-1.0.0-测试台.html` | 121 KB | 自走棋前身 |
| 1.1 / 1.2 / 1.3 / 1.6 机制测试台 | 36–94 KB | 单项机制原型（移动/交互/视野/伤害） |
| `RM同人游戏企划.docx` / `RM自走棋联盟赛部分.docx` | 119 KB / 19 KB | 规则来源（Part1 超级对抗赛 2026、Part2 联盟赛 2027） |

### 1.2 2.1.2 代码结构

单 HTML，无构建、无依赖、`file://` 直接打开：

| 段 | 行号（read 工具） | 内容 |
| --- | --- | --- |
| `<style>` | 1–597 | 暗色科幻主题、CSS Grid 四区布局（行动/棋盘/战报/控制台）、弹丸动效、弹窗遮罩 |
| `<body>` | 600–823 | 行动面板、8×8 棋盘、战报栏、参数滑杆/数字框、规则说明、构型与托管弹窗 |
| `<script>` | 825–2996 | 单个 IIFE：常量/地图 → 单位工厂 → 移动 BFS → 地形与构型 → 回合状态机 → 战斗结算 → AI → 经济 → 事件绑定 → `window.__RM` 调试接口 |

关键事实（迁移时必须 1:1 保留的行为）：

- 地图常量：`MAP.highland = C2-5/F4-7`、`tunnel = C1/F8`、`workbench = A1/H8`、补给区 2×2、中央占领区 `D4/E4/D5/E5`、高地占领区 `C4/F5`。
- 数值：16 回合、控制度 20、血量 300/400/450、小弹丸 20 / 大弹丸 200、热量上限 30/50/6、功率 100。
- 公式：命中 = 己方命中 × (1 − 敌方闪避)；闪避 = 基础 + 规避 0.30 + 高地 0.10（上限 0.95）；穿地形 `×0.7`；防御 buff `×0.75` 向上取整；复活 10% 血 + 2 回合无敌 + 禁火；QTE 判定区宽度 `14 + 功率×0.16`（8–60）。
- 状态机：采购 → 我方移动 → 地形判定 QTE → 敌方移动 → 显示 → 交互（声明攻击/规避）→ 结算（逐发交替）→ 回合结算 → 下一回合。

---

## 2. 目标平台与关键约束（已核实）

来自 Godot 官方文档 4.x（Exporting for the Web）：

| 约束 | 影响 | 应对 |
| --- | --- | --- |
| C# 项目**不能**导出 Web | 语言选择 | 用 **GDScript**，不用 C# |
| Web 仅 WebGL2 + **Compatibility** 渲染器 | 渲染特性 | 2D 棋盘点阵/矢量绘制完全够用；本机 `gl_compatibility` 已验证 |
| 4.3 起**单线程导出为默认** | 部署 | 不需要 COOP/COEP 头，GitHub Pages / itch.io 可直接托管 |
| 勾选 Threads 才需要 COOP+COEP | 若要多线程 | 本项目回合制无需多线程，保持关闭 |
| 音频默认 Web Audio **Sample** 模式 | 音效 | 不支持 AudioEffect/混响/程序化音频；用预制 wav/ogg 即可 |
| 存档走 IndexedDB | 进度保存 | 隐私模式/iframe 第三方 cookie 下失效，需降级提示 |
| 切后台标签页暂停 | 联网/计时 | 单机回合制无影响 |
| 全屏/鼠标锁定需输入事件内触发 | 体验 | 忽略或做"点击开始"引导 |
| 无底层网络（仅 HTTP/WebSocket/WebRTC） | 联机 | 本阶段单机，不影响 |
| Web 导出模板需单独下载 | 首次导出 | 当前 `export_templates` 为空，是唯一硬性待办 |

---

## 3. 技术映射：现有 Web 实现 → Godot

| 现有实现 | Godot 方案 | 难度 | 备注 |
| --- | --- | --- | --- |
| DOM 棋盘 + 绝对定位格子 | `TileMapLayer`（地块）+ `Node2D` 单位层；或 `Node2D._draw()` 自绘 | 低 | 原型用 `_draw()`，70 行画出完整棋盘+单位+血条 |
| CSS Grid 四区布局 | `Control` + `HBoxContainer`/`VBoxContainer`/`GridContainer` + anchors | **中高** | 主要工作量：现有 CSS 约 600 行需重建为 Theme/StyleBoxFlat |
| BFS 寻路（`stepToward`/`reachableFrom`） | `AStarGrid2D` 或保留手写 BFS | 低 | 原型保留手写 BFS，30 行，行为与 Web 版一致；`AStarGrid2D` 适合后续加权地形 |
| 回合状态机（phase 字符串 + 定时器） | `enum Phase` + 自定义信号 + `await get_tree().create_timer()` | 低 | 建议拆成 `RoundDirector` 节点，宿主 UI 只订阅信号 |
| QTE 判定条（DOM 动画 + 空格锁） | `Tween` 移动游标 + `Area2D`/区间判定 + `_unhandled_input` | 中 | 手感需调参；建议判定逻辑纯函数化便于单测 |
| 弹丸飞行特效（CSS 动画） | `Node2D` + `Tween` 补间 + 命中信号，命中后回调结算 | 中 | 现有"逐发 45–105ms 交替"节奏可原样复刻 |
| 战报栏（DOM 列表限 5 条） | `RichTextLabel` + BBCode 着色 | 低 | 支持滚动与高亮 |
| 参数控制台（滑杆/数字框 → settings） | `HSlider`/`SpinBox` + 自定义 `Resource`（`settings.tres`） | 低 | 资源可在编辑器里直接调，比 HTML 更好维护 |
| 构型/托管弹窗 | `ConfirmationDialog` / 自绘 `Panel` + `Button` | 低 | |
| `window.__RM` 调试 API | 保留同名 `Debug` autoload，或 GUT 单元测试 | 低 | 强烈建议保留，自动化对战回归靠它 |
| 音效/音乐 | `AudioStreamPlayer`（Sample 模式） | 低 | Web 下注意自动播放策略：首次点击后播放 |
| 存档/设置持久化 | `ConfigFile` / `JSON` 写 `user://` | 低 | Web = IndexedDB |

---

## 4. 竖切原型验证（已完成，可复跑）

位置：`godot-proto/`（`project.godot`、`main.tscn`、`main.gd` 405 行、`export_presets.cfg`）

覆盖：8×8 地图与五类地形着色、BFS 移动预算（步兵 3 格）、点击选中/移动、相邻攻击（80% 命中、弹药消耗）、敌方简单 AI（靠近+反击）、控制度与占领区判定、回合推进、战报、结束回合按钮。

未覆盖（刻意裁剪）：QTE 判定、热量/过热、构型（过洞/狗腿/平衡）、装配、购买/复活、弹丸飞行特效、托管、战争迷雾。

### 4.1 运行与自检

```powershell
$g = 'C:\Users\28112\Desktop\programs\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
# 无头自检（规则回归）
& $g --headless --path godot-proto -- --selftest
# 窗口渲染 + 自动截图
& $g --path godot-proto -- --shot=godot-proto\shot.png
# Web 导出（当前会停在模板缺失）
& $g --headless --path godot-proto --export-release "Web" godot-proto\build\index.html
```

自检实测输出：

```
T1 select P1: reach=10
T2 selected=0 reach=10
T3 P1 cell=C2 moves_left=1 terrain=highland
T4 E1 hp 300 -> 280 alive=true P1 ammo=5
T5 round=2 ctl=20:20
T6 log0=回合 2 开始 · 控制度 20 : 20
SELFTEST_OK
```

含义：B1→C2 走了 2 步（3 行动力剩 1）、高地识别正确、攻击扣血 20、弹药 6→5、回合推进与占领判定无异常。

### 4.2 渲染验证

`godot-proto/shot.png`（1180×760，由引擎内 `get_viewport().get_texture().get_image().save_png()` 导出）：棋盘、地形色、单位圆形标记、血条、占领区"占"字、战报栏、按钮与提示全部正常，中文字体走 `ThemeDB.fallback_font` 无缺字。

### 4.3 Web 导出实测

导出流程跑到模板检查即停，报错精确：

```
在预期路径处未找到导出模板：
C:/Users/28112/AppData/Roaming/Godot/export_templates/4.7.2.stable/web_nothreads_debug.zip
C:/Users/28112/AppData/Roaming/Godot/export_templates/4.7.2.stable/web_nothreads_release.zip
```

说明导出链路本身可用，只差一次性下载官方模板（`Godot_v4.7.2-stable_export_templates.tpz`，解压到上述目录）。这是"配置问题"，不是"技术障碍"。

---

## 5. 工作量估算

以当前 2.1.2 全部功能为目标（不含企划 Part1 的基地/前哨站/雷达等未实现内容）：

| 模块 | 人日 | 说明 |
| --- | --- | --- |
| 规则内核（单位/移动/地形/构型/战斗/热量/经济/复活/占领） | 4–6 | 逻辑与 JS 一一对应，主要是重写语言与数据类 |
| 状态机与回合导演 | 2–3 | 六个阶段 + 定时器 + 托管分支 |
| UI 重建（主题、四区布局、控制台、弹窗、规则页） | 8–12 | **最大头**，CSS 600 行需重做 |
| QTE 交互与手感 | 2–3 | 判定条、空格锁、AI 成功率 |
| 动画特效（弹丸、命中、阵亡标记、地形高亮） | 3–5 | Tween + 粒子可选 |
| 音频 | 1–2 | 预制音效、Web 自动播放处理 |
| 存档/设置/参数资源 | 1–2 | Resource + ConfigFile |
| 导出与发布（模板、字体子集、Pages/itch） | 1–2 | 一次配置 |
| 回归测试（自检脚本 + 对照 Web 版种子对战） | 3–5 | 关键是双实现一致性 |
| **合计** | **25–40 人日** | 单人按每天 4–6 小时有效投入 ≈ 5–8 周 |

对比"继续改 HTML 版"：单个小版本（如 2.1.3 加一项特性）通常 0.5–2 小时即可完成并截图验证。也就是说**迁移不是省时间，而是换能力**：原生窗口、更好的输入/音频/动画基础设施、可发布的独立产物。

---

## 6. 风险清单

| 风险 | 等级 | 说明与对策 |
| --- | --- | --- |
| **双实现漂移** | 高 | 迁移期两套代码并存，规则一改就要同步两处。对策：规则参数抽成 JSON（`rules.json`），两边都读；或迁移完成后立即冻结 HTML 版为"规则参考实现" |
| UI 重写超预期 | 中高 | 现有 CSS 视觉风格强（发光、渐变、网格）。对策：先用 `StyleBoxFlat` + 主题变量复刻 80%，接受初期视觉退化 |
| 中文字体 | 中 | 原型用引擎 fallback 正常，但正式发布建议打包思源黑体子集（常用 3500 字 ≈ 1–2 MB），否则部分 Android/WebView 可能缺字 |
| Web 导出模板 | 低 | 下载一次 tpz 即可；若网络受限，可只做桌面版先行 |
| Web 性能/加载 | 低 | 8×8 回合制，draw call 极少；单线程 wasm 足够，首次加载 10–20 MB 需做压缩（Brotli） |
| 触屏适配 | 中 | 现在全部是鼠标点击 + 空格。手机端需大按钮与触摸事件；建议桌面优先，触屏作为后续项 |
| 迭代速度下降 | 中 | Godot 改完要重跑场景，不能像浏览器 F5 那样即时。对策：把"规则试验"继续留在 HTML 小工具里做，验证后再进 Godot |
| 版本管理 | 低 | 目前靠文件名递增（2.0.0→2.1.2）。迁到 Godot 后建议启用 git，用 tag 对应版本号 |

---

## 7. 建议路线

**阶段 0（本次已完成）**：可行性判断 + 可运行竖切原型 + 自检与截图 + 导出链路验证。

**阶段 1（规则内核，1–2 周）**
- 建 `res://core/`：`Unit`、`Board`、`Rules`（纯数据+纯函数）、`Combat`、`Economy`、`RoundDirector`
- 规则参数全部进 `rules.tres`/`rules.json`，与 Web 版共享数值表
- 无 UI，靠 `--selftest` + 批量自动对战（固定种子）跑通 16 回合无异常

**阶段 2（UI，1–2 周）**
- 主题资源（颜色/字号/圆角/发光）→ 四区布局 → 棋盘渲染（建议 TileMapLayer + 单位层）
- 参数控制台、战报、规则页、构型/托管弹窗

**阶段 3（交互与表现，1 周）**
- QTE 判定条、逐发弹丸动画、命中/阵亡特效、地形高亮、托管自动播放

**阶段 4（发布，2–3 天）**
- 装 4.7.2 导出模板；Web 用单线程 + canvas_items 拉伸；字体子集；桌面导出
- 校验：Chrome/Edge/Firefox 打开 `index.html`，棋盘点击、空格判定、缩放正常

**阶段 5（内容扩展）**
- 补企划 Part1：前哨站 1500 血 / 基地 5000 血 / 雷达 / 无人机 / 飞镖 / 能量机关
- 这些在 Web 版里未实现，正好用 Godot 的节点与信号体系从零设计

**切换判据（建议）**：当满足"玩法规则连续 3 个版本无结构性改动"且"需要原生发布/更好表现"时，再冻结 HTML 版。若仍在高频改规则（像最近的 2.1.x 节奏），维持 HTML 主开发、Godot 只做内核同步更划算。

---

## 8. 验收标准（迁移完成的定义）

1. 同一随机种子下，Godot 版与 2.1.2 自动托管对战 100 场：平均回合数、双方胜率、平均伤害差偏差均 < 5%。
2. 全部 16 回合流程、六阶段、QTE 判定宽度、热量上限、复活（2 回合、10% 血、无敌 2 回合、禁火）、占领与控制度、伤害统计逐项对齐。
3. 桌面（Windows）与 Web（Chromium/Firefox）均可完整跑完一局，无控制台报错。
4. 参数控制台修改后重开生效，与 Web 版一致。

---

## 9. 结论

- **技术上没有阻断项**：Godot 4.7.2 已在本机跑通 2D 棋盘渲染、中文 UI、规则自检与截图；Web 导出只差官方模板。
- **成本主要在 UI 与双实现维护**，不在玩法逻辑：规则层约 1,000 行 GDScript 可等价覆盖，原型已证明 200 余行就能跑通移动/攻击/回合/占领主干。
- **推荐策略**：立即启动"规则内核移植 + 数据驱动"（阶段 1），UI 与动画在玩法稳定后再投入；期间 HTML 版继续作为快速试验田，两边共享同一份 `rules.json`。

---

## 附：本次新增文件

| 路径 | 说明 |
| --- | --- |
| `godot-proto/project.godot` | Godot 4.7 项目（GL Compatibility，1180×760） |
| `godot-proto/main.tscn` | 主场景（单 Node2D + 脚本） |
| `godot-proto/main.gd` | 405 行：棋盘/地形/BFS/攻击/AI/回合/战报/自检/截图 |
| `godot-proto/export_presets.cfg` | Web 导出预设（单线程、canvas_items） |
| `godot-proto/shot.png` | 引擎内截图（1180×760） |
| `docs/Godot迁移可行性报告.md` | 本报告 |
