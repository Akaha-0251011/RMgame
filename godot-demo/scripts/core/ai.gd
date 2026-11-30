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
const Orders := preload("res://scripts/core/orders.gd")

const LEVELS := {"rookie": "入门", "standard": "标准", "veteran": "进阶"}
const LEVEL_HINTS := {"rookie": "推进慢 · 短点射", "standard": "争夺据点 · 常规火力", "veteran": "择优集火 · 控热规避"}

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

static func move_side(units: Array, side: String, st: Dictionary, step_limit: int = 4, unit_type: String = "", on_step: Callable = Callable(), level: String = "") -> Array:
	var lines := []
	for u in Units.alive_of(units, side):
		if not unit_type.is_empty() and u["type"] != unit_type:
			continue
		var budget := mini(Movement.budget_left(u, st), 1 if level == "rookie" else step_limit)
		for step in budget:
			var nx := _next_step(units, u, level, st)
			if nx == u["cell"]:
				break
			if not Movement.advance(units, u, nx, st, lines, null, on_step):
				break
			var returning_weak: bool = u["weak"] and Board.on_supply(side, nx)
			RoundRules.activate_supply(u)
			if returning_weak:
				break
	return lines

static func _next_step(units: Array, unit: Dictionary, level: String = "", st: Dictionary = {}) -> Vector2i:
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
	if not level.is_empty():
		return _battle_step(units, unit, level, st)
	var index := nearest_enemy(units, unit)
	if index == -1:
		return origin
	var target: Vector2i = units[index]["cell"]
	var delta := target - origin
	if absi(delta.x) + absi(delta.y) <= 1:
		return origin
	return Movement.step_toward(units, unit, [target])

static func _battle_step(units: Array, unit: Dictionary, level: String, st: Dictionary) -> Vector2i:
	var origin: Vector2i = unit["cell"]
	var visible := Vision.visible_cells(units, unit["side"])
	if Board.is_capture(origin):
		return origin
	if level == "veteran" and Combat.shot_capacity(unit, st) > 0:
		var target := _veteran_target(units, unit, visible, st)
		if target != -1 and Combat.effective_hit(unit, units[target], st) >= 0.38:
			return origin
	var goals := []
	for zone in Board.CAPTURE_ZONES:
		if level == "veteran" and units.any(func(ally: Dictionary) -> bool:
				return ally["side"] == unit["side"] and ally["alive"] and not ally["weak"] and Board.capture_zone(ally["cell"]) == zone):
			continue
		for id in Board.CAPTURE_ZONES[zone]:
			var cell := Board.cell(id)
			if Movement.can_stand(units, unit, cell):
				goals.append(cell)
	var objective_step := Movement.step_toward(units, unit, goals)
	if level == "veteran" and objective_step != origin:
		return objective_step
	if level != "rookie":
		# 有敌人时，缩短交火距离；看不到目标时，继续争点。
		var known := units.filter(func(other: Dictionary) -> bool: return visible.has(other["cell"]))
		var target := nearest_enemy(known, unit)
		if target != -1 and (Board.distance(origin, known[target]["cell"]) > 1):
			var step := Movement.step_toward(units, unit, [known[target]["cell"]])
			if step != origin:
				return step
	return objective_step

static func _veteran_target(units: Array, shooter: Dictionary, visible: Dictionary, st: Dictionary) -> int:
	var best := -1
	var best_score := -1.0
	for index in units.size():
		var target: Dictionary = units[index]
		if not Orders.valid_target(shooter, target) or not visible.has(target["cell"]):
			continue
		var chance := Combat.effective_hit(shooter, target, st)
		var score := chance * Combat.pellet_damage(shooter, target, st)
		if Board.is_capture(target["cell"]):
			score *= 1.25
		if target["hp"] <= Combat.shot_capacity(shooter, st) * chance * Combat.pellet_damage(shooter, target, st):
			score *= 1.5
		if score > best_score:
			best = index
			best_score = score
	return best

