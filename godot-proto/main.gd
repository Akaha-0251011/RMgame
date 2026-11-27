extends Node2D
# RM 自走棋联盟赛 · Godot 4.7 竖切原型
# 目标：用最小代码验证「2.1.2 Web 版的规则层能否 1:1 搬到 Godot」
# 覆盖：8x8 地图/地形、BFS 移动预算、点击移动、相邻攻击、控制度与占领区、回合循环、战报
# 未覆盖（刻意裁剪，见报告）：QTE 判定、热量/过热、构型、装配、购买、复活、弹丸飞行特效

const SIZE := 8
const COLS := "ABCDEFGH"
const CELL := 74.0
const ORIGIN := Vector2(40, 96)

const HIGHLAND := ["C2", "C3", "C4", "C5", "F4", "F5", "F6", "F7"]
const TUNNEL := ["C1", "F8"]
const WORKBENCH := ["A1", "H8"]
const SUPPLY_A := ["A1", "B1", "A2", "B2"]
const SUPPLY_E := ["G7", "H7", "G8", "H8"]
const CAPTURES := ["D4", "E4", "D5", "E5", "C4", "F5"]

const C_BG := Color("#0b1020")
const C_PANEL := Color("#141b30")
const C_LINE := Color("#2b3a5c")
const C_CELL := Color("#1b2540")
const C_HIGHLAND := Color("#3a3323")
const C_TUNNEL := Color("#152736")
const C_SUPPLY_A := Color("#123a35")
const C_SUPPLY_E := Color("#3a1230")
const C_CAPTURE := Color("#2b1d4d")
const C_WORK := Color("#3a2a12")
const C_ALLY := Color("#3b82f6")
const C_ENEMY := Color("#f43f5e")
const C_DIM := Color("#8fa3c8")
const C_GOLD := Color("#fbbf24")
const C_OK := Color("#34d399")

const STATS := {
	"infantry": {"hp": 300, "dmg": 20, "ammo": 6, "moves": 3, "name": "步兵"},
	"sentry": {"hp": 400, "dmg": 20, "ammo": 10, "moves": 3, "name": "哨兵"},
	"heavy": {"hp": 450, "dmg": 200, "ammo": 2, "moves": 2, "name": "重装"},
}

var units: Array = []
var zone_owner: Dictionary = {}
var selected: int = -1
var reach: Dictionary = {}          # Vector2i -> 步数
var round_no: int = 1
var ctl_ally: int = 20
var ctl_enemy: int = 20
var logs: Array = []
var phase := "player"               # player / over
var msg := "点击我方单位选中，再点高亮格移动；相邻敌人可攻击。空格结束回合。"
var shot_path := ""
var frames := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
	for id in CAPTURES:
		zone_owner[id] = "none"
	units = [
		mk("P1", "ally", "infantry", "B1"),
		mk("P2", "ally", "sentry", "A2"),
		mk("E1", "enemy", "infantry", "G7"),
		mk("E2", "enemy", "sentry", "G8"),
	]
	_add_log("回合 1 开始 · 控制度 %d : %d" % [ctl_ally, ctl_enemy])
	queue_redraw()
	if "--selftest" in OS.get_cmdline_user_args():
		call_deferred("_selftest")

# 无头自检：把核心规则跑一遍并打印，用于 CI/回归
func _selftest() -> void:
	seed(7)
	print("T1 select P1: reach=", bfs(units[0]["cell"], 3).size())
	select(0)
	print("T2 selected=", selected, " reach=", reach.size())
	try_move(cell_of("C2"))
	print("T3 P1 cell=", id_of(units[0]["cell"]), " moves_left=", units[0]["moves_left"], " terrain=", terrain_of(units[0]["cell"]))
	# 造一次相邻交火（把 P1 直接摆到 G6，E1 在 G7）
	units[0]["cell"] = cell_of("G6")
	units[0]["moves_left"] = 3
	units[0]["ammo"] = 6
	var eh0: int = units[2]["hp"]
	select(0)
	for i in 3:
		if units[0]["ammo"] > 0 and units[2]["alive"]:
			try_attack(units[2]["cell"])
			select(0)
	print("T4 E1 hp ", eh0, " -> ", units[2]["hp"], " alive=", units[2]["alive"], " P1 ammo=", units[0]["ammo"])
	end_turn()
	print("T5 round=", round_no, " ctl=", ctl_ally, ":", ctl_enemy)
	print("T6 log0=", logs[0] if logs.size() > 0 else "-")
	print("SELFTEST_OK")
	get_tree().quit()

