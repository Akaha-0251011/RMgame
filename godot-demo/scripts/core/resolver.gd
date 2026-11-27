extends RefCounted
# 双方先锁定射击目标格，再按队列交替处理单发弹丸。

const Board := preload("res://scripts/core/board.gd")
const Combat := preload("res://scripts/core/combat.gd")
const Vision := preload("res://scripts/core/vision.gd")
const Units := preload("res://scripts/core/units.gd")
const Economy := preload("res://scripts/core/economy.gd")

# ctx: {units, settings, round_no, ctl:{ally,enemy}, damage:{ally,enemy}, tracers:Array}
static func resolve(ctx: Dictionary) -> Array:
	var units: Array = ctx["units"]
	var ctl: Dictionary = ctx["ctl"]
	var queues := {"ally": [], "enemy": []}
	var plans := []
	for u in units:
		if not u["alive"] or u["fired"] <= 0:
			continue
		var cell: Vector2i = u.get("target_cell", Vector2i(-1, -1))
		if not Board.in_board(cell):
			var target_index := pick_target(units, u)
			if target_index == -1:
				continue
			cell = units[target_index]["cell"]
		if not Vision.in_range(u, cell):
			continue
		var plan := {
			"shooter": u, "cell": cell, "wasted": false,
			"shots": 0, "hits": 0, "damage": 0, "kills": 0, "control_cost": 0,
			"empty_at_start": _target_at(ctx, cell, u["side"], false).is_empty(),
		}
		plans.append(plan)
		for pellet in int(u["fired"]):
			queues[u["side"]].append(plan)

	var ally_total: int = queues["ally"].size()
	var enemy_total: int = queues["enemy"].size()
	var lines := []
	if ally_total + enemy_total == 0:
		lines.append("本回合无人开火")
	else:
		var side := "ally" if ally_total > enemy_total else "enemy"
		if ally_total == enemy_total and _roll(ctx) < 0.5:
			side = "ally"
		lines.append("结算：我方 %d 发，敌方 %d 发，%s先手" % [
			ally_total, enemy_total, "我方" if side == "ally" else "敌方",
		])
		while ctl["ally"] > 0 and ctl["enemy"] > 0:
			if queues[side].is_empty():
				side = "enemy" if side == "ally" else "ally"
				if queues[side].is_empty():
					break
			var plan: Dictionary = queues[side].pop_front()
			_fire_pellet(plan, ctx)
			side = "enemy" if side == "ally" else "ally"

	for plan in plans:
		var u: Dictionary = plan["shooter"]
		if plan.get("activated", false):
			_report(ctx, lines, u, "%s 首发有效，发射机构已激活（血量上限 450）" % u["id"])
		_report(ctx, lines, u, "%s → %s：%d/%d 发 %d 中，%d 伤害%s" % [
			u["id"], Board.cid(plan["cell"]), plan["shots"], u["fired"],
			plan["hits"], plan["damage"], "，击毁 %d 台（受击方控制度 −%d）" % [plan["kills"], plan["control_cost"]] if plan["kills"] > 0 else "",
		])
		if plan["empty_at_start"] and plan["shots"] > 0:
			_report(ctx, lines, u, "%s → %s：该格无可受击单位" % [u["id"], Board.cid(plan["cell"])])
		var unused: int = u["fired"] - plan["shots"]
		if unused > 0:
			var reason := "对局已结束"
			if plan["wasted"]:
				reason = "目标已失效"
			elif not u["alive"]:
				reason = "发射者已阵亡"
			_report(ctx, lines, u, "%s → %s：%s，余下 %d 发作废且不退弹" % [
				u["id"], Board.cid(plan["cell"]), reason, unused,
			])
	for u in units:
		u["fired"] = 0
		u.erase("target_cell")
	return lines

static func _report(ctx: Dictionary, lines: Array, shooter: Dictionary, line: String) -> void:
	lines.append(line)
	if shooter["side"] == "enemy" and ctx.has("private_lines"):
		ctx["private_lines"].append(line)

static func _roll(ctx: Dictionary) -> float:
	var rng: RandomNumberGenerator = ctx.get("rng")
	return rng.randf() if rng != null else randf()

static func _fire_pellet(plan: Dictionary, ctx: Dictionary) -> void:
	var u: Dictionary = plan["shooter"]
	if not u["alive"] or plan["wasted"]:
		return
	var side: String = u["side"]
	var target := _target_at(ctx, plan["cell"], side)
	if target.is_empty() and not plan["empty_at_start"]:
		plan["wasted"] = true
		return
	var trace := {
		"from": u["cell"], "to": plan["cell"], "side": side, "unit_id": u["id"],
		"ammo_kind": Economy.ammo_kind(u), "t": 0.0, "hit": false,
	}
	ctx["tracers"].append(trace)
	plan["shots"] += 1
	if Units.activate_launcher(u):
		plan["activated"] = true
	if target.is_empty():
		return
	if _roll(ctx) >= Combat.effective_hit(u, target, ctx["settings"]):
		return
	trace["hit"] = true
	trace["target_id"] = target["id"]
	trace["hp_before"] = target["hp"]
	var applied := mini(target["hp"], Combat.pellet_damage(u, target, ctx["settings"]))
	trace["damage"] = applied
	target["hp"] -= applied
	plan["hits"] += 1
	plan["damage"] += applied
	ctx["damage"][side] += applied
	if target["hp"] == 0:
		trace["destroyed"] = true
		target["alive"] = false
		target["died_round"] = ctx["round_no"]
		target["deaths"] += 1
		var deducted := mini(int(ctx["ctl"][target["side"]]), Board.DEATH_CONTROL_COST)
		ctx["ctl"][target["side"]] -= deducted
		plan["control_cost"] += deducted
		plan["kills"] += 1

# 同格有多个可受击单位时，重装被击中的权重为 2，其余单位为 1。
static func _target_at(ctx: Dictionary, cell: Vector2i, side: String, choose: bool = true) -> Dictionary:
	var targets := []
	var total_weight := 0
	for u in ctx["units"]:
		if u["alive"] and u["side"] != side and u["cell"] == cell and not Units.is_protected(u):
			targets.append(u)
			total_weight += 2 if u["type"] == "heavy" else 1
	if targets.is_empty():
		return {}
	if targets.size() == 1 or not choose:
		return targets[0]
	var rng: RandomNumberGenerator = ctx.get("rng")
	var roll := rng.randi_range(1, total_weight) if rng != null else randi_range(1, total_weight)
	for u in targets:
		roll -= 2 if u["type"] == "heavy" else 1
		if roll <= 0:
			return u
	return {}

# Demo 自动选目标：优先打视线通畅的，其次距离最近的。
static func pick_target(units: Array, u: Dictionary) -> int:
	var visible := Vision.visible_cells(units, u["side"])
	var best := -1
	var bd := 999
	var best_los := false
	for i in units.size():
		var e: Dictionary = units[i]
		if not e["alive"] or e["side"] == u["side"] or Units.is_protected(e) or not Vision.in_range(u, e["cell"]) or not visible.has(e["cell"]):
			continue
		var d := Board.distance(u["cell"], e["cell"])
		var los := Board.los_clear(u["cell"], e["cell"])
		if (los and not best_los) or (los == best_los and d < bd):
			bd = d
			best = i
			best_los = los
	return best
