extends RefCounted
# 静态数据：兵种数值表、构型名、开局布局。
# 改数值/加兵种只动这里；流程与 UI 通过 Units.make() 读取。

const STATS := {
	"infantry": {"name": "步兵", "hp": 300, "dmg": 20, "shots": 10, "moves": 3, "heat": 30, "cooling": 5, "ammo": 8, "glyph": "步"},
	"sentry": {"name": "哨兵", "hp": 400, "dmg": 20, "shots": 12, "moves": 3, "heat": 18, "cooling": 8, "ammo": 60, "tunnel_shot_bonus": 2, "glyph": "哨"},
	"heavy": {"name": "重装", "hp": 450, "dmg": 200, "shots": 2, "moves": 2, "heat": 3, "cooling": 1, "ammo": 2, "glyph": "重"},
}

const SPEC_NAMES := {
	"tunnel": "过洞",
	"dogleg": "狗腿",
	"balance": "平衡",
	"none": "重装",
}
const INFANTRY_SPECS := ["tunnel", "dogleg", "balance"]
const SENTRY_SPECS := ["tunnel", "dogleg"]
const SPEC_TERRAIN_LABELS := {"tunnel": "可进隧道", "dogleg": "可上高地", "balance": "可上高地"}

const INFANTRY_TERRAIN_TRAITS := {
	"balance": {"hit_delta": -6.0, "evade_delta": -0.08, "move_thresholds": [40, 75, 92]},
	"dogleg": {"hit_delta": 6.0},
}

static func infantry_terrain_traits(unit: Dictionary) -> Dictionary:
	if unit["type"] != "infantry":
		return {}
	return INFANTRY_TERRAIN_TRAITS.get(unit.get("spec", ""), {})

const DEFAULT_INFANTRY_CHASSIS := "health"
const DEFAULT_INFANTRY_LAUNCHER := "cooling"
const INFANTRY_CHASSIS := {
	"health": {"name": "血量优先", "hp": 350, "power_max": 85, "power_regen": 9},
	"power": {"name": "功率优先", "hp": 300, "power_max": 100, "power_regen": 16},
}
const INFANTRY_LAUNCHER := {
	"burst": {"name": "爆发优先", "heat_max": 16, "cooling": 4, "shots": 12},
	"cooling": {"name": "冷却优先", "heat_max": 12, "cooling": 6, "shots": 9},
}

# 我方开局站位，敌方站位由单位工厂旋转 180 度生成。
const START_UNITS := [
	{"type": "infantry", "cell": "B1"},
	{"type": "sentry", "cell": "A2"},
	{"type": "heavy", "cell": "B2"},
]

static func spec_name(s: String) -> String:
	return SPEC_NAMES.get(s, s)

static func glyph(type: String) -> String:
	return STATS[type]["glyph"]

static func attack_range(type: String) -> int:
	return 6 if type == "heavy" else 4