static func declare_side(units: Array, side: String, st: Dictionary, unit_type: String = "", shot_limit: int = -1, level: String = "") -> Array:
	var lines := []
	for u in Units.alive_of(units, side):
		if not unit_type.is_empty() and u["type"] != unit_type:
			continue
		if Units.assemble(u):
			lines.append("%s 完成装配，下回合可发射激活弹" % u["name"])
			continue
		if u["declared"] == "assemble":
			continue
		var target := _veteran_target(units, u, Vision.visible_cells(units, side), st) if level == "veteran" else Resolver.pick_target(units, u)
		var evading := false
		if Orders.can_evade(u, st) and level != "rookie":
			if level == "veteran":
				evading = target != -1 and _veteran_evades(u, units[target], st)
			else:
				evading = u["hp"] < u["max_hp"] * 0.35 and randf() < 0.5
		if evading:
			u["evading"] = true
			u["power"] = int(u["power"]) - int(st["evadeCost"])
			lines.append("%s 进入规避（功率 −%d）" % [u["name"], int(st["evadeCost"])])
			if level != "veteran" or target == -1 or Combat.shot_capacity(u, st) == 0:
				u["declared"] = "evade"
				continue
		if Combat.shot_capacity(u, st) == 0:
			lines.append("%s 无法开火（热量/弹药/禁火）" % u["name"])
			continue
		if target == -1:
			if u.get("assembly") == "pending":
				u["target_cell"] = Units.own_workbench(u) if Vision.in_range(u, Units.own_workbench(u)) else u["cell"]
				Combat.declare(u, st, 1)
				lines.append("%s 宣布发射激活弹" % u["name"])
				continue
			lines.append("%s 未发现射程内的可见目标" % u["name"])
			continue
		u["target_cell"] = units[target]["cell"]
		var limit := shot_limit
		var capacity := Combat.shot_capacity(u, st)
		if level == "rookie":
			limit = ceili(capacity * 0.45)
		elif level == "veteran" and capacity > 0 and u["heat"] + capacity == u["heat_max"]:
			var victim: Dictionary = units[target]
			var expected := Combat.effective_hit(u, victim, st) * Combat.pellet_damage(u, victim, st) * capacity
			if expected < victim["hp"]:
				limit = capacity - 1
		if shot_limit >= 0 and limit >= 0:
			limit = mini(limit, shot_limit)
		if Combat.has_sentry_tunnel_cooling(u) and u["ammo"] > capacity and u["heat"] + capacity == u["heat_max"]:
			# 留一格热量避免过热停火，下一轮可用增强冷却后的容量。
			limit = mini(capacity - 1, limit) if limit >= 0 else capacity - 1
		if limit == 0:
			u.erase("target_cell")
			if u["evading"]:
				u["declared"] = "evade"
			continue
		var n := Combat.declare(u, st, limit)
		lines.append("%s 宣布发射 %d 发（热量 %d/%d）" % [u["name"], n, u["heat"], u["heat_max"]])
	return lines

static func _veteran_evades(unit: Dictionary, target: Dictionary, st: Dictionary) -> bool:
	if not Vision.in_range(target, unit["cell"]) or target["ammo"] == 0 or target["overheat"] > 0:
		return false
	var recovery := Units.power_recovery(unit, st)
	var next_power := mini(Units.power_cap(unit), unit["power"] + recovery)
	var spent_power := mini(Units.power_cap(unit), unit["power"] - int(st["evadeCost"]) + recovery)
	var preview := {"type": unit["type"], "spec": unit.get("spec", ""), "power": next_power}
	var normal_moves := Movement.move_budget(preview, st)
	preview["power"] = spent_power
	var guarded_moves := Movement.move_budget(preview, st)
	return (Board.is_capture(unit["cell"]) or normal_moves == guarded_moves) and unit["hp"] <= unit["max_hp"] * 0.7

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
