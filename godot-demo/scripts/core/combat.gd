extends RefCounted
# 战斗数学：闪避、命中、单发伤害、可发弹数。
# 只读 settings 与单位字段，不写状态（declare 除外，它只改发射者的弹药/热量）。

const Board := preload("res://scripts/core/board.gd")

static func dodge_of(target: Dictionary, st: Dictionary) -> float:
	var dodge: float = st["baseDodge"]
	if target["evading"]:
		dodge += float(st["evadeDodge"])
	dodge += int(target["power"]) * float(st["powerDodge"])
	return clampf(dodge, 0.0, 0.95)

static func hit_chance(shooter: Dictionary, target: Dictionary, st: Dictionary) -> float:
	var base: float = st["baseHit"]
	var chance: float = base / 100.0 * (1.0 - dodge_of(target, st))
	return clampf(chance, 0.02, 0.98)

static func pellet_damage(shooter: Dictionary, target: Dictionary, st: Dictionary) -> int:
	var raw: int = shooter["dmg"]
	if target["def_buff"] > 0:
		raw = int(ceil(raw * float(st["defBuffMul"])))
	return raw

static func effective_hit(shooter: Dictionary, target: Dictionary, st: Dictionary) -> float:
	var distance := Board.distance(shooter["cell"], target["cell"])
	var chance := hit_chance(shooter, target, st) * pow(0.8, maxi(0, distance - 1))
	return chance if Board.los_clear(shooter["cell"], target["cell"]) else chance * 0.7

static func cooling_of(unit: Dictionary, st: Dictionary) -> int:
	var cooling: int = unit["cooling"]
	return roundi(cooling * float(st["heatBuffMul"])) if unit["heat_buff"] > 0 else cooling

# 本回合最多能打几发：受「单回合发弹上限 / 弹药 / 剩余热量」三重限制
static func shot_capacity(u: Dictionary, st: Dictionary) -> int:
	if u["overheat"] > 0 or not u["alive"] or u["no_fire"] or u["weak"] or u["declared"] == "assemble":
		return 0
	var room: int = int(u["heat_max"]) - int(u["heat"])
	var limit := 1 if u.get("assembly") == "pending" else int(u["shots"])
	return maxi(0, mini(mini(limit, int(u["ammo"])), room))

# 宣布开火：扣弹、加热、记录 fired；返回实际发数
static func declare(u: Dictionary, st: Dictionary, requested: int = -1) -> int:
	var capacity := shot_capacity(u, st)
	var n := capacity if requested == -1 else clampi(requested, 0, capacity)
	if n <= 0:
		u["declared"] = "none"
		return 0
	u["ammo"] = int(u["ammo"]) - n
	u["heat"] = int(u["heat"]) + n
	u["fired"] = n
	u["declared"] = "attack"
	return n
