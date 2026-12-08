# RM 自走棋 UI 迭代记录

记录 Godot Demo 的界面、输入、视觉反馈和美术资源迭代。后续设计任务见 [UI 改进规划](自走棋Demo%20UI改进规划.md)，玩法规则和对局数据见 [项目迭代记录](迭代记录.md)。

## 2026-12-08 HD-2D 立体光影、可调视角与联盟赛视图重置

- **方案 A+B 融合光影与可调 3D 视角**：Roguelike 与联盟赛战场统一采用方案 A 立体镜头搭配方案 B 暖主光 + 冷轮廓光氛围，支持预设机位切换、右键拖拽旋转、中键/`WASD`/`Q`/`E`/`[`/`]`/`V`/`R`/滚轮缩放及左下角紧凑机位栏，同时接入三维分层战争迷雾着色与地面透视投射拾取。 [Roguelike 舞台](../godot-demo/scripts/roguelike/battle_stage_3d.gd) · [联盟赛舞台](../godot-demo/scripts/ui/league_stage_3d.gd)
- **联盟赛默认机位、统一地板与地面标识重绘**：默认采用 `yaw = 222°`、`pitch = 38°`（预设含 `246°/29°` 与 `204°/64°`）并以我方补给区 `A1..B2` 为前景中心；普通地板统一为无中央条纹的 `F01_floor_base.glb`；贴花采用带深色描边的程序化纹理重构中央/C4/F5 占领区双剑、红蓝补给区扳手+螺丝刀以及 A1/H8 深黑琥珀八角工作台，并随迷雾状态同步降暗。 [联盟赛镜头](../godot-demo/scripts/ui/league_camera.gd) · [区域贴花](../godot-demo/scripts/ui/league_zone_decals.gd)
- **Roguelike 同款 2D 赛璐璐棋子与 HUD 防遮挡**：联盟赛棋子改用全分辨率 2D `*-battle.png` 裁剪 `Sprite3D`（`BILLBOARD_FIXED_Y`、禁用自身投影）、地面光环着色器、外框描边 HP/热量条与紧凑重甲锁定角标；常规对战隐藏出生点冗余常驻数字，并将单位行动按钮收拢至右侧 HUD 边栏以避免遮挡邻格点击。 [棋子表现](../godot-demo/scripts/ui/robot_presentation.gd) · [主界面绘制](../godot-demo/scripts/ui/view.gd) · [联盟赛验收截图](../outputs/联盟赛3D重制验收/)

## 2026-12-01 Roguelike · 局部跟随与全层地图

战斗时可定位当前操作机体。视角跟随通过同一套格子坐标变换更新绘制和点击。小地图在瞄准或拖牌时临时让出战场空间，M 仍可打开全图。全图分别标注当前机体、队友、可见敌军和已探索地块。 [镜头](../godot-demo/scripts/roguelike/battle_camera.gd) · [大小地图](../godot-demo/scripts/roguelike/exploration_map.gd)

已在 3072×1920 全屏和 1008×650 小窗口验收地图视图与图例。返回战场、滚轮缩放、点击命中与原入口回归均通过。

## 2026-12-01 Roguelike · 棋盘放大与按需信息

把原有右栏中的行动、资源和战况拆成按需打开的浮窗。默认保留棋盘与少量操作入口。打开手牌后，每张牌独立绘制，选牌或悬停才显示详情。战斗界面逻辑与绘制分开。 [战斗界面](../godot-demo/scripts/roguelike/battle_hud.gd)

## 2026-11-29 构型立绘与棋子接入

步兵可选过洞、狗腿、平衡，哨兵可选过洞、狗腿。配置页点击构型后同步切换立绘与棋子预览，阵容总览和战场状态栏显示所选立绘，部署与战场沿用同一套四向棋子。平衡步兵采用站立立绘和现有双轮棋子。三个新接入的图集分别设置了枪口落点，阵亡后沿用对应构型的灰阶帧。 [纹理映射](../godot-demo/scripts/ui/robot_textures.gd)

已在 3072×1920 全屏和 1280×720 窗口检查五种构型的切换、观战画面和实战部署工作区，并核对了彩色与灰阶帧的加载。

## 2026-11-29 三种构型的局内四向棋子

以现有棋子的俯角和紫黑赛璐璐配色为基准，参考各构型定稿立绘与三视图，用 ImageGen 绘制四向棋子。放大轮组、连杆和传感器的识别特征，淡化紧固件与线缆，车身采用无编号装甲。

| 构型 | 棋盘上保留的特征 |
| --- | --- |
| 步兵过洞 | 斜置双排全向轮、银色双俯仰连杆和封闭的多边形舱盖。 [四向图集](../godot-demo/assets/robots/infantry-tunnel-battle.png) |
| 步兵狗腿 | 斜置三角支架、外露紫色减震、滚子轮和方形装甲。 [四向图集](../godot-demo/assets/robots/infantry-dogleg-battle.png) |
| 哨兵过洞 | 斜置双排全向轮、两侧白色 MID360 半球，以及图传、测速和相机组成的低矮前端。 [四向图集](../godot-demo/assets/robots/sentry-tunnel-battle.png) |

透明 PNG 图集为 512 × 512，每格 256 × 256。按从左到右、从上到下读取，步兵为前、右、后、左，哨兵为前、左、后、右。检查了每格的透明边距和约 43 像素下的轮廓。在临时 Godot 项目运行 `--headless --editor --import`，再用项目的 `robot_textures.gd` 加载并核对了 12 张彩色帧和 12 张灰度帧。实战的构型纹理映射待接入。

**过洞步兵云台修正。** 用 ImageGen 修正图集左列的前向与后向帧，使云台沿车体纵轴朝向车头。前向显示居中的炮口，后向显示云台后盖。复核了左右帧逐像素一致、约 43 像素的预览及 Godot 重新导入后的彩色和灰度帧。 [新版四向对照与小尺寸预览](RM自走棋美术迭代记录.docx)

## 2026-11-29 重装持续校准与实战分档