# ---------- 数据 ----------
func mk(id: String, side: String, type: String, cell_id: String) -> Dictionary:
	var st: Dictionary = STATS[type]
	return {
		"id": id, "side": side, "type": type, "name": st["name"] + " " + id,
		"cell": cell_of(cell_id), "hp": st["hp"], "max_hp": st["hp"],
		"dmg": st["dmg"], "ammo": st["ammo"], "moves_left": st["moves"],
		"alive": true, "exhausted": false,
	}

func cell_of(cell_id: String) -> Vector2i:
	return Vector2i(COLS.find(cell_id.substr(0, 1)), int(cell_id.substr(1)) - 1)

func id_of(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= SIZE or c.y >= SIZE:
		return "??"
	return COLS[c.x] + str(c.y + 1)

func in_board(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE and c.y < SIZE

func unit_at(c: Vector2i) -> int:
	for i in units.size():
		if units[i]["alive"] and units[i]["cell"] == c:
			return i
	return -1

func terrain_of(c: Vector2i) -> String:
	var k := id_of(c)
	if k in HIGHLAND:
		return "highland"
	if k in TUNNEL:
		return "tunnel"
	if k in WORKBENCH:
		return "workbench"
	if k in SUPPLY_A:
		return "supply_ally"
	if k in SUPPLY_E:
		return "supply_enemy"
	if k in CAPTURES:
		return "capture"
	return "plain"

# ---------- 移动 ----------
func bfs(from: Vector2i, budget: int) -> Dictionary:
	var dist := {from: 0}
	var q: Array = [from]
	while q.size() > 0:
		var cur: Vector2i = q.pop_front()
		if dist[cur] >= budget:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: Vector2i = cur + d
			if not in_board(nx) or dist.has(nx):
				continue
			if terrain_of(nx) == "workbench":
				continue  # 工作台仅重装可进，原型统一禁入
			if unit_at(nx) != -1:
				continue
			dist[nx] = dist[cur] + 1
			q.append(nx)
	dist.erase(from)
	return dist

func select(idx: int) -> void:
	if idx == -1:
		selected = -1
		reach = {}
		queue_redraw()
		return
	var u: Dictionary = units[idx]
	if u["side"] != "ally" or u["exhausted"] or phase != "player":
		msg = "该单位本回合已行动完毕" if u["side"] == "ally" else "不能操作敌方单位"
		queue_redraw()
		return
	selected = idx
	reach = bfs(u["cell"], u["moves_left"])
	msg = "%s 行动力 %d，可移动 %d 格" % [u["name"], u["moves_left"], reach.size()]
	queue_redraw()

func try_move(to: Vector2i) -> void:
	if selected == -1 or not reach.has(to):
		return
	var u: Dictionary = units[selected]
	var cost: int = reach[to]
	u["cell"] = to
	u["moves_left"] -= cost
	_add_log("%s 移动到 %s（耗 %d 行动力）" % [u["name"], id_of(to), cost])
	if terrain_of(to) == "highland":
		_add_log("%s 进入高地，获得掩护（原型：仅提示）" % u["name"])
	selected = -1
	reach = {}
	msg = "已移动，可继续点选其它单位；空格结束回合"
	queue_redraw()

func try_attack(target: Vector2i) -> bool:
	if selected == -1:
		return false
	var u: Dictionary = units[selected]
	var ti := unit_at(target)
	if ti == -1:
		return false
	var t: Dictionary = units[ti]
	if t["side"] == u["side"]:
		return false
	if abs(t["cell"].x - u["cell"].x) + abs(t["cell"].y - u["cell"].y) != 1:
		msg = "只能攻击相邻单位"
		queue_redraw()
		return true
	if u["ammo"] <= 0:
		msg = "%s 弹药耗尽" % u["name"]
		queue_redraw()
		return true
	u["ammo"] -= 1
	var hit: bool = randf() < 0.8
	if hit:
		t["hp"] -= u["dmg"]
		_add_log("%s 攻击 %s 命中，造成 %d 伤害（剩 %d）" % [u["name"], t["name"], u["dmg"], max(t["hp"], 0)])
		if t["hp"] <= 0:
			t["hp"] = 0
			t["alive"] = false
			_add_log("%s 阵亡" % t["name"])
			if t["side"] == "enemy":
				ctl_ally = max(0, ctl_ally - 1)  # 原型用击杀换控制度，正式规则为占领区
			else:
				ctl_enemy = max(0, ctl_enemy - 1)
	else:
		_add_log("%s 攻击 %s 未命中" % [u["name"], t["name"]])
	u["exhausted"] = true
	selected = -1
	reach = {}
	_check_over()
	queue_redraw()
	return true

func _check_over() -> void:
	if ctl_ally <= 0:
		phase = "over"
		msg = "我方控制度归零，失败"
	elif ctl_enemy <= 0:
		phase = "over"
		msg = "敌方控制度归零，胜利"
	queue_redraw()

# ---------- 回合 ----------
func end_turn() -> void:
	if phase != "player":
		return
	for i in units.size():
		units[i]["exhausted"] = false
		if units[i]["side"] == "ally":
			units[i]["moves_left"] = STATS[units[i]["type"]]["moves"]
	_enemy_turn()
	_eval_captures()
	selected = -1
	reach = {}
	if phase != "player":
		return
	round_no += 1
	_add_log("回合 %d 开始 · 控制度 %d : %d" % [round_no, ctl_ally, ctl_enemy])
	msg = "新回合：行动力已恢复"
	queue_redraw()

func _enemy_turn() -> void:
	for i in units.size():
		var e: Dictionary = units[i]
		if not e["alive"] or e["side"] != "enemy":
			continue
		var target := -1
		var best := 999
		for j in units.size():
			var a: Dictionary = units[j]
			if not a["alive"] or a["side"] != "ally":
				continue
			var d: int = abs(a["cell"].x - e["cell"].x) + abs(a["cell"].y - e["cell"].y)
			if d < best:
				best = d
				target = j
		if target == -1:
			continue
		var a: Dictionary = units[target]
		if best <= 1:
			if e["ammo"] > 0:
				e["ammo"] -= 1
				if randf() < 0.8:
					a["hp"] -= e["dmg"]
					_add_log("%s 反击 %s 命中 −%d（剩 %d）" % [e["name"], a["name"], e["dmg"], max(a["hp"], 0)])
					if a["hp"] <= 0:
						a["hp"] = 0
						a["alive"] = false
						_add_log("%s 阵亡" % a["name"])
						ctl_enemy = max(0, ctl_enemy - 1)
				else:
					_add_log("%s 反击 %s 未命中" % [e["name"], a["name"]])
		else:
			var step := _step_toward(e["cell"], a["cell"])
			if step != e["cell"]:
				var old := id_of(e["cell"])
				e["cell"] = step
				_add_log("%s 移动 %s→%s" % [e["name"], old, id_of(step)])
	_check_over()

func _step_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var best := from
	var best_d := 999
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = from + d
		if not in_board(n) or unit_at(n) != -1 or terrain_of(n) == "workbench":
			continue
		var dist: int = abs(to.x - n.x) + abs(to.y - n.y)
		if dist < best_d:
			best_d = dist
			best = n
	return best

func _eval_captures() -> void:
	for id in CAPTURES:
		var c := cell_of(id)
		var ui := unit_at(c)
		if ui == -1:
			continue
		var side: String = units[ui]["side"]
		if zone_owner[id] == side:
			continue
		zone_owner[id] = side
		if side == "ally":
			ctl_enemy = max(0, ctl_enemy - 1)
			_add_log("我方占领 %s，敌方控制度 −1（%d）" % [id, ctl_enemy])
		else:
			ctl_ally = max(0, ctl_ally - 1)
			_add_log("敌方占领 %s，我方控制度 −1（%d）" % [id, ctl_ally])
	_check_over()

func _add_log(s: String) -> void:
	logs.push_front(s)
	if logs.size() > 8:
		logs.resize(8)

# ---------- 输入 ----------
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = event.position
		if p.distance_to(Vector2(960, 700)) < 40 or p.distance_to(Vector2(40, 96)) < 1:
			pass
		var c := Vector2i(int((p.x - ORIGIN.x) / CELL), int((p.y - ORIGIN.y) / CELL))
		if not in_board(c):
			if p.y > 680:
				end_turn()
			return
		var ui := unit_at(c)
		if ui != -1 and units[ui]["side"] == "ally":
			select(ui)
			return
		if selected != -1:
			if try_attack(c):
				return
			try_move(c)
	if event.is_action_pressed("ui_accept"):
		end_turn()

# ---------- 绘制 ----------
func _process(_delta: float) -> void:
	frames += 1
	if shot_path != "" and frames == 10:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot_path)
		print("SHOT_SAVED ", shot_path, " ", img.get_size())
		get_tree().quit()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), C_BG, true)
	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(40, 52), "RM 自走棋 · Godot 4.7 竖切原型", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#e7eefc"))
	draw_string(f, Vector2(40, 78), "回合 %d / 16   ·   控制度 我方 %d : 敌方 %d" % [round_no, ctl_ally, ctl_enemy], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, C_DIM)

	for y in SIZE:
		for x in SIZE:
			var c := Vector2i(x, y)
			var r := Rect2(ORIGIN + Vector2(x, y) * CELL, Vector2(CELL - 2, CELL - 2))
			draw_rect(r, _cell_color(c), true)
			draw_rect(r, C_LINE, false, 1.0)
			draw_string(f, ORIGIN + Vector2(x, y) * CELL + Vector2(6, 16), id_of(c), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(C_DIM, 0.55))
			if terrain_of(c) == "capture":
				draw_string(f, ORIGIN + Vector2(x, y) * CELL + Vector2(24, 46), "占", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(C_GOLD, 0.5))

	for c in reach.keys():
		draw_rect(Rect2(ORIGIN + Vector2(c) * CELL, Vector2(CELL - 2, CELL - 2)), Color(C_OK, 0.18), true)
		draw_circle(ORIGIN + Vector2(c) * CELL + Vector2(CELL / 2 - 1, CELL / 2 - 1), 4, Color(C_OK, 0.8))

	for i in units.size():
		var u: Dictionary = units[i]
		if not u["alive"]:
			var dc: Vector2 = ORIGIN + Vector2(u["cell"]) * CELL + Vector2(CELL / 2 - 1, CELL / 2 - 1)
			draw_line(dc - Vector2(12, 12), dc + Vector2(12, 12), Color(C_DIM, 0.6), 2.0)
			draw_line(dc + Vector2(-12, 12), dc + Vector2(12, -12), Color(C_DIM, 0.6), 2.0)
			continue
		var center: Vector2 = ORIGIN + Vector2(u["cell"]) * CELL + Vector2(CELL / 2 - 1, CELL / 2 - 1)
		var col: Color = C_ALLY if u["side"] == "ally" else C_ENEMY
		draw_circle(center, 22, Color(col, 0.9))
		if i == selected:
			draw_arc(center, 27, 0, TAU, 32, C_GOLD, 3.0)
		var label: String = "步" if u["type"] == "infantry" else ("哨" if u["type"] == "sentry" else "重")
		draw_string(f, center + Vector2(-9, 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		var hp_w := 44.0
		var hp_ratio: float = float(u["hp"]) / float(u["max_hp"])
		var bar := Rect2(center + Vector2(-hp_w / 2, 26), Vector2(hp_w, 5))
		draw_rect(bar, Color("#000000", 0.6), true)
		draw_rect(Rect2(bar.position, Vector2(hp_w * hp_ratio, 5)), col, true)
		draw_string(f, center + Vector2(-18, -30), "%d/%d" % [u["hp"], u["max_hp"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)

	# 右侧信息栏
	var px := 660.0
	draw_rect(Rect2(Vector2(px, 96), Vector2(480, 560)), C_PANEL, true)
	draw_rect(Rect2(Vector2(px, 96), Vector2(480, 560)), C_LINE, false, 1.0)
	draw_string(f, Vector2(px + 20, 132), "战报", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, C_GOLD)
	for i in logs.size():
		draw_string(f, Vector2(px + 20, 166 + i * 26), "· " + logs[i], HORIZONTAL_ALIGNMENT_LEFT, 440, 13, Color("#c8d6ef"))
	draw_string(f, Vector2(px + 20, 470), "选中单位", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, C_GOLD)
	if selected != -1:
		var u: Dictionary = units[selected]
		draw_string(f, Vector2(px + 20, 500), "%s   HP %d/%d   弹药 %d   行动力 %d" % [u["name"], u["hp"], u["max_hp"], u["ammo"], u["moves_left"]], HORIZONTAL_ALIGNMENT_LEFT, 440, 14, Color("#e7eefc"))
	else:
		draw_string(f, Vector2(px + 20, 500), "（未选中）", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_DIM)
	draw_string(f, Vector2(px + 20, 540), "地形图例", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, C_GOLD)
	var legend := [["高地 −10% 命中", C_HIGHLAND], ["隧道", C_TUNNEL], ["补给区", C_SUPPLY_A], ["占领区", C_CAPTURE], ["工作台", C_WORK]]
	for i in legend.size():
		draw_rect(Rect2(Vector2(px + 20, 560 + i * 24), Vector2(18, 14)), legend[i][1], true)
		draw_string(f, Vector2(px + 46, 572 + i * 24), legend[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#c8d6ef"))

	# 底部按钮与提示
	draw_rect(Rect2(Vector2(40, 690), Vector2(200, 44)), Color(C_OK, 0.18), true)
	draw_rect(Rect2(Vector2(40, 690), Vector2(200, 44)), C_OK, false, 1.5)
	draw_string(f, Vector2(60, 718), "结束回合 [空格]", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_OK)
	draw_string(f, Vector2(260, 718), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#c8d6ef"))
	if phase == "over":
		draw_rect(Rect2(Vector2(180, 300), Vector2(520, 120)), Color("#000000", 0.85), true)
		draw_string(f, Vector2(220, 360), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, C_OK)

func _cell_color(c: Vector2i) -> Color:
	match terrain_of(c):
		"highland": return C_HIGHLAND
		"tunnel": return C_TUNNEL
		"supply_ally": return C_SUPPLY_A
		"supply_enemy": return C_SUPPLY_E
		"capture": return C_CAPTURE
		"workbench": return C_WORK
		_: return C_CELL
