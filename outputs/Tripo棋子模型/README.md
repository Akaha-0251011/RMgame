# Tripo 棋子模型

2026 年 12 月 2 日从 Tripo Studio 导出 7 款标准版和 6 款局内简化版。生成使用 H2.5，关闭纹理，每款 15 积分，合计 195 积分。账户剩余 5 积分。标准版用各构型立绘或三视图裁出的单视图，简化版用局内图集的单方向参考。 [Blender 双角度预览](双角度预览.png)

| 棋子 | 标准版 GLB | 局内简化版 GLB |
| --- | --- | --- |
| 步兵过洞 | [模型](原始GLB/infantry-tunnel.glb) | [模型](原始GLB/board-infantry-tunnel.glb) |
| 步兵平衡 | [模型](原始GLB/infantry-balance.glb) | [模型](原始GLB/board-infantry-balance.glb) |
| 步兵狗腿 | [模型](原始GLB/infantry-dogleg.glb) | [模型](原始GLB/board-infantry-dogleg.glb) |
| 哨兵过洞 | [模型](原始GLB/sentry-tunnel.glb) | [模型](原始GLB/board-sentry-tunnel.glb) |
| 哨兵狗腿 | [模型](原始GLB/sentry-dogleg.glb) | [模型](原始GLB/board-sentry-dogleg.glb) |
| 英雄 | [模型](原始GLB/hero.glb) | [模型](原始GLB/board-hero.glb) |
| 工程 | [模型](原始GLB/engineer.glb) | — |

13 份 GLB 均通过文件结构检查和 Blender 导入，各由一个网格节点组成。每款约 50 万个三角面。按连通部件检查，10 款只有一个连通网格，其余 3 款的主体也有约 48 万至 50 万面。单视图未覆盖的一侧和机械接缝为软件推断。后续动画制作仍需沿车轮、车体、云台或机械臂的接缝拆件，设置各部件旋转原点。局内简化版体现参考图的外观简化，网格仍待减面。