实战和教学共用发射机构校准面板。按住空格或推进按钮使校准带向右移动，松开后向左移动。琥珀色菱形标示振动信号，校准带覆盖它时变绿，分段进度条上涨。脱离时校准带变蓝，进度回落。面板用细线显示剩余时间，完成或失败时分别显示绿色或红色反馈。实战面板标示入门、标准或进阶，教学提供演示和可重试的练习。 [校准界面](../godot-demo/scripts/ui/view.gd) · [难度参数](../godot-demo/scripts/core/qte.gd)

在 Windows 全屏和约 900 像素宽窗口检查了按住、释放和失败反馈，并通过操作回归确认鼠标在按钮外释放也会停止推进。成功后实战回到攻防阶段，重装显示待首发激活状态。

## 2026-11-29 实战移动提醒与资源预览

主菜单分开呈现实战与 AI 观战。实战移动阶段会给尚未排路线的可移动机甲显示箭头，单位卡标记「待移动」。路线可拖动或点击绿色可达格，跨越地形时显示成功率。有单位尚未排路线时，确认区显示待留守单位，玩家可以继续画线或确认留守。

单位卡用热量和功率条预览已选弹量及规避的资源变化。预计打满热量时，选靶处会显示「下轮停火」。备战属性面板为所有兵种显示回合末恢复功率和散热。新增的「热量与功率」课用同样的单位卡和指令按钮演示对应变化。 [移动与资源界面](../godot-demo/scripts/ui/view.gd) · [玩法及调参记录](迭代记录.md#2026-11-29-实战分档资源平衡与重装装配)

## 2026-11-29 AI 观战构型入口

从主菜单进入 AI 观战时，先确认蓝方构型，再配置红方或随机生成红方构型。双方确认后才开始自动对局，沿用 AI 观战的默认站位。结算选择再来一局也会返回构型选择。

## 2026-11-28 实战重装装配校准

该版本采用单次锁定，现行方案见 [重装持续校准与实战分档](#2026-11-29-重装持续校准与实战分档)。重装在己方工作台启动发射机构校准。校准窗使用重装立绘、扫描线、机械刻度和绿色锁定窗口，可按空格或点击按钮锁定。锁偏立即判定装配失败，显示红色提示后返回攻防，本回合停用装配按钮，下回合恢复。锁定前可取消。锁准后显示绿色反馈，返回战场时高亮待激活标识。装配仍占用本回合，下回合实际发射首枚弹丸后激活。教学保留原有演示和重试流程。

## 2026-11-28 显示与音量设置

主菜单加入「设置」。显示模式可在窗口与全屏间切换，F11 同步更新。音量提供总音量、背景音乐和音效三个独立滑杆，实时应用并保存。总音量同时作用于背景音乐和音效，各滑杆调至 0 可静音。用 Tab 选择滑杆后可按左右方向键调节。已在全屏及 1280×720 窗口验证，并启动新进程确认设置恢复。 [音频总线](../godot-demo/default_bus_layout.tres)

## 2026-11-28 实战与赛事界面字体

主标题、阶段名和胜负标题使用站酷庆科黄油体。说明、战报与按钮采用中等偏厚的 Noto Sans SC。比分、金币、资源读数和伤害数字用 Rajdhani Bold。照 DeepSeek 的复核建议，将窄体控制在标题层，单独量过紧凑单位卡中的数值宽度。字体文件和 SIL 开放字体许可证随项目打包。 [字体素材](../godot-demo/assets/ui/fonts/)

## 2026-11-28 局内资源图标

顶部单位卡采用弹头、医疗十字、火焰和闪电分别标识弹药、生命、热量和功率。保留实时数字、资源条及热量和功率的指令预览。棋子原有的生命与弹药读数也使用图标，打开该棋子的指令环时，读数可在顶部单位卡查看。 [图标素材](../godot-demo/assets/ui/resources/)

实战和补给教学在右上角显示金币图标与当前余额，采购扣款和回合收入直接读取对局数据。

采购选项改用大小弹头、数量与金币价格图标。悬停可查看完整名称。

## 2026-11-28 棋子增减益与演示顺序

后续迭代为状态加入环绕粒子。过热用琥珀色短尾火星，弱化用低位紫色慢轨，规避用快速冰白长尾，减伤用底座青蓝环，冷却用反向青绿环，保护用金色中速环。复活的金色粒子环上升，维修的绿色粒子环向内收拢。粒子分车后与车前绘制，每台棋子最多两组粒子，其余状态继续通过短标记和状态栏辨认。规避预设保留淡色斜线，确认后才显示粒子。动效沿用单位可见性与隧道顶盖遮挡。

过热断峰和虚弱下折标也缩小并沿较慢的椭圆轨道绕行。图标随前后位置调整大小，正面始终朝向玩家。

演示按状态影响的决策排序。先在攻防阶段解释是否能开火、是否值得继续集火，再演示回合末恢复，最后对照持续增益和已有资源提示。DeepSeek 独立评审了排序、棋格内叠加与迷雾边界，Codex 按实际规则接入并验收。

| 顺序 | 优先展示 | 画面与时机 |
| --- | --- | --- |
| 1 | 过热、虚弱 | 琥珀断峰表示过热禁火，紫色下折标表示复活后的虚弱。虚弱期间禁火、禁占点，回己方补给区解除。 |
| 2 | 规避、高地减伤 | 冰白斜线区分较淡的预设规避与已执行规避。高地减伤用贴近棋子底座的青色护边，能和规避并存。 |
| 3 | 复活、维修 | 回合末复活用金色竖向扫描，回合末补给实际回血用向内收拢的绿十字。两种反馈约 0.78 秒后清除。 |
| 4 | 隧道冷却、保护、装配、功率 | 冷却增益用青绿色下降短箭头，保护用四段金色角弧。重装装配沿用装配徽记与激活动画，功率沿用状态条及操作可用性。 |

棋子状态沿用可见单位过滤，隐藏敌机不会触发可见的维修或复活提示。新状态穿过隧道时沿用既有顶盖遮挡，已更新的地形增益在棋子走到结算位置后显示。主界面优先标示最影响决策的状态，叠加状态仍可从棋子周围的形状区分。

在 Windows 3072×1920 全屏和 820×520 窗口用受控战局复查预设与已执行规避、禁火、减伤、冷却、复活扫描、维修、迷雾和棋格点击。178 项模块断言、完整教学及两条标准对局路径通过。 [状态效果](../godot-demo/scripts/ui/status_fx.gd)

## 2026-11-27 流程过场与资源加载

- 主菜单、教学、备战、部署、哨兵路线及结算切换使用约 0.32 秒淡入。采购、移动、攻防和结算阶段使用约 0.23 秒 HUD 光带，结算页过场在弹丸和击毁回放完毕后开始。
- 菜单期间异步预载地图和占领贴图，进入备战时并行准备立绘与棋子图集。当前界面等待所需资源时显示旋转环与扫描条，资源就绪便淡入。超过 4 秒可先进入界面，素材继续加载。加载期间挡住游戏操作，F11 仍可切换。
- 在 Windows 3072×1920 全屏和 1280×720 窗口验证菜单点击、加载解除、部署、局内阶段和结算切换，另验证超时恢复、178 项规则断言和完整教学回归。 [过场绘制](../godot-demo/scripts/ui/flow_transition.gd) · [地图异步预载](../godot-demo/scripts/ui/arena_texture.gd)

[本版源项目留档](../godot-demo-2026-11-27-流程过场版.zip)

## 2026-11-27 补给区与隧道路面接缝

- C1、F8 隧道靠补给区的一端收短路面，并将白色导向标移回洞口。补给区边线完整露出，路面之间保留窄缝。隧道顶盖继续独立绘制，以保持棋子经过时的遮挡。 [赛场模型](../godot-demo/previews/tactical_models.gd)

## 2026-11-27 联盟赛地面标识

- 参照 RMUL 2027 3V3 场地，把中央、C4 和 F5 控制区的地面标识重绘成交叉双剑，C4、F5 保留深色方底。中立用绿色，占领后用对应的蓝色或红色。
- 双方补给区加入各自阵营色的扳手与螺丝刀图案，与角落装配工位区分。进度条挪到双剑下方，格位和区域规则沿用原版。 [官方场地图纸](https://bbs.robomaster.com/article/1970956?source=4) · [场地图纸的俯视参考](https://bbs.robomaster.com/article/1971078?source=1) · [地面标识烘焙](../godot-demo/previews/bake_arena.gd)

## 2026-11-27 枪口火光对位

- 步兵、狗腿哨兵与英雄重装都按四张朝向贴图分别标定枪口。枪口火光和弹道起点读取棋子的最终绘制位置，随棋子缩放、倾斜和后坐移动。迷雾中仅显示受击的结算事件继续隐藏发射端。
- 实机逐帧复查三个兵种的 12 个正交姿态，另检查三个斜向射击样本。 [棋子枪口坐标](../godot-demo/scripts/ui/arena_art.gd)

## 2026-11-27 弹丸尺寸、连发节奏与伤害数字

- 缩细荧光绿小弹，白色大弹使用更宽的亮核和更长的尾迹。常见连发的间隔从约 67 毫秒增加到 100 毫秒。长弹幕按总发数缩短间隔，最低 64 毫秒。结算顺序、弹药、命中和伤害规则沿用原版。
- 参考赛事转播的高对比信息层级，在命中时显示描边伤害数字，数字从受击棋子上方弹出、上浮并淡出。大弹和致命命中用加大的琥珀色数字。连击会横向错位，上方有棋子时让开其血条。
- 飘字读取实际扣血，致命一发最多显示目标剩余生命值。迷雾中的敌方目标不显示飘字，己方被隐藏来源射击时仍显示受击数字。 [官方赛事回放](https://www.robomaster.com/live/playback?videoId=2132) · [动效代码](../godot-demo/scripts/ui/battle_effects.gd)
- 首次发布的动效预览和当时 ZIP 内附的 GIF 使用了测试脚本设置的 54 点大弹伤害。更新的实机预览使用正式兵种数值，满血无减伤目标显示 −200。正式对局的基础伤害为 200，高地防御增益生效时为 170，实际扣血以目标剩余生命为上限。
- 用正式小弹和大弹配置重录预览。逐发核对结算扣血和飘字，普通命中分别显示 −20、−200，目标有高地防御增益时分别显示 −17、−170。目标仅剩 9 HP 时，减伤小弹的致命命中显示 −9，血量归零。

在 3072×1920 全屏和 1280×720 窗口实测两种弹丸、100 毫秒连发、同格数字错位、致命一发实际扣血和动画清理。验证了迷雾下的伤害信息、178 项规则断言与完整教学回归。 [本版源项目](../godot-demo-2026-11-27-弹丸尺寸与伤害飘字版.zip)

## 2026-11-27 教学关卡复用实战界面

- 教学与实战共用单位卡、采购、路径拖画、攻防操作盘、发弹量确认和可折叠战报。教学保留左侧短提示。发弹选择新增「−1 发」，保留换靶、少发、撤销以及同时攻击和规避的对照操作。
- 单项课使用居中的 2×3 至 4×4 局部棋盘。保留规则坐标和相关地形，点击、拖画和射击都使用同一棋盘范围。3V3 验收沿用完整 8×8 赛场及实战备战流程。
- 移动课高亮下一格，按两档功率对照失败退回与成功进入高地。攻防课用移动箭头预告来袭并播放逐发结算，三段盲射限制目标位置和演示弹量。补给课播放返区移动，哨兵与重装沿用路线回放和装配游标。争点课在中央区直接显示归属和进度。
- Godot 4.7.2 通过 178 项规则断言、标准对局自检和教学回归。实机在 2981×1920 全屏和约 960×620 窗口检查棋盘、控件、动画与点击。

## 2026-11-27 弹丸与命中特效细化

- 用原创噪声着色器烘焙了 60 张透明帧，分别用于荧光绿小弹、白色大弹、枪口气焰、装甲命中和击毁烟尘。拖尾由亮核、柔光和细缕渐隐组成，随发射方向旋转。命中火星沿入射方向偏转、逐颗散开，击毁后烟尘继续上浮并消散。
- 沿用逐发回放、扣血时点、迷雾过滤和隧道遮挡。游戏内直接绘制图集，烘焙脚本使用 Godot 桌面渲染器。 [着色器](../godot-demo/previews/pellet_flipbook.gdshader) · [烘焙脚本](../godot-demo/previews/bake_pellet_flipbook.gd) · [Godot 逐帧粒子文档](https://docs.godotengine.org/en/stable/tutorials/2d/particle_process_material_2d.html) · [GDQuest 开源 2D 特效示例](https://github.com/gdquest-demos/godot-visual-effects)

在项目根目录运行以下命令重烘焙与导入。

    godot --path godot-demo --script res://previews/bake_pellet_flipbook.gd
    godot --headless --path godot-demo --editor --import

在上一版棋子动效留档上独立接入并验证。全屏和 1280×720 窗口用固定弹丸队列检查绿色小弹、白色大弹、碰撞闪光、残骸烟尘和播放结束清理。[本版留档](../godot-demo-2026-11-27-弹丸与命中特效版.zip)

## 2026-11-27 棋子移动与战斗动效

- 移动按实际通过的格位回放。同向跨格保持速度，转弯减速、车体侧倾，停车时收回起伏和轮后扬尘。隧道内压低扬尘，顶盖仍在棋子和特效之上。
- 按规则结算队列逐发绘制弹丸，小弹为荧光绿，大弹为白色。每发都有枪口闪光、后坐和衰减尾迹。命中触发局部闪光、火星、震动和血条变化，打空只播放弹道。未被看见的射击者不显示来源。
- 致命一发抵达后才出现击毁火光、冲击环和烟尘，棋子短暂倾倒后保留灰色残骸。动效读取规则结算提供的发射、命中和伤亡事件。 [动效绘制](../godot-demo/scripts/ui/battle_effects.gd) · [移动回放](../godot-demo/scripts/ui/battle_motion.gd)

在 Windows 3072×1920 全屏与 1280×720 窗口验证连续过格、逐发回放、两种弹丸、扣血时点、击毁及效果清理。另验证了迷雾下受击反馈不泄露射击者、178 项规则断言、两条标准对局路径及完整教学。

[改版前留档](../godot-demo-2026-11-27-二维棋子与三渲二赛场.zip) · [本版完整源项目](../godot-demo-2026-11-27-棋子动效版.zip)

## 2026-11-27 二维棋子与 RoboMaster 场地打磨

- 平衡步兵、狗腿哨兵和英雄重装在战场和部署区恢复四方向 2D 插画，沿用移动转向、阵亡灰阶、装配提示和隧道遮挡。三渲二脚本默认只烘焙场地及占领贴图。
- 场地参考 RMUC 2026 官方手册第 4 章的场地材质，以及图 4-26 至 4-29、图 4-34 的高地、装配与道路结构。用深灰地胶、红蓝喷涂划线、暗色行车道和白色方向标让场地接近实际赛场。高地重做为倒角地台、斜坡和分段护边。隧道延长入口路面，保留独立顶盖与高地连接。装配工作台改为低矮凹槽工位，中央使用参考能量机关的五向地面标记。
- 官方实物元素按 Demo 现有 8×8 棋盘重新布置。中央原有占领区和角落装配工位沿用游戏设定，斜坡与道路标线作为场地美术。 [RMUC 2026 官方手册](https://bbs-web-static.robomaster.com/1f59fe9c9d154752a5e456e1f7139d4c1777519819115/RoboMaster%202026%20University%20Championship%20Rule%20Manual%20V1.4.2%EF%BC%8820260430%EF%BC%89.pdf#page=54) · [场地模型源脚本](../godot-demo/previews/tactical_models.gd)

在 Windows 3072×1920 全屏和 1280×720 窗口检查了选中棋子、战术格、隧道遮挡画面、27 种占领组合及 12 张二维朝向与灰阶版本。规则模块 178 项断言通过，两条标准对局路线与教学回归通过。

[上一版三渲二留档](../godot-demo-2026-11-27-三渲二试版.zip) · [本版完整源项目留档](../godot-demo-2026-11-27-二维棋子与三渲二赛场.zip)

## 2026-11-27 战场与棋子三渲二试版

- 用 Godot 3D 搭建低模地台、高地、隧道、地面走线和护边，通过固定正交相机和两组方向光烘焙战场。高地用可见侧壁和投影表现高度，隧道顶盖单独输出，在棋子上方绘制。补给区、工作台和占领灯框沿用棋盘格位，三个区域各自按绿、蓝、红状态切换贴图。
- 重新搭建平衡步兵、狗腿哨兵、英雄重装的低模，分别保留双轮侧装甲、蓝色双传感器和四轮紫边侧装甲及尾部桁架。每个模型烘焙八方向透明图集，沿用移动和开火朝向、阵亡灰阶与重装装配标识，部署棋子同步更新。
- 对局继续用二维贴图绘制。地图仍按现有 8×8 格位映射，路径规划和规则代码沿用原版。模型与材质以脚本形式留在项目，旧地图和棋子贴图也一并保留。 [3D 模型源脚本](../godot-demo/previews/tactical_models.gd) · [贴图烘焙脚本](../godot-demo/previews/bake_tactical_3d.gd)

从项目根目录运行以下命令可重烘焙。第二条命令导入新生成的 PNG。

    godot --path godot-demo --script res://previews/bake_tactical_3d.gd
    godot --headless --path godot-demo --editor --import

在 Windows 3072×1920 全屏及 1280×720 窗口检查了棋子点击与战术格显示，查看了高地和隧道遮挡画面，验证三块区域的 27 种占领组合，以及三种棋子的 24 个方向和对应灰阶。178 项规则断言、两条标准对局路线与完整教学回归通过。改版前归档已解压导入，确认能进入战场。

改版前和三渲二试版的完整 Godot 源项目均已留档。解压后导入其中的 godot-demo/project.godot。 [改版前 ZIP](../godot-demo-2026-11-27-三渲二改版前.zip) · [三渲二试版 ZIP](../godot-demo-2026-11-27-三渲二试版.zip)

## 2026-11-24 步兵、哨兵和英雄棋子

- 以平衡步兵站立立绘及三视图为参考，使用内置 ImageGen 制作透明四方向棋子贴图。保留双轮、紫色装甲、绿色识别灯和后支架，缩减机械碎细节。棋盘和部署工作区均使用新素材。 [步兵棋子图集](../godot-demo/assets/robots/infantry-battle.png)
- 棋盘移动沿用结算轨迹。根据朝向调用对应的前、后、侧视图，起步与进弯加入轻微抬升、悬挂压缩和侧倾，停车时回稳。接地阴影留在棋盘平面。阵亡状态使用图集的灰阶版本。
- 第二轮在步兵下车体两侧补上外置装甲，轮缘保留可见。以同样的透视和简化尺度制作狗腿哨兵与英雄重装，分别保留蓝色双传感器和绿色双圆模块。 [哨兵棋子图集](../godot-demo/assets/robots/sentry-battle.png) · [英雄重装棋子图集](../godot-demo/assets/robots/heavy-battle.png)
- 英雄棋子按用户提供的最新版三视图重新生成，保留带紫色包边的侧装甲、带粗胎的四轮底盘、矩形炮口、绿色双圆模块与斜置尾部桁架。三视图未展示的车尾采用简化暗色后装甲和小尾灯。

在 3072×1920 全屏及 1280×720 窗口实机检查三种棋子的 12 张朝向及对应灰阶贴图。检查了逐格移动转向、起步悬挂、隧道顶盖遮挡。完整教学与两条标准对局路线回归通过。

<details>
<summary>ImageGen 提示词</summary>

Create a NEW 2x2 transparent-alpha game sprite sheet of the same original RoboMaster-style standing balance infantry robot in the two input reference images (first image: appearance/identity, second image: structure/orthographic shape). Production sprite art, deliberately designed to read at 46 pixel height. Use a clear low-poly 3D toy-like cel-shaded rendering with a 55-degree downward AXONOMETRIC camera, screen vertical must remain the shared up direction in all four frames and overhead-left key light fixed in screen space. Visible thick solid hull, angular graphite-and-lavender armor, a raised blocky camera/launcher tower with one-short compact sports-robot nose with lime light, two prominent silver-rimmed wheels, the distinct tilted rear bumper wings, a few golden pivots. Exaggerate the two big wheels, the purple trim and broad volumes; simplify dramatically to calm solid planes. Use crisp edges, gray light surfaces distinct from dark side planes, broad highlights. Remove tiny perforations, screws, chain, wiring and fine detail. Four distinct orientations of exactly the same 3D robot; all equally sized, fully shown, pivot centered within the identical four equal quadrants, with substantial CLEAR spacing from quadrant boundaries and edges. TOP LEFT: front points down screen, viewed from above front, lime-lit front clearly faces us. TOP RIGHT: the front points to the RIGHT side of the sheet and the barrel/nose points toward the right, visible wheel on the lower side, rear wing toward left. BOTTOM LEFT: front points up screen, viewed from above REAR, the raised rear wing faces viewer and turret points away. BOTTOM RIGHT: the front points to the LEFT side of the sheet, visible wheel on lower side, rear wing toward right. Do not rotate a flat image; each counts as a different rendering of one solid object. Transparent background everywhere, no cast shadow, no ground platform, no perspective background, no borders, patterns, graphics, captions or text. Square 2x2 sprite atlas.

</details>

<details>
<summary>侧装甲、哨兵及最新版英雄的 ImageGen 补充提示词</summary>

Edit the FIRST image (the existing transparent transparent 2×2 direction sprite atlas). Preserve exactly the same simplified low-poly 3D graphite-purple balance infantry robot, four cardinal views and quadrant positions, size, color, transparent alpha background, silhouette of the turret and sports wheels, front and back chassis, camera and upper-left lighting. SECOND image is a user reference for the EXTERNAL SIDE ARMOR: add big identifiable angular graphite armor plates to BOTH sides of the lower chassis, above and partially in front of the top third of the big silver-rimmed wheel. Each plate must read at 46 px sprite scale: one broad charcoal/slate polygon with clipped corners and a clearly visible purple thin lower trim, little bright bevel and no micro detail. In side views (top right facing right and bottom right facing left), show the visible full armor plate as distinct body-mounted panel just above and partly overlapping the big wheel, leave bottom two thirds of rim unmistakable. Add matching exposed side-plate edges to front and rear views. The side plate is on the chassis lower flank, separate from the existing turret cover and from the moving lower wheel. Retain same 2×2 order: down, right, up, left. Keep all versions completely separated in equal quadrants, transparent background, no shadows, no captions or extra elements. Crisp stylized 3D planes and unmistakable side armour.

哨兵使用以下图集提示词，再补绘朝北的真实后视。

Create NEW production 2x2 transparent-alpha directional game sprite sheet, same angular simplified graphite/purple cel-shaded 3D checker-piece style, fixed high 55 degree axonometric camera, lit from top-left, rendered to read at 44px. First and second images are identity references for the new depicted robot. Third image is a different robot, only look at its simplified rendering style and exact direction/quadrant layout, do not use its chassis. Show exactly one rendering of the same model fully inside each equal square quadrant, with 9% transparent padding. All four figures same scale, centered, no part touches boundary. Top left facing DOWN screen viewed from above FRONT. Top right facing RIGHT, clearly side view toward right. Bottom left facing UP, view above REAR. Bottom right facing LEFT, view above opposite side. Simplify into chunky wide armor planes, sharp bevels, cool graphite middle values, pale highlights, purple armor trim and lime accents, no individual bolts or small chains. No baked shadow, no ground, no text labels outside the vehicles, no extra objects, HUD or border.

Subject: the dog-leg sentry robot from refs. Four compact dark silver-striped mecanum wheels and distinct dark side armor, two prominent raised icy blue optical sensor bubbles on either side of upper deck, a single narrow upright rectangular turret, visible chunky suspension arms. Prioritize these blue sensor domes visible in every view, and the low square four-wheel body. This is a different silhouette from the tall two-wheel infantry reference.

Edit ONLY the bottom left cell of the first transparent 2x2 game sprite sheet. Keep the top left, top right and bottom right robot sprites as they are, fully centered and contained in their existing quadrants. In the bottom left replace the mistaken front view with a true elevated rear view of this very same sentry robot driving away toward the TOP. The nearest edge and the robot's REAR are towards the bottom of this quadrant and have a dark split shock cover and two small red tail lamps; show rearmost striped mecanum wheels larger than distant front wheels. The barrel and green gun opening point AWAY towards the TOP so cannot be seen. Show the back of the turret housing and modest glimpses of the blue sensor domes beyond it, in the same purple gunmetal anime-style mini-robot appearance. Follow chassis construction of reference 2. No floor and no shadows, no labels or grid, fully transparent background, all four sprites fully within quadrants.

英雄新版提示词使用用户这次发来的英雄三视图作为结构参考，步兵图集仅供画风参考。

Create a transparent square game sprite atlas for the HERO heavy robot from FIRST attached image. FIRST image is the only authority for the chassis and equipment: four oversized rugged tires with lime rims; very broad, elongated four-wheel dark gunmetal base with large, flat beveled dark side armor between front and rear wheels edged with bright violet, and wide front plow armor with violet lower edge; a substantial angular turret with a forward projecting short rectangular barrel and rectangular dark square bore, distinct two neon lime round discs on its upper assembly, a small blue lens on the real right side of its turret, and a rearward diagonal triangular trussed mast ending in a small dark faceted sensor with a purple band. In the first image's side view the front is LEFT and tail mast RIGHT. Preserve this topology in every view, simplify fasteners, details and wiring. SECOND image reference is ONLY visual style and quadrant layout, do NOT copy its wheel count or robot. Four balanced equal cells 2x2, consistent scale, crisp hand-painted technology anime miniature, semi-isometric low-angle overhead comparable to 40–45 degrees above ground; top left FACES DOWN (front), top right FACES RIGHT (muzzle toward right, trussed tail to left), bottom left FACES UP (rear view, muzzle away upward), bottom right FACES LEFT (muzzle points left, tail right). Direction must be readable at 48px, wheels and side armor visible. All four models fully contained and centered in their quadrant, 9 percent padding from boundaries, no guides, ground or shadows, no lettering, fully transparent background.

Edit ONLY the bottom-left sprite of this square transparent 2x2 atlas. Preserve the other three sprites in their slots as closely as possible and preserve cell boundaries, background transparency, scale and dark violet/lime design. Bottom-left is currently showing a WRONG face-on front view. Replace it with the true overhead rear view of the SAME rover pointing towards the TOP of the canvas. The nearest end of the chassis at the BOTTOM of the quadrant is the flat REAR bumper with plain dark split plates and two small red rear markers, with the rearmost wheels towards that BOTTOM edge. The trussed rear mast and purple-rimmed octagonal sensor are OVER the REAR bumper near the BOTTOM half of that sprite while the boxy barrel extends towards the TOP and away from the camera, with no visible black muzzle opening. Show the rear-facing dark turret housing below the two lime discs. This must clearly read as driving away upwards, everything fits within its quadrant. No frames, labels, ground or shadows. Transparent PNG.

</details>

## 2026-11-24 隧道接合与开火朝向

- C1 和 F8 的隧道两侧保留洞口，紧邻高地的一侧用连续的金属接合板连接高地。接合板烘焙进底图，顶盖继续在棋子之上独立绘制。
- 发射时仅播放沿弹道的后坐。已确认的攻击朝向在结算和下一阶段继续保留，下次实际移动才随行进方向转动。该记录只用于绘制。

## 隧道地块重绘

- C1、F8 参考 RoboMaster 2026 超级对抗赛规则手册图 4-34 的公路隧道剖面。将低矮门架、倒角顶盖和路面导向标线改绘为 8×8 棋盘内的东西向单格图块。 [官方手册图 4-34](https://bbs-web-static.robomaster.com/38afa6d7914345f7bb5d496692fd429b1773977681621/RoboMaster%202026%20%E6%9C%BA%E7%94%B2%E5%A4%A7%E5%B8%88%E8%B6%85%E7%BA%A7%E5%AF%B9%E6%8A%97%E8%B5%9B%E6%AF%94%E8%B5%9B%E8%A7%84%E5%88%99%E6%89%8B%E5%86%8CV1.4.0%EF%BC%8820260320%EF%BC%89.pdf#page=62)
- 路面烘焙在地图下层，顶盖独立绘制于棋子上方。单位从两侧洞口进入，经过顶盖时被遮挡，离开后重新出现。 [隧道绘制](../godot-demo/scripts/ui/tunnel_art.gd)

## 2026-11-23 灯条占领区与状态地图

- 使用内置 ImageGen 在合金地面中央加入低对比环形电路纹样。高地平台、隧道导光轨、装配台和三个占领区灯框按真实格位绘入背景。 [绘制源底图](../godot-demo/assets/arena/arena_circuit.png) · [无归属背景](../godot-demo/assets/arena/arena_baked.png)
- 中央占领区使用覆盖四格的灯框，两处高地按单格绘制。绿色表示未占领，蓝色表示我方占领，红色表示敌方占领。每区均有预渲染状态图，程序按实际归属组合完整背景。只在归属变化时更新纹理，三处共 27 种组合。战术网格和占领进度仍由界面按状态绘制。 [状态图集](../godot-demo/assets/arena/arena_ownership.png)
- 地形底图由 Godot 桌面渲染器使用 `--script res://previews/bake_arena.gd` 生成。 [绘制脚本](../godot-demo/previews/bake_arena.gd)
- 在全屏和 1280×720 窗口验证了 27 种背景组合，以及实际占领、放弃控制区后即时切换。178 项规则断言、15 回合标准自检及完整教学回归通过。

<details>
<summary>ImageGen 提示词</summary>

Edit the supplied original square top-down gunmetal blue video-game arena floor. Preserve the square 1:1 straight-down camera, outer border trim, current blue-gray palette and its lightness. In the underdecorated center add a subtle premium precision-etched printed-circuit pattern mechanically engraved into the same flat steel, with a restrained small abstract segmented circular core pattern centered at the exact center and a few short clustered circuit branches/routing lines and tiny connector dots extending outward in the north, south, east and west directions. Keep the engravings low contrast cyan-slate and slightly darker etched grooves, big enough to read at game scale, very few faint cyan accent dots; subdivisions must be curved/angular routing and NOT a tiled floor or grid. Extend a sparse secondary cluster near upper-right and lower-left open floor without making the floor busy. Keep negative space for game units all across the deck. The base floor remains flat and visually balanced. Do not add any text, digits, icons, crosses, raised structures, map boundary rectangles, square zones, grid, tiles, equipment in the middle, characters, logos, or perspective. The true square zone frames and terrain will be added later with exact grid alignment from the project's map data. Crisp clean esports techno-industrial production game asset.

</details>

## 2026-11-23 连续赛场底图与选中网格

- 使用内置 ImageGen 生成无网格蓝灰合金赛场，边缘采用管线和青色灯带。地面图片、实际高地与隧道、迷雾、棋格和占领标记各自绘制。 [赛场底图](../godot-demo/assets/arena/arena_deck.png)
- 选中棋子才显示棋格、可达格或射程。中央占领区使用环形中继标记，两处高地占领区使用双折线标记。图标在常态可见，颜色和进度条读取比赛状态。参考《明日方舟》以独立图层传达干员范围。 [明日方舟官方更新说明](https://www.arknights.global/news/2605)
- 全屏及 1280×720 窗口验证贴图、无选中与选中两种显示状态，以及 Esc 取消选中。178 项模块断言、15 回合标准对局自检和完整教学回归通过。

<details>
<summary>ImageGen 提示词</summary>

Use case: stylized-concept. Create one production-ready square ground texture for an original science-fiction robot tactics arena video game in Godot, 1:1 square, full bleed. Camera precisely vertical straight-down orthographic, zero perspective, no horizon. You are looking directly at a single continuous flat gunmetal-blue competition deck in an orbital robotics facility. The entire playable square is a smooth subtly varied neutral slate blue matte alloy surface, medium-light values (blue-gray approximately #506781 in the open deck), easy to read dark purple robot silhouettes laid over later. Clean anime-mecha environment art with refined industrial details: frame the extreme outer edges only with thin cut-in mechanical trim, occasional tiny cyan optic status lines, a little pale industrial yellow near corners, subtle machined grooves and equipment piping hugging outermost borders. The inner 90 percent must stay largely empty, seamless, uninterrupted and flat, with only subtle brushed-metal grain and very soft broad glossy lighting gradients. Understated, premium, precisely controlled cool-blue techno esport atmosphere; restrained brightness, no glow over center, dark accents restricted to perimeter. HARD constraints: absolutely no tiles, no grid, no squares or rectangles arranged in rows, no floor seams running through the arena interior, no board markings or circles, no arrows, no icons, no characters, no robots, no barriers inside, no text/letters/digits, no logos, no camera perspective. The game's terrain geometry, capture icons, units and tactical grid will all be added using code. Make the lighting spread smoothly so the whole surface reads as one large open deck.

</details>

## 2026-11-23 待部署工作区与逐发攻击

- 初始部署从空棋盘开始。右侧工作区显示三枚待部署棋子，三台全部放置后才可确认站位。可交换已部署棋子，或把棋子拖回工作区。
- 路线点保留连线和节点，移除编号。移动动画每格由 0.19 秒调整到 0.23 秒。确认攻击参数后棋子朝向目标格，攻击预览使用独立的视觉朝向。
- 结算按每发实际弹丸的顺序播放。双方统一使用荧光绿小弹丸和白色大弹丸，每发保留独立轨迹及命中状态。
- 没有存活我方单位能在当前格用现有金币购买弹丸时，直接进入移动。采购教学保留原流程。

## 2026-11-23 拖放站位与画线路线

- 从棋盘上直接拖动单位设置初始站位。按住时高亮合法落点，松手时才写入站位。合法交换、阵营镜像及工作台限制沿用原规则。
- 开局哨兵、回合移动和教学共用画线操作。从棋子开始画，或从路线末端续画。连续输入依序检查跨过的相邻格，沿原路线往回划可撤步。确认移动时才结算。按 Esc 或在触摸取消时恢复本次手势开始前的路线。
- 鼠标与单指触控共用棋格校验。验证包括全屏和 1280×720 窗口，以及 Godot 原生触摸事件的自动化回归。

## 2026-11-23 赛场顶部计分与我方状态

- 正式对局在棋盘正上方显示蓝红双方控制度，阶段与回合居中。步兵、哨兵、重装三张状态卡紧贴棋盘上缘，显示立绘、血量、弹药、热量、功率及关键状态。选中单位的卡片以金边高亮，低血量以橙色血条提示，阵亡时压暗立绘并显示复活等待。
- 参考 RoboMaster 高校联盟赛选手端的计分板和机器人状态栏。沿用项目自己的棋盘操作和立绘，控制区进度仍可在对应格位查看。 [RoboMaster 官方赛事资料](https://www.robomaster.com/zh-CN/resource/download/competition)
- 全屏与 1280×720 窗口实机验证顶部信息、棋格点击、选靶和攻防确认。170 项规则断言、15 回合标准自检及完整教学回归通过。

## 2026-11-23 灰阶阵亡棋子与目标侧攻击面板

- 阵亡后保留兵种棋子和所在格，使用缓存的灰阶贴图。正式对局悬停可看阵亡或复活状态。
- 构型详情保留一张立绘。生命、功率、移动、射程、弹量和热量等数值分别用条状栏展示，构型、底盘和发射机构变更时同步更新。原始三视图继续作为棋子俯视图的素材。
- 正式对局点攻击后，准星跟随鼠标，射程外使用暗红色。选靶后准星停在目标格，出现加一发、加五发和确认三个按钮，弹量受现有容量限制。确认参数才生成弧线箭头，回合确认时才结算消耗。Esc 可取消未确认的新参数。

## 2026-11-23 精简正式对局界面

- 棋盘居中放大。常态只显示棋盘、阶段名和少量图标，战报与比分按需打开。血量和弹量数字在选中或悬停时显示，占领进度移到对应地块。教学继续显示完整说明。
- 移动阶段在棋盘上用不同颜色显示步兵、重装及哨兵自定义路线。跨越段用金线标识，撤步与确认使用棋盘外的图标。
- 攻防阶段点击我方单位打开操作环。准星进入选靶，盾牌切换规避，选靶成功后出现弹量和撤销控件。哨兵的两项操作置灰，由 AI 执行。重装装配条件满足时显示装配图标。可按 Esc 退出瞄准，或按 Enter 确认当前阶段。交互参考《博德之门 3》的径向动作菜单。 [Larian 更新说明](https://forums.larian.com/ubbthreads.php?Number=892187&ubb=showflat)

旧版项目已留档，解压后使用 Godot 打开其中的 `godot-demo/project.godot`。 [改版前 ZIP](../godot-demo-2026-11-23-pre-compact-hud.zip)

在全屏和 1280×720 窗口实测路线规划、单位选择、选靶、调弹、规避、战报与确认。170 项规则断言、15 回合标准自检和完整教学回归均通过。

## 2026-11-23 透明机体、棋盘对比与对局动画

- 备战立绘、三视图和棋子切到透明背景。去除纸底及立绘原有的浅灰地面阴影，保留原始 PNG。素材首次显示时异步读取，处理完成后淡入，同一局内及返回界面时复用已生成的纹理。 [素材加载与处理](../godot-demo/scripts/ui/robot_textures.gd)
- 普通格提亮为蓝灰，高地保留高亮台面，隧道保留凹槽和导引灯。棋子加深底座、提高红蓝轮廓亮度，并增加朝向标记。 [赛场与单位绘制](../godot-demo/scripts/ui/arena_art.gd)
- 逐格播放已结算的移动，在转弯处平滑旋转，停车后保持末段朝向。跨越失败时只播放到停下的格子。有迷雾的对局只回放移动前后都完整可见的敌方路线。开火增加转向、后坐和曳光，实际命中才播放冲击环与火花。 [移动回放](../godot-demo/scripts/ui/battle_motion.gd) · [对局绘制](../godot-demo/scripts/ui/view.gd)
- 重装棋子使用金色锁、蓝色闪电、绿色对勾显示待装配、已装配待激活和就绪。标准对局的指令栏同步显示文字，教学装配失败时保留锁图标，成功时切换为对勾并播放提示动画。

在 Windows 全屏和 1280×720 窗口运行实机验证，覆盖三机立绘加载、逐格转向、跨越失败、迷雾下的路线保护、装配切换和命中特效。170 项模块断言、15 回合标准自检、完整教学及两条标准备战路径通过。

## 2026-11-23 全屏优先的赛场美术样片

局前总览使用步兵平衡、狗腿哨兵和英雄机器人的原始立绘，单机配置页补充相应三视图。棋盘从三视图取俯视区域，保留红蓝阵营环和原有状态信息。重装槽位暂用英雄外观，步兵与哨兵暂以各自参考构型展示，局前选择仍按原规则应用。

赛场沿用 8×8 格位。高地用连续钢板台面和暗侧壁表现抬升，隧道用横梁、深色通道和导引灯表现深度。中央四格共用一组外角标记，C4 与 F5 各自保留独立控制标记，补给区与工作台有独立图形。地形底层与迷雾、可达格、射程及单位状态分层绘制。 [赛场美术实现](../godot-demo/scripts/ui/arena_art.gd) · [RoboMaster 官方场地图纸](https://bbs.robomaster.com/article/1970956?source=1)

后续主要 UI 和美术以全屏放大为设计基准，同时复查较小窗口。首版查看了备战和移动阶段的 Windows 全屏画面，以及 1280×720 窗口下的地图。170 项模块断言、15 回合自检和完整教学回归均通过。

## 2026-11-23 全屏切换与桌面显示适配

主菜单加入「全屏显示 · F11」，进入后按钮变为「退出全屏 · F11」。在备战、教学和对局中也可用 F11 切换。全屏覆盖游戏所在屏幕，退出时恢复之前的窗口模式。Godot 保持 1180×760 的逻辑画布，按显示区域等比缩放并居中，宽屏或超宽屏的多余区域留边。 [窗口设置](../godot-demo/project.godot) · [界面按钮](../godot-demo/scripts/ui/view.gd) · [输入处理](../godot-demo/scripts/game.gd)

- 在 3072×1920 的本机屏幕上实测进入全屏和通过 F11 退出，恢复到原先的 1180×760 窗口。
- 使用 Windows 上的 Godot 4.7.2 逐一调整客户区到 1280×720、1366×768、1920×1080、1920×1200、2560×1440、3440×1440 和 3840×2160。各尺寸均验证主菜单入口、备战卡和对局棋格的点击映射。
- 查看了 1280×720、1920×1200 和 3440×1440 下的实机界面截图。棋盘、计分卡、右侧指令栏及底部控制区进度完整显示。4K 以窗口客户区验证，使用的是同一台 Windows 设备。
- 170 项规则断言、15 回合标准对局自检及完整教学回归通过。教学回归同时覆盖哨兵 AI 和自定义路线两条完整标准对局路径。

## 2026-11-23 命中反馈样片

使用 KapowFX 的火花与冲击环制作蓝白命中效果，在 76 像素逻辑棋格内独立预览。验证播放、重播、自动清理以及 Windows Compatibility 渲染。样片可通过 Godot 的「运行当前场景」打开。 [特效场景](../godot-demo/assets/vfx/hit_impact.tscn) · [预览场景](../godot-demo/previews/hit_impact_preview.tscn)

## 2026-11-23 局前准备和对局视觉

标准对局与教学 3V3 采用三机总览，点击单位后左侧配置、中央临时黑影、右侧实时属性。切换单位保留草稿，哨兵路线可在独立棋盘中绘制、撤销或取消。确认出战统一应用构型。主菜单、教学和对局采用深色科技风，双方计分卡和棋子以红蓝区分。已核对构型、移动和终局预览，并完成两条备战路径的全场回归。 [基线验收与原始记录](迭代记录.md)

## 2026-11-22 棋盘与战报

标准棋盘从 512×512 扩大到 608×608 逻辑像素，点击区域、路线、射程和曳光同步放大。占领进度放到棋盘下方，右栏可在当前指令与分页战报之间切换。 [原始记录](迭代记录.md)
