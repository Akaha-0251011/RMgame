extends RefCounted

const SIZE := Vector2i(12, 8)
const START := Vector2i(2, 1)
const EVENT := Vector2i(8, 4)
const HIGH := Vector2i(5, 4)
const TUNNEL := Vector2i(6, 4)
const INITIAL_MOVES := ["advance", "sprint", "advance", "sprint", "advance", "cross"]
const INITIAL_ACTIONS := ["shot", "shot", "shot", "aim", "guard", "evade", "ready", "burst"]
const GUARD_ACTIONS := ["shot", "guard", "cover", "watch", "shot", "evade", "guard", "cover"]
const REWARDS := ["burst", "guard", "sprint"]
const CARDS := {
	"cover": {"label": "援护", "kind": "cover", "offsets": [2], "cost": 15, "detail": "速度 +2 · 功率 15 · 接下一次合规单体攻击"},
	"taunt": {"label": "挑衅", "kind": "taunt", "offsets": [1], "cost": 15, "detail": "速度 +1 · 功率 15 · 迁移指定敌人的后续单体攻击"},
	"watch": {"label": "警戒射击", "kind": "attack", "offsets": [0], "damage": 20, "ammo": 1, "detail": "速度 0 · 伤害 20 · 弹丸 1"},
	"advance": {"label": "标准推进", "kind": "move", "steps": 1, "cost": 0, "detail": "普通移动 1 格"},
	"sprint": {"label": "快速转线", "kind": "move", "steps": 2, "cost": 0, "detail": "普通移动最多 2 格"},
	"cross": {"label": "地形跨越", "kind": "move", "steps": 2, "cost": 20, "detail": "特殊移动 2 格 · 功率 20"},
	"shot": {"label": "短点射", "kind": "attack", "offsets": [1], "damage": 20, "ammo": 1, "detail": "速度 +1 · 伤害 20 · 弹丸 1"},
	"aim": {"label": "瞄准射击", "kind": "attack", "offsets": [-1], "damage": 40, "ammo": 2, "detail": "速度 −1 · 伤害 40 · 弹丸 2"},
	"burst": {"label": "双段射击", "kind": "attack", "offsets": [0, -2], "damage": 20, "ammo": 1, "detail": "两项攻击 · 各伤害 20／耗弹 1"},
	"guard": {"label": "举盾", "kind": "guard", "offsets": [2], "cost": 20, "value": 40, "detail": "速度 +2 · 格挡 40 · 功率 20"},
	"evade": {"label": "规避", "kind": "evade", "offsets": [2], "cost": 25, "value": 30, "detail": "速度 +2 · 闪避 30 · 功率 25"},
	"ready": {"label": "整备", "kind": "ready", "offsets": [0], "cost": 10, "detail": "下回合多抽 1 张行为卡 · 功率 10"},
	"cool": {"label": "散热整备", "kind": "cool", "offsets": [0], "cost": 10, "detail": "热量 −1 · 功率 10"},
}
const HOSTILES := [
	{"label": "巡逻步兵", "hp": 60, "cell": Vector2i(4, 1), "lock": 2, "reach": 4, "gold": 6, "die": 3, "art": "infantry-dogleg", "cycle": ["rest", "shot", "patrol"], "shot": 25},
	{"label": "区域压制机", "hp": 60, "cell": Vector2i(7, 1), "lock": 2, "reach": 3, "gold": 6, "die": 3, "art": "sentry", "cycle": ["area", "rest"], "area": 35},
	{"label": "精英守卫", "hp": 120, "cell": Vector2i(7, 5), "lock": 2, "reach": 4, "gold": 10, "die": 2, "art": "heavy", "cycle": ["guard", "shot"], "shot": 55},
	{"label": "楼层首领", "hp": 180, "cell": Vector2i(11, 1), "lock": 3, "reach": 4, "gold": 14, "die": 4, "art": "heavy", "cycle": ["shot", "area", "rest"], "shot": 45, "area": 55},
]

static func coord(cell: Vector2i) -> String:
	return "%s%d" % [char(65 + cell.x), cell.y + 1]

static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

