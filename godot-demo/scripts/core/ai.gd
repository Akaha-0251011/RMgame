extends RefCounted
# AI：索敌、推进、规避判断、宣布火力、自动采购。
# 只写单位字段并返回日志；不碰回合阶段、控制度、UI。
# 注意：本模块内部调用 randf()，调用顺序参与随机序列，改动会影响同种子复现。

const Board := preload("res://scripts/core/board.gd")
const Units := preload("res://scripts/core/units.gd")
const Combat := preload("res://scripts/core/combat.gd")
const Movement := preload("res://scripts/core/movement.gd")
const Economy := preload("res://scripts/core/economy.gd")
const RoundRules := preload("res://scripts/core/round_rules.gd")
const Resolver := preload("res://scripts/core/resolver.gd")
const Vision := preload("res://scripts/core/vision.gd")

static func nearest_enemy(units: Array, u: Dictionary) -> int:
	var best := -1
	var bd := 999
	for i in units.size():
		var e: Dictionary = units[i]
		if not e["alive"] or e["side"] == u["side"]:
			continue
		var d: int = absi(e["cell"].x - u["cell"].x) + absi(e["cell"].y - u["cell"].y)
		if d < bd:
			bd = d
			best = i
	return best

static func move_side(units: Array, side: String, st: Dictionary, step_limit: int = 3, unit_type: String = "", on_step: Callable = Callable()) -> Array:
	var lines := []
	for u in Units.alive_of(units, side):
		if not unit_type.is_empty() and u["type"] != unit_type:
			continue
		var budget := mini(Movement.budget_left(u, st), step_limit)
		for step in budget:
			var nx := _next_step(units, u)
			if nx == u["cell"]:
				break
			if not Movement.advance(units, u, nx, st, lines, null, on_step):
				break
			var returning_weak: bool = u["weak"] and Board.on_supply(side, nx)
			RoundRules.activate_supply(u)
			if returning_weak:
				break
	return lines

static func _next_step(units: Array, unit: Dictionary) -> Vector2i:
	var origin: Vector2i = unit["cell"]
	if unit["weak"] or (unit["type"] != "sentry" and unit["ammo"] == 0):
		if Board.on_supply(unit["side"], origin):
			return origin
		var supply := Board.SUPPLY_ALLY if unit["side"] == "ally" else Board.SUPPLY_ENEMY
		var goals := []
		for id in supply:
			var cell := Board.cell(id)
			if Movement.can_stand(units, unit, cell):
				goals.append(cell)
		return Movement.step_toward(units, unit, goals)
	if unit.get("assembly") == "unassembled":
		return Movement.step_toward(units, unit, [Units.own_workbench(unit)])
	var index := nearest_enemy(units, unit)
	if index == -1:
		return origin
	var target: Vector2i = units[index]["cell"]
	var delta := target - origin
	if absi(delta.x) + absi(delta.y) <= 1:
		return origin
	return Movement.step_toward(units, unit, [target])

static func declare_side(units: Array, side: String, st: Dictionary, unit_type: String = "", shot_limit: int = -1) -> Array:
	var lines := []
	for u in Units.alive_of(units, side):
		if not unit_type.is_empty() and u["type"] != unit_type:
			continue
		if Units.assemble(u):
			lines.append("%s 完成装配，下回合可发射激活弹" % u["name"])
			continue
		if u["declared"] == "assemble":
			continue
		if u["hp"] < u["max_hp"] * 0.35 and u["power"] >= 30 and randf() < 0.5:
			u["evading"] = true
			u["power"] = int(u["power"]) - int(st["evadeCost"])
			u["declared"] = "evade"
			lines.append("%s 进入规避（功率 −%d）" % [u["name"], int(st["evadeCost"])])
			continue
		if Combat.shot_capacity(u, st) == 0:
			lines.append("%s 无法开火（热量/弹药/禁火）" % u["name"])
			continue
		var target := Resolver.pick_target(units, u)
		if target == -1:
			if u.get("assembly") == "pending":
				u["target_cell"] = Units.own_workbench(u) if Vision.in_range(u, Units.own_workbench(u)) else u["cell"]
				Combat.declare(u, st, 1)
				lines.append("%s 宣布发射激活弹" % u["name"])
				continue
			lines.append("%s 未发现射程内的可见目标" % u["name"])
			continue
		u["target_cell"] = units[target]["cell"]
		var n := Combat.declare(u, st, shot_limit)
		lines.append("%s 宣布发射 %d 发（热量 %d/%d）" % [u["name"], n, u["heat"], u["heat_max"]])
	return lines

# 自动采购：按兵种补到至少两轮弹量，整包购买。
static func buy(units: Array, side: String, gold: int, st: Dictionary) -> int:
	for u in Units.alive_of(units, side):
		if not Economy.can_buy_ammo(u):
			continue
		var kind := Economy.ammo_kind(u)
		var cost := Economy.base_price(kind, st)
		while gold >= cost and int(u["ammo"]) < int(u["shots"]) * 2:
			gold -= cost
			u["ammo"] = int(u["ammo"]) + Economy.pack_size(kind)
	return gold
