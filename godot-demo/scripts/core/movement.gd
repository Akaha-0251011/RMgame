extends RefCounted
# 移动：移动预算、可达格 BFS、寻路、地形通行、地形增益。
# 不碰回合流程与 UI；返回日志字符串由调用方决定如何展示。

const Board := preload("res://scripts/core/board.gd")
const Units := preload("res://scripts/core/units.gd")
const Catalog := preload("res://scripts/core/catalog.gd")

static func move_budget(u: Dictionary, st: Dictionary) -> int:
	var p: int = int(u["power"])
	if u["type"] == "heavy":
		return 2 if p > 50 else 1
	var thresholds: Array = Catalog.infantry_terrain_traits(u).get("move_thresholds", [60, 91])
	var steps := 1
	for threshold in thresholds:
		if p < threshold:
			break
		steps += 1
	return steps

static func budget_left(u: Dictionary, st: Dictionary) -> int:
	return maxi(0, move_budget(u, st) - int(u["moves_used"]))

# 重装禁止进入隧道与高地。轻型单位由构型决定。
static func can_enter(u: Dictionary, t: String) -> bool:
	if u["type"] == "heavy":
		return t != "tunnel" and t != "highland"
	match t:
		"tunnel":
			return u["spec"] == "tunnel"
		"highland":
			return u["spec"] != "tunnel"
		_:
			return true

static func can_stand(units: Array, u: Dictionary, c: Vector2i) -> bool:
	if not Board.in_board(c):
		return false
	if Board.in_enemy_supply(u["side"], c) or not can_enter(u, Board.terrain(c)):
		return false
	return not Units.occupied(units, c, u)

# 返回 {格子: 步数}，不含起点
static func reachable(units: Array, u: Dictionary, st: Dictionary) -> Dictionary:
	var dist := {u["cell"]: 0}
	var q: Array = [u["cell"]]
	var budget := budget_left(u, st)
	while q.size() > 0:
		var cur: Vector2i = q.pop_front()
		if dist[cur] >= budget:
			continue
		for n in Board.neighbors(cur):
			if dist.has(n) or not can_stand(units, u, n):
				continue
			dist[n] = dist[cur] + 1
			q.append(n)
	dist.erase(u["cell"])
	return dist

static func needs_crossing(from: Vector2i, to: Vector2i) -> bool:
	var t_now := Board.terrain(from)
	var t_to := Board.terrain(to)
	return t_to != t_now and t_to in ["tunnel", "highland"]

static func crossing_rate(power: int) -> float:
	return 0.4 + clampi(power, 0, 100) * 0.006

# 失败时保留原格，由调用方中止这台机器人的剩余路线。
static func advance(units: Array, unit: Dictionary, to: Vector2i, st: Dictionary, lines: Array, rng: RandomNumberGenerator = null, on_step: Callable = Callable()) -> bool:
	var origin: Vector2i = unit["cell"]
	if Board.distance(origin, to) != 1 or budget_left(unit, st) == 0 or not can_stand(units, unit, to):
		lines.append("%s 路线受阻，停在 %s" % [unit["name"], Board.cid(origin)])
		return false
	unit["moves_used"] += 1
	if needs_crossing(origin, to):
		var rate := crossing_rate(unit["power"])
		if rate < 1.0 and (rng.randf() if rng != null else randf()) >= rate:
			lines.append("%s 跨越%s失败（%.0f%%），停在 %s" % [unit["name"], Board.cid(to), rate * 100, Board.cid(origin)])
			return false
		lines.append(apply_terrain(unit, Board.terrain(to)))
	unit["cell"] = to
	unit["facing"] = to - origin
	if on_step.is_valid():
		on_step.call(unit, origin, to)
	lines.append("%s 移动 → %s" % [unit["name"], Board.cid(to)])
	return true

# BFS 以目标集为源，返回相邻格中离目标最近的一格；不可达返回原地
static func step_toward(units: Array, u: Dictionary, goals: Array) -> Vector2i:
	var dist := {}
	var q: Array = []
	for g in goals:
		dist[g] = 0
		q.append(g)
	while q.size() > 0:
		var cur: Vector2i = q.pop_front()
		for n in Board.neighbors(cur):
			if dist.has(n):
				continue
			if not can_stand(units, u, n):
				continue
			dist[n] = dist[cur] + 1
			q.append(n)
	var best: Vector2i = u["cell"]
	var bd := 999
	var neighbors := Board.neighbors(u["cell"])
	if u["side"] == "enemy":
		neighbors = Board.neighbors(Board.opposite(u["cell"])).map(Board.opposite)
	for n in neighbors:
		if not dist.has(n) or not can_stand(units, u, n):
			continue
		if dist[n] < bd:
			bd = dist[n]
			best = n
	return best

# 获得地形增益；返回日志
static func apply_terrain(u: Dictionary, t: String) -> String:
	match t:
		"tunnel":
			u["heat_buff"] = 2
			return "%s 通过隧道判定，获得冷却增益" % u["name"]
		"highland":
			u["def_buff"] = 2
			return "%s 通过高地判定，获得防御掩护" % u["name"]
	return ""
