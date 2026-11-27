extends Node2D
# RM 自走棋 · 联盟赛 2027 —— Godot 4.7 可玩 Demo（模块化版）
#
# 本文件只做三件事：持有对局状态、驱动阶段流程、处理输入。
# 规则都在 scripts/core/ 下，界面都在 scripts/ui/ 下；改规则不需要动这里。
#
# 调试参数：
#   --selftest        无头跑一局自动对战并打印结果
#   --autoplay        显示窗口自动打完整局
#   --preview=move|over   模拟对局后停在指定阶段
#   --shot=PATH       等界面素材就绪后存图并退出
#   --sim=N --simseed=S           无头跑 N 局固定种子，打印可回归的数值

const Board := preload("res://scripts/core/board.gd")
const Units := preload("res://scripts/core/units.gd")
const Catalog := preload("res://scripts/core/catalog.gd")
const Settings := preload("res://scripts/core/settings.gd")
const Combat := preload("res://scripts/core/combat.gd")
const Movement := preload("res://scripts/core/movement.gd")
const Qte := preload("res://scripts/core/qte.gd")
const Economy := preload("res://scripts/core/economy.gd")
const Capture := preload("res://scripts/core/capture.gd")
const Victory := preload("res://scripts/core/victory.gd")
const RoundRules := preload("res://scripts/core/round_rules.gd")
const AI := preload("res://scripts/core/ai.gd")
const Resolver := preload("res://scripts/core/resolver.gd")
const Orders := preload("res://scripts/core/orders.gd")
const Vision := preload("res://scripts/core/vision.gd")
const Tutorial := preload("res://scripts/core/tutorial.gd")
const View := preload("res://scripts/ui/view.gd")
const ArenaArt := preload("res://scripts/ui/arena_art.gd")
const RobotTextures := preload("res://scripts/ui/robot_textures.gd")
const BattleMotion := preload("res://scripts/ui/battle_motion.gd")
const BattleEffects := preload("res://scripts/ui/battle_effects.gd")
const ModuleTest := preload("res://tests/module_test.gd")

var st: Dictionary = Settings.fresh()
var units: Array = []
var logs: Array = []
var log_open := false
var log_page := 0
var private_logs := {}
var capture_zones: Dictionary = {}
var phase := "spec"
var round_no := 1
var ctl_ally: int = Board.CTL_MAX
var ctl_enemy: int = Board.CTL_MAX
var gold: int = 0
var enemy_gold: int = 0
var selected := -1
var grid_focus := false
var aiming := false
var attack_preview := {}
var board_drag := {}
var deployment := {}
var reach: Dictionary = {}
var move_paths := {}
var move_stops: Array[String] = []
var hover := Vector2i(-1, -1)
var spec := ""
var infantry_chassis := Catalog.DEFAULT_INFANTRY_CHASSIS
var infantry_launcher := Catalog.DEFAULT_INFANTRY_LAUNCHER
var prep_unit := ""
var prep_side := "ally"
var enemy_build := {}
var prep_route_edit := false
var sentry_origin := Vector2i.ZERO
var sentry_spec := ""
var sentry_path: Array[Vector2i] = []
var sentry_step := 0
var sentry_ai := true
var qte: Dictionary = {}
var auto_mode := false
var autoplay := false
var busy := false
var auto_t := 0.0
var over_msg := ""
var winner := ""
var toast := ""
var toast_t := 0.0
var toast_is_error := false
var tracers: Array = []
const PELLET_INTERVAL := 0.10
const MIN_PELLET_INTERVAL := 0.064
var motion := BattleMotion.new()
var assembly_flash := {}
var last_assembly_state := {}
var shot_path := ""
var preview_mode := ""
var frames := 0
var damage_dealt := {"ally": 0, "enemy": 0}
var sim_games := 0
var sim_seed := 1000
var lesson := ""
var drafts := {}
var previous_result := ""
var lesson_result := ""
var assessment_stage := 0
var assessment_passed := false
var unlocked_lesson := 0
var windowed_mode := Window.MODE_WINDOWED

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a == "--preview":
			preview_mode = "move"
		elif a.begins_with("--preview="):
			preview_mode = a.substr(10)
		elif a.begins_with("--sim="):
			sim_games = int(a.substr(6))
		elif a.begins_with("--simseed="):
			sim_seed = int(a.substr(10))
	new_game()
	autoplay = "--autoplay" in args
	if autoplay:
		auto_mode = true
	if sim_games > 0:
		call_deferred("_sim")
	elif "--modtest" in args:
		call_deferred("_modtest")
	elif "--selftest" in args:
		call_deferred("_selftest")
	elif preview_mode != "":
		call_deferred("_preview")
	elif not autoplay:
		phase = "menu"

func _is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

func _toggle_fullscreen() -> void:
	var window := get_window()
	if _is_fullscreen():
		window.mode = windowed_mode
	else:
		windowed_mode = window.mode
		window.mode = Window.MODE_FULLSCREEN
	hover = Vector2i(-1, -1)
	queue_redraw()

# ---------------------------------------------------------------- 状态

func new_game() -> void:
	motion.clear()
	auto_mode = false
	assembly_flash.clear()
	last_assembly_state.clear()
	lesson = ""
	assessment_stage = 0
	assessment_passed = false
	drafts.clear()
	units = Units.roster(int(st["powerStart"]), true)
	logs = []
	log_open = false
	log_page = 0
	private_logs.clear()
	capture_zones = Capture.initial_zones()
	phase = "spec"
	spec = ""
	infantry_chassis = Catalog.DEFAULT_INFANTRY_CHASSIS
	infantry_launcher = Catalog.DEFAULT_INFANTRY_LAUNCHER
	prep_unit = ""
	prep_side = "ally"
	enemy_build = {"spec": "", "sentry_spec": "", "infantry_chassis": Catalog.DEFAULT_INFANTRY_CHASSIS,
		"infantry_launcher": Catalog.DEFAULT_INFANTRY_LAUNCHER}
	prep_route_edit = false
	sentry_spec = ""
	sentry_path.clear()
	sentry_step = 0
	sentry_ai = true
	round_no = 1
	ctl_ally = Board.CTL_MAX
	ctl_enemy = Board.CTL_MAX
	gold = int(st["goldStart"])
	enemy_gold = gold
	selected = -1
	grid_focus = false
	aiming = false
	attack_preview.clear()
	board_drag.clear()
	deployment.clear()
	reach = {}
	move_paths.clear()
	move_stops.clear()
	qte = {}
	over_msg = ""
	winner = ""
	damage_dealt = {"ally": 0, "enemy": 0}
	tracers = []
	_log("联盟赛 2027 · %d 回合 · 控制度 %d : %d" % [Board.MAX_ROUND, ctl_ally, ctl_enemy])
	queue_redraw()

func _uses_battle_vision() -> bool:
	return lesson in ["", "final_battle"] or Tutorial.is_blind_lesson(lesson, assessment_stage)

func _board_area() -> Rect2i:
	return Tutorial.board_area(lesson, assessment_stage)

func _lesson_volley_playing() -> bool:
	return DisplayServer.get_name() != "headless" and lesson not in ["", "final_battle"] and not tracers.is_empty()

func snapshot() -> Dictionary:
	var visible := Vision.visible_cells(units, "ally") if _uses_battle_vision() else {}
	var fog := _uses_battle_vision() and not auto_mode
	var shown_units := units
	var shown_logs := logs
	var shown_tracers := tracers
	if fog:
		shown_units = units.map(func(unit: Dictionary) -> Dictionary:
			return unit if unit["side"] == "ally" or visible.has(unit["cell"]) else {})
		shown_logs = logs.filter(func(line: String) -> bool: return not private_logs.has(line))
		shown_tracers = tracers.filter(func(tracer: Dictionary) -> bool:
			return tracer["side"] == "ally" or tracer.get("impact_only", false) or (visible.has(tracer["from"]) and visible.has(tracer["to"])))
	var round_paths := _round_paths() if phase == "move" else {}
	return {
		"st": st, "units": shown_units, "logs": shown_logs, "capture_zones": capture_zones,
		"log_open": log_open, "log_page": log_page,
		"phase": phase, "board_area": _board_area(), "guide_time": Time.get_ticks_msec() / 1000.0, "round_no": round_no, "ctl_ally": ctl_ally, "ctl_enemy": ctl_enemy,
		"fullscreen": _is_fullscreen(),
		"gold": gold, "enemy_gold": enemy_gold if auto_mode else null, "selected": selected, "aiming": aiming, "reach": reach, "hover": hover,
		"attack_preview": attack_preview,
		"board_drag": board_drag, "grid_focus": grid_focus,
		"deployment": deployment,
		"pointer": get_local_mouse_position(),
		"spec": spec, "sentry_spec": sentry_spec, "sentry_path": sentry_path, "sentry_step": sentry_step,
		"sentry_origin": sentry_origin,
		"infantry_chassis": infantry_chassis, "infantry_launcher": infantry_launcher,
		"prep_unit": prep_unit, "prep_route_edit": prep_route_edit, "prep_side": prep_side,
		"prep_build": _prep_build() if phase == "spec" else {},
		"sentry_ai": sentry_ai, "qte": qte, "toast": toast, "toast_t": toast_t, "toast_is_error": toast_is_error,
		"over_msg": over_msg, "tracers": shown_tracers, "piece_fx": BattleEffects.unit_poses(shown_tracers), "damage_dealt": damage_dealt,
		"fog": fog, "visible": visible, "motion": motion, "assembly_flash": assembly_flash,
		"enemy_remaining": Units.alive_of(units, "enemy").size(),
		"auto_mode": auto_mode, "move_paths": move_paths, "round_paths": round_paths, "move_stops": move_stops,
		"lesson": lesson, "drafts": drafts, "lesson_volley_playing": _lesson_volley_playing(),
		"lesson_result": lesson_result, "previous_result": previous_result,
		"lesson_ready": _lesson_ready(),
		"lesson_step": _lesson_step(),
		"assessment_stage": assessment_stage, "assessment_passed": assessment_passed,
		"unlocked_lesson": unlocked_lesson,
	}

func _start_lesson(id: String, stage: int = 0) -> void:
	if id != "combat" or lesson != id:
		previous_result = ""
	elif not lesson_result.is_empty():
		previous_result = lesson_result
	lesson_result = ""
	new_game()
	lesson = id
	assessment_stage = stage
	auto_mode = false
	if lesson not in ["capture", "final_battle"]:
		capture_zones.clear()
	units = Tutorial.blind_roster(stage, int(st["powerStart"])) if Tutorial.is_blind_lesson(id, stage) else Tutorial.roster(id, int(st["powerStart"]))
	logs.clear()
	toast_t = 0.0
	match lesson:
		"final_battle":
			phase = "spec"
		"capture":
			capture_zones = {Tutorial.CAPTURE_ZONE: {"owner": "enemy", "progress": {"ally": 0, "enemy": Capture.MAX_PROGRESS}}}
			_start_move_phase()
		"infantry":
			phase = "lesson_intro"
		"heavy":
			_start_move_phase()
		"movement":
			spec = "dogleg"
			units[0]["power"] = 60 if stage == 0 else Units.power_cap(units[0])
			_start_move_phase()
		"economy":
			gold = 30
			phase = "buy"
		"combat":
			phase = "interact"
		"roles":
			sentry_spec = "dogleg"
			_begin_sentry_setup()
			return
	_select_first_ally()
	_select(selected)

func _lesson_ready() -> bool:
	match lesson:
		"movement":
			var path: Array = move_paths.get(0, [])
			return not path.is_empty() and path.back() == Board.cell(Tutorial.TARGET_CELL)
		"economy":
			return units[0]["ammo"] >= Catalog.STATS["infantry"]["ammo"] + Economy.pack_size("small") and gold >= 2
		"final_battle":
			return true
		"capture":
			if phase == "interact":
				var order: Dictionary = drafts.get(0, {})
				return order.get("cell") == Board.cell(Tutorial.CAPTURE_ENEMY_TILE)
			var path: Array = move_paths.get(0, [])
			return phase == "move" and (round_no > 1 or (not path.is_empty() and Board.cid(path.back()) in Board.CAPTURE_ZONES[Tutorial.CAPTURE_ZONE]))
		"combat":
			if Tutorial.is_blind_lesson(lesson, assessment_stage):
				var cell := Board.cell(Tutorial.BLIND_CASES[assessment_stage - Tutorial.BLIND_FIRST_STAGE])
				return drafts.get(0, {}).get("cell") == cell
			if assessment_stage == 2:
				return drafts.get(0, {}).get("evade", false)
			return drafts.has(0)
		"heavy":
			return drafts.has(0) if phase == "interact" else units[0]["cell"] == Board.cell(Tutorial.HEAVY_BENCH) and move_paths.is_empty()
		"roles":
			return true
	return false

func _finish_lesson(passed: bool = true) -> void:
	phase = "lesson_done"
	aiming = false
	attack_preview.clear()
	assessment_passed = lesson == "final_battle" and passed
	if (lesson != "final_battle" or passed) and (lesson != "combat" or assessment_stage == Tutorial.BLIND_FIRST_STAGE + Tutorial.BLIND_CASES.size() - 1):
		unlocked_lesson = maxi(unlocked_lesson, Tutorial.LESSONS.keys().find(lesson) + 1)

func _lesson_step() -> int:
	match lesson:
		"movement":
			if phase == "terrain" or phase == "lesson_done" or _lesson_ready():
				return 2
			return 1 if not move_paths.get(0, []).is_empty() else 0
		"economy":
			return 2 if _lesson_ready() else (1 if Economy.can_buy_ammo(units[0]) else 0)
	return 0

func _edit_draft(action: String) -> void:
	if phase != "interact":
		return
	var unit := _selected_unit()
	if unit.is_empty() or unit["type"] == "sentry":
		return
	match action:
		"lesson_cancel":
			drafts.erase(selected)
		"lesson_evade":
			if lesson not in ["", "combat", "final_battle"] or Tutorial.is_blind_lesson(lesson, assessment_stage):
				return
			var order: Dictionary = drafts.get(selected, {})
			if order.get("evade", false):
				order.erase("evade")
				if order.is_empty():
					drafts.erase(selected)
			elif Orders.can_evade(unit, st):
				order["evade"] = true
				drafts[selected] = order

func _resolve_lesson() -> void:
	if phase != "interact" or lesson.is_empty() or busy or aiming or not attack_preview.is_empty():
		return
	if not _lesson_ready() or not Orders.commit(units, drafts, st):
		_toast("指令无效，请检查目标、弹药和功率")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = Tutorial.COMBAT_SEED
	if lesson == "capture":
		_apply_resolve(rng)
		_settle_capture_lesson()
		return
	if Tutorial.is_blind_lesson(lesson, assessment_stage):
		rng.seed = Tutorial.BLIND_SEED
		_apply_resolve(rng)
		lesson_result = "本次伤害 %d  ·  步兵余弹 %d 发" % [damage_dealt["ally"], units[0]["ammo"]]
		if units.size() == 3:
			# 本练习两个目标均无减伤，生命值足以承受全部弹丸。
			var damage_per_hit: int = units[0]["dmg"]
			@warning_ignore("integer_division")
			var infantry_hits: int = (units[1]["max_hp"] - units[1]["hp"]) / damage_per_hit
			@warning_ignore("integer_division")
			var heavy_hits: int = (units[2]["max_hp"] - units[2]["hp"]) / damage_per_hit
			var shots: int = drafts[0]["count"]
			lesson_result = "发射 %d 发  ·  步兵中 %d 发  ·  重装中 %d 发  ·  未命中 %d 发" % [
				shots, infantry_hits, heavy_hits, shots - infantry_hits - heavy_hits,
			]
		elif damage_dealt["ally"] > 0:
			lesson_result += "  ·  命中步兵"
		_finish_lesson()
		return
	if lesson == "heavy":
		_apply_resolve(rng)
		lesson_result = "靶车剩余 %d HP  ·  重装剩余 %d 发大弹丸" % [units[1]["hp"], units[0]["ammo"]]
		_finish_lesson()
		return
	if lesson == "roles":
		units[0]["moves_used"] = 0
		_move_practice_sentry()
		_declare_sentry(Tutorial.SENTRY_PRACTICE_AMMO - 1)
		_apply_resolve(rng)
		lesson_result = "哨兵停在 %s  ·  靶车受伤 %d  ·  哨兵余弹 %d 发" % [Board.cid(units[0]["cell"]), damage_dealt["ally"], units[0]["ammo"]]
		_finish_lesson()
		return
	_log_evade_orders()
	if lesson == "final_battle":
		_declare_sentry()
		_start_resolve()
		return
	units[1]["target_cell"] = units[0]["cell"]
	Combat.declare(units[1], st, 2)
	_apply_resolve(rng)
	lesson_result = "我方余弹 %d 发  ·  我方 HP %d  ·  F3 / F4 HP %d / %d" % [
		units[0]["ammo"], units[0]["hp"], units[1]["hp"], units[2]["hp"],
	]
	_finish_lesson()

func _log_evade_orders() -> void:
	for index in drafts:
		if drafts[index].get("evade", false):
			var unit: Dictionary = units[index]
			_log("%s 进入规避，功率 %d，闪避 %.0f%%" % [
				unit["name"], unit["power"], Combat.dodge_of(unit, st) * 100.0,
			])

func _confirm_standard_orders() -> void:
	if busy or phase != "interact" or not lesson.is_empty() or aiming or not attack_preview.is_empty():
		return
	if not Orders.commit(units, drafts, st):
		_toast("本轮指令无法执行", true)
		return
	_log_evade_orders()
	_declare_sentry()
	_start_resolve()

func _declare_sentry(shot_limit: int = -1) -> void:
	for line in AI.declare_side(units, "ally", st, "sentry", shot_limit):
		_log(line)

func _log(s: String, private_detail: bool = false) -> void:
	if private_detail:
		private_logs[s] = true
	logs.push_front(s)
	if logs.size() > 24:
		logs.resize(24)

func _toast(s: String, interactive_error := false) -> void:
	toast = s
	toast_t = 3.0
	toast_is_error = interactive_error
	queue_redraw()

# ---------------------------------------------------------------- 构型与选人

func _ally_build() -> Dictionary:
	return {"spec": spec, "sentry_spec": sentry_spec, "infantry_chassis": infantry_chassis, "infantry_launcher": infantry_launcher}

func _prep_build() -> Dictionary:
	return enemy_build if prep_side == "enemy" else _ally_build()

func _random_enemy_build() -> void:
	var terrain := ["tunnel", "dogleg"]
	enemy_build = {"spec": terrain.pick_random(), "sentry_spec": terrain.pick_random(),
		"infantry_chassis": Catalog.INFANTRY_CHASSIS.keys().pick_random(),
		"infantry_launcher": Catalog.INFANTRY_LAUNCHER.keys().pick_random()}

func _apply_spec(s: String, random_enemy: bool = false) -> void:
	spec = s
	sentry_spec = s
	# 固定种子对照和预览可使用同配置，以隔离阵营差异。
	if random_enemy:
		_random_enemy_build()
	else:
		enemy_build = _ally_build()
	_assign_specs()
	_begin_procurement()

func _pick_spec(value: String) -> void:
	if phase != "spec":
		return
	if prep_side == "enemy" and prep_unit in ["infantry", "sentry"]:
		enemy_build["spec" if prep_unit == "infantry" else "sentry_spec"] = value
	elif prep_unit == "infantry":
		spec = value
	elif prep_unit == "sentry":
		sentry_spec = value

func _assign_specs() -> void:
	var ally_build := _ally_build()
	for u in units:
		var build := ally_build if u["side"] == "ally" else enemy_build
		match u["type"]:
			"infantry":
				u["spec"] = build["spec"]
				Units.configure_infantry(u, build["infantry_chassis"], build["infantry_launcher"])
			"sentry": u["spec"] = build["sentry_spec"]
			_: u["spec"] = "none"
	for side in ["ally", "enemy"]:
		var build := ally_build if side == "ally" else enemy_build
		_log("%s构型 · 步兵 %s / %s / %s · 哨兵 %s" % [
			"我方" if side == "ally" else "敌方", Catalog.spec_name(build["spec"]),
			Catalog.INFANTRY_CHASSIS[build["infantry_chassis"]]["name"],
			Catalog.INFANTRY_LAUNCHER[build["infantry_launcher"]]["name"], Catalog.spec_name(build["sentry_spec"]),
		])

func _begin_procurement() -> void:
	if not _can_purchase():
		_start_move_phase()
		return
	phase = "buy"
	_select_first_ally()
	_toast("采购阶段：点击我方单位选择补给对象")

func _can_purchase() -> bool:
	return Units.alive_of(units, "ally").any(func(unit: Dictionary) -> bool:
		return Economy.can_buy_ammo(unit) and gold >= Economy.base_price(Economy.ammo_kind(unit), st))

func _begin_deployment(reset := true) -> void:
	phase = "deploy"
	prep_route_edit = true
	if reset:
		deployment.clear()
	sentry_path.clear()
	reach.clear()
	selected = -1
	grid_focus = false

func _deploy_occupant(cell: Vector2i) -> int:
	for index: int in deployment:
		if units[index]["cell"] == cell:
			return index
	return -1

func _can_place_unit(unit_index: int, cell: Vector2i) -> bool:
	var unit: Dictionary = units[unit_index]
	if not Board.on_supply("ally", cell) or not Movement.can_enter(unit, Board.terrain(cell)):
		return false
	var index := _deploy_occupant(cell)
	return index == -1 or not deployment.has(unit_index) or Movement.can_enter(units[index], Board.terrain(unit["cell"]))

func _place_unit(cell: Vector2i) -> void:
	if not _can_place_unit(selected, cell):
		return
	var unit: Dictionary = units[selected]
	var origin: Vector2i = unit["cell"]
	var index := _deploy_occupant(cell)
	if index != -1:
		if deployment.has(selected):
			units[index]["cell"] = origin
		else:
			deployment.erase(index)
	deployment[selected] = true
	unit["cell"] = cell
	if lesson.is_empty():
		for i: int in deployment:
			units[i + 3]["cell"] = Board.opposite(units[i]["cell"])

func _begin_sentry_setup() -> void:
	phase = "sentry_setup"
	for i in units.size():
		if units[i]["side"] == "ally" and units[i]["type"] == "sentry":
			selected = i
			grid_focus = true
			sentry_origin = units[i]["cell"]
			break
	_refresh_sentry_setup()

func _refresh_sentry_setup() -> void:
	var unit: Dictionary = units[selected]
	var tail: Vector2i = unit["cell"] if sentry_path.is_empty() else sentry_path.back()
	reach.clear()
	for next in Board.neighbors(tail):
		if _board_area().has_point(next) and next != unit["cell"] and not sentry_path.has(next) and Movement.can_stand([], unit, next):
			reach[next] = true
	queue_redraw()

func _finish_sentry_setup(use_ai: bool) -> void:
	if phase != "sentry_setup" or (not use_ai and sentry_path.is_empty()):
		return
	sentry_ai = use_ai
	prep_route_edit = false
	if use_ai:
		sentry_path.clear()
	reach.clear()
	if lesson == "roles":
		_move_practice_sentry()
		phase = "interact"
		return
	_begin_procurement()

func _select_first_ally() -> void:
	selected = Units.first_alive(units, "ally")
	grid_focus = false

func _select(i: int) -> void:
	aiming = false
	attack_preview.clear()
	if i == -1:
		selected = -1
		grid_focus = false
		reach = {}
		queue_redraw()
		return
	var u: Dictionary = units[i]
	if u["side"] != "ally" or not u["alive"]:
		return
	selected = i
	grid_focus = true
	reach = _move_reach(u) if phase == "move" else {}
	queue_redraw()

func _move_reach(u: Dictionary) -> Dictionary:
	if u["type"] == "sentry":
		return {}
	var path: Array = move_paths.get(selected, [])
	if path.size() >= Movement.budget_left(u, st):
		return {}
	var origin: Vector2i = u["cell"] if path.is_empty() else path.back()
	var known := units
	if not auto_mode and _uses_battle_vision():
		var visible := Vision.visible_cells(units, "ally")
		known = units.filter(func(unit: Dictionary) -> bool:
			return unit["side"] == "ally" or visible.has(unit["cell"]))
	var next := {}
	if lesson == "movement":
		if path.size() >= 2:
			return next
		var goal := Tutorial.MOVE_CHECKPOINT if path.is_empty() else Tutorial.TARGET_CELL
		next[Board.cell(goal)] = true
		return next
	var routes := _round_paths()
	var step := path.size()
	for cell in Board.neighbors(origin):
		if not _board_area().has_point(cell) or not Movement.can_stand([], u, cell):
			continue
		var available := true
		for other in known:
			if other == u:
				continue
			var other_path: Array = routes.get(units.find(other), [])
			var before: Vector2i = _route_position(other, other_path, step - 1)
			var after: Vector2i = _route_position(other, other_path, step)
			if cell == after or (cell == before and origin == after):
				available = false
				break
		if available:
			next[cell] = true
	return next

func _route_position(unit: Dictionary, path: Array, step: int) -> Vector2i:
	return unit["cell"] if path.is_empty() or step < 0 else path[mini(step, path.size() - 1)]

# ---------------------------------------------------------------- 移动阶段

func _plan_move(to: Vector2i) -> void:
	if phase != "move" or selected == -1 or units[selected]["type"] == "sentry" or not reach.has(to) or (lesson == "movement" and _lesson_ready()):
		return
	var u: Dictionary = units[selected]
	var path: Array = move_paths.get(selected, [])
	path.append(to)
	move_paths[selected] = path
	reach = _move_reach(u)
	queue_redraw()

func _undo_move() -> void:
	var path: Array = move_paths.get(selected, [])
	if phase != "move" or path.is_empty():
		return
	path.pop_back()
	if path.is_empty():
		move_paths.erase(selected)
	_select(selected)

func _start_move_phase() -> void:
	if lesson != "final_battle":
		enemy_gold = AI.buy(units, "enemy", enemy_gold, st)
	drafts.clear()
	move_paths.clear()
	move_stops.clear()
	phase = "move"
	selected = -1
	reach = {}
	for u in units:
		u["moves_used"] = 0
		u["declared"] = "none"
	_select(Units.first_alive(units, "ally"))
	grid_focus = not lesson.is_empty()
	if lesson != "movement":
		_toast("按住机器人沿相邻格画线，再确认移动")

func _confirm_routes(use_ai: bool = false) -> void:
	if phase != "move" or (lesson in ["movement", "capture"] and not _lesson_ready()):
		return
	var paths := {}
	var fog := _uses_battle_vision() and not auto_mode
	var before := {}
	var on_step := Callable()
	if DisplayServer.get_name() != "headless":
		before = Vision.visible_cells(units, "ally") if fog else {}
		on_step = _record_move.bind(paths)
	var rng: RandomNumberGenerator
	if lesson == "movement":
		rng = RandomNumberGenerator.new()
		rng.seed = Tutorial.MOVE_PRACTICE_SEED
	if use_ai and move_paths.is_empty() and sentry_ai:
		for line in AI.move_side(units, "ally", st, 3, "", on_step):
			_log(line)
	else:
		if use_ai and move_paths.is_empty():
			for unit_type in ["infantry", "heavy"]:
				for line in AI.move_side(units, "ally", st, 3, unit_type, on_step):
					_log(line)
			_move_sentry(on_step)
		else:
			_execute_routes(_round_paths(), rng, on_step)
		if lesson in ["", "final_battle"] and sentry_ai and not (use_ai and move_paths.is_empty()):
			_move_sentry(on_step)
	move_paths.clear()
	reach.clear()
	if lesson not in ["movement", "heavy", "capture"]:
		_enemy_phase(on_step)
	if not paths.is_empty():
		var after := Vision.visible_cells(units, "ally") if fog else {}
		motion.start(paths, units, fog, before, after)
	if lesson == "movement":
		_finish_lesson()
		return
	if lesson == "heavy":
		_select(0)
		return
	if lesson == "capture":
		_settle_capture_lesson()
		return

func _record_move(unit: Dictionary, from: Vector2i, to: Vector2i, paths: Dictionary) -> void:
	var path: Array = paths.get_or_add(unit["id"], [from])
	path.append(to)

func _move_practice_sentry() -> void:
	if DisplayServer.get_name() == "headless":
		_move_sentry()
		return
	var paths := {}
	_move_sentry(_record_move.bind(paths))
	motion.start(paths, units, false, {}, {})

func _round_paths() -> Dictionary:
	var paths := move_paths.duplicate()
	if not sentry_ai and lesson in ["", "final_battle"]:
		for i in units.size():
			var unit: Dictionary = units[i]
			if unit["side"] == "ally" and unit["alive"] and unit["type"] == "sentry":
				var path := _sentry_round_path(unit)
				if not path.is_empty():
					paths[i] = path
				break
	return paths

func _sentry_waypoint(step: int, returning: bool) -> Vector2i:
	if returning:
		return sentry_path[step - 2] if step > 1 else sentry_origin
	return sentry_path[step]

func _sentry_round_path(unit: Dictionary) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var cell: Vector2i = unit["cell"]
	var step := sentry_step
	var returning: bool = unit["weak"]
	for unused in Movement.budget_left(unit, st):
		if not returning and step >= sentry_path.size():
			break
		var goal := _sentry_waypoint(step, returning)
		if Board.distance(cell, goal) != 1:
			var next := Movement.step_toward(units, unit, [goal])
			if next != cell:
				path.append(next)
			break
		path.append(goal)
		cell = goal
		step += -1 if returning else 1
		if returning and Board.on_supply(unit["side"], cell):
			break
	return path

func _move_sentry(on_step: Callable = Callable()) -> void:
	if sentry_ai:
		for line in AI.move_side(units, "ally", st, 3, "sentry", on_step):
			_log(line)
		return
	for i in units.size():
		var unit: Dictionary = units[i]
		if unit["side"] == "ally" and unit["alive"] and unit["type"] == "sentry":
			_execute_routes({i: _sentry_round_path(unit)}, null, on_step)
			return

func _settle_capture_lesson() -> void:
	var costs := _settle_control_zones()
	var zone: Dictionary = capture_zones[Tutorial.CAPTURE_ZONE]
	var owned: String = zone["owner"]
	var held_by_ally := owned == "ally"
	var progress: Dictionary = zone["progress"]
	var defender_alive: bool = units[1]["alive"]
	var in_zone := Board.cid(units[0]["cell"]) in Board.CAPTURE_ZONES[Tutorial.CAPTURE_ZONE]
	var expected := false
	match round_no:
		1:
			expected = defender_alive and int(progress["enemy"]) == Capture.MAX_PROGRESS
		2:
			expected = not defender_alive and int(progress["enemy"]) == 1 and int(progress["ally"]) == 0
		3:
			expected = held_by_ally and costs["enemy"] == Capture.CONTROL_COST
	expected = expected and in_zone
	if not expected or held_by_ally:
		lesson_result = "本回合占区扣分 · 我方 −%d / 敌方 −%d" % [costs["ally"], costs["enemy"]]
		if expected:
			_finish_lesson()
		else:
			_start_lesson("capture")
			_toast("请留在中央占领区，重新观察占领进度。")
		return
	round_no += 1
	if round_no == 2:
		phase = "interact"
		return
	_start_move_phase()

# 同一格同一步只允许一个单位进入。先处理负责腾出格子的单位。
func _execute_routes(routes: Dictionary, rng: RandomNumberGenerator, on_step: Callable = Callable()) -> void:
	var active := routes.keys()
	active.sort()
	var steps := 0
	for path in routes.values():
		steps = maxi(steps, path.size())
	for step in steps:
		var pending := {}
		var requests := {}
		for index in active:
			if step >= routes[index].size():
				continue
			var cell: Vector2i = routes[index][step]
			pending[index] = cell
			requests[cell] = int(requests.get(cell, 0)) + 1
		for index in pending.keys():
			if requests[pending[index]] > 1:
				_stop_route(index, "同一步争用 " + Board.cid(pending[index]))
				active.erase(index)
				pending.erase(index)
		while not pending.is_empty():
			var progressed := false
			for index in pending.keys():
				var unit: Dictionary = units[index]
				var cell: Vector2i = pending[index]
				if Units.occupied(units, cell, unit):
					continue
				var lines := []
				if Movement.advance(units, unit, cell, st, lines, rng, on_step):
					if unit["type"] == "sentry" and cell == _sentry_waypoint(sentry_step, unit["weak"]):
						sentry_step = maxi(0, sentry_step + (-1 if unit["weak"] else 1))
					RoundRules.activate_supply(unit)
				else:
					move_stops.append(lines.back())
					active.erase(index)
				for line in lines:
					_log(line)
				pending.erase(index)
				progressed = true
			if not progressed:
				for index in pending:
					_stop_route(index, "路线受阻于 " + Board.cid(pending[index]))
					active.erase(index)
				break

func _stop_route(index: int, reason: String) -> void:
	var unit: Dictionary = units[index]
	var line := "%s %s，停在 %s" % [unit["name"], reason, Board.cid(unit["cell"])]
	move_stops.append(line)
	_log(line)

func _lock_qte() -> void:
	if phase != "terrain" or qte.is_empty():
		return
	var u: Dictionary = qte["unit"]
	var success := Qte.hit(float(qte["pos"]), float(qte["width"]))
	if not success:
		qte["pos"] = 0.0
		qte["dir"] = 1.0
		_toast("装配失败。等游标进入绿区，再锁定一次。")
		return
	u["no_fire"] = false
	qte = {}
	_toast("装配成功，发射单元已解锁。")
	phase = "interact"

# ---------------------------------------------------------------- 敌方与结算

func _enemy_phase(on_step: Callable = Callable()) -> void:
	phase = "enemy"
	if lesson == "final_battle":
		_training_enemy_turn(on_step)
	else:
		for line in AI.move_side(units, "enemy", st, 3, "", on_step):
			_log(line, true)
		for line in AI.declare_side(units, "enemy", st):
			_log(line, true)
	phase = "interact"
	if lesson.is_empty():
		_select(-1)
	else:
		_select_first_ally()
	reach = {}
	_toast("选择我方单位，点击射程内任意格安排攻击，或选择规避")
	queue_redraw()

func _training_enemy_turn(on_step: Callable = Callable()) -> void:
	if round_no % 2 == 0:
		for line in AI.move_side(units, "enemy", st, 1, "", on_step):
			_log(line, true)
		return
	for unit in Units.alive_of(units, "enemy"):
		if Combat.shot_capacity(unit, st) == 0:
			continue
		var target_index := Resolver.pick_target(units, unit)
		if target_index == -1:
			continue
		var target: Dictionary = units[target_index]
		var delta: Vector2i = target["cell"] - unit["cell"]
		if absi(delta.x) + absi(delta.y) > 4 or not Board.los_clear(unit["cell"], target["cell"]):
			continue
		unit["target_cell"] = target["cell"]
		Combat.declare(unit, st, 1)
		_log("来袭预告  %s → %s，1 发" % [unit["name"], Board.cid(target["cell"])], true)
		return
	_log("敌方本回合未开火")

func _start_resolve() -> void:
	if busy or phase != "interact":
		return
	for index: int in drafts:
		var order: Dictionary = drafts[index]
		if order.has("cell") and units[index]["alive"]:
			motion.remember_attack_heading(units[index], order["cell"])
	busy = true
	phase = "resolve"
	queue_redraw()
	await get_tree().create_timer(0.35).timeout
	_apply_resolve()
	var playback := 0.5
	if DisplayServer.get_name() != "headless":
		for trace: Dictionary in tracers:
			playback = maxf(playback, (1.0 - float(trace["t"])) * BattleEffects.FLIGHT + BattleEffects.hold(trace) + 0.04)
	await get_tree().create_timer(playback).timeout
	_round_end()
	busy = false

func _apply_resolve(rng: RandomNumberGenerator = null) -> void:
	var ctl := {"ally": ctl_ally, "enemy": ctl_enemy}
	var private_lines := []
	var volley := []
	for line in Resolver.resolve({
		"units": units, "settings": st, "round_no": round_no,
		"ctl": ctl, "damage": damage_dealt, "tracers": volley, "rng": rng, "private_lines": private_lines,
	}):
		_log(line, line in private_lines)
	var fog := _uses_battle_vision() and not auto_mode
	var visible := Vision.visible_cells(units, "ally") if fog else {}
	tracers.clear()
	var hits_per_cell := {}
	for trace: Dictionary in volley:
		if fog and trace["side"] == "enemy" and (not visible.has(trace["from"]) or not visible.has(trace["to"])):
			if not trace["hit"]:
				continue
			# Show the friendly unit's reaction without revealing the hidden shooter.
			trace["impact_only"] = true
			trace["from"] = trace["to"]
			trace.erase("unit_id")
		elif fog and not visible.has(trace["to"]):
			trace["hit"] = false
			trace.erase("target_id")
			trace.erase("hp_before")
			trace.erase("destroyed")
			trace.erase("damage")
		if trace.get("damage", 0) > 0:
			var cell: Vector2i = trace["to"]
			var count: int = hits_per_cell.get(cell, 0)
			trace["damage_lane"] = count % BattleEffects.DAMAGE_LANES
			hits_per_cell[cell] = count + 1
		tracers.append(trace)
	var spacing := clampf(3.4 / maxf(tracers.size() - 1, 1), MIN_PELLET_INTERVAL, PELLET_INTERVAL)
	for index: int in tracers.size():
		tracers[index]["t"] = -index * spacing / BattleEffects.FLIGHT
	var shot_targets := {}
	for trace: Dictionary in tracers:
		if not trace.get("impact_only", false):
			shot_targets[trace["unit_id"]] = trace["to"]
	for unit: Dictionary in units:
		if shot_targets.has(unit["id"]):
			motion.remember_attack_heading(unit, shot_targets[unit["id"]])
	if lesson == "final_battle":
		return
	ctl_ally = int(ctl["ally"])
	ctl_enemy = int(ctl["enemy"])
	_check_over()

func _check_over() -> void:
	var r := Victory.check(ctl_ally, ctl_enemy)
	if r["over"]:
		phase = "over"
		over_msg = r["msg"]
		winner = r["winner"]
		_log(over_msg)
		toast_t = 0.0
	queue_redraw()

# ---------------------------------------------------------------- 回合

func _round_end() -> void:
	if phase == "over":
		return
	if lesson == "final_battle":
		_finish_training_round()
		return
	_settle_control_zones()
	_check_over()
	if phase == "over":
		return
	var private_lines := []
	for line in RoundRules.apply(units, {"round": round_no, "settings": st, "private_lines": private_lines}):
		_log(line, line in private_lines)
	if round_no >= Board.MAX_ROUND:
		_finish_by_score()
		return
	round_no += 1
	gold += int(st["goldRate"])
	enemy_gold += int(st["goldRate"])
	_log("—— 回合 %d · 控制度 %d : %d · 金币 %d ——" % [round_no, ctl_ally, ctl_enemy, gold])
	if autoplay:
		print("AUTO round=", round_no, " ctl=", ctl_ally, ":", ctl_enemy, " gold=", gold, " logs=", logs.size())
	reach = {}
	_begin_procurement()
	queue_redraw()

func _settle_control_zones() -> Dictionary:
	var captures := Capture.resolve(capture_zones, units)
	var labels := {"ally": "我方", "enemy": "敌方", "none": "未占领"}
	for ch in captures["changes"]:
		_log("%s → %s" % [ch["zone"], labels[ch["side"]]])
	var held: Dictionary = captures["held"]
	var ally_cost := mini(ctl_ally, int(held["enemy"]) * Capture.CONTROL_COST)
	var enemy_cost := mini(ctl_enemy, int(held["ally"]) * Capture.CONTROL_COST)
	ctl_ally -= ally_cost
	ctl_enemy -= enemy_cost
	if enemy_cost > 0:
		_log("我方持有 %d 区，敌方控制度 −%d" % [held["ally"], enemy_cost])
	if ally_cost > 0:
		_log("敌方持有 %d 区，我方控制度 −%d" % [held["enemy"], ally_cost])
	return {"ally": ally_cost, "enemy": enemy_cost}

func _finish_training_round() -> void:
	var remaining := Units.alive_of(units, "enemy").size()
	if remaining == 0 or Units.first_alive(units, "ally") == -1:
		lesson_result = "击毁敌机 %d / 3  ·  用时 %d 回合" % [3 - remaining, round_no]
		_finish_lesson(remaining == 0)
		return
	var active := units.filter(func(unit: Dictionary) -> bool: return unit["side"] == "ally" or unit["alive"])
	for line in RoundRules.apply(active, {"round": round_no, "settings": st}):
		_log(line)
	round_no += 1
	gold += int(st["goldRate"])
	_begin_procurement()

func _finish_by_score() -> void:
	phase = "over"
	toast_t = 0.0
	var hp := {"ally": 0, "enemy": 0}
	for u in units:
		if u["alive"]:
			hp[u["side"]] += int(u["hp"])
	var result := Victory.by_score(ctl_ally, ctl_enemy, damage_dealt["ally"], damage_dealt["enemy"], hp["ally"], hp["enemy"])
	over_msg = result["msg"]
	winner = result["winner"]
	_log(over_msg)
	queue_redraw()

# ---------------------------------------------------------------- 采购

func _buyer() -> Dictionary:
	if selected == -1 or not units[selected]["alive"] or units[selected]["side"] != "ally":
		_select_first_ally()
		if selected == -1:
			return {}
	return units[selected]

func _buy(kind: String) -> void:
	if phase != "buy":
		return
	var u := _buyer()
	if u.is_empty():
		return
	if lesson == "economy" and _lesson_ready():
		return
	if not Economy.can_buy_ammo(u):
		_toast("哨兵局内不可补弹。" if u["type"] == "sentry" else "只有在己方补给区才能兑换弹药。")
		return
	if kind != Economy.ammo_kind(u):
		return
	var cost := Economy.base_price(kind, st)
	if gold < cost:
		_toast("金币不足（需要 %d）" % cost)
		return
	gold -= cost
	u["ammo"] = int(u["ammo"]) + Economy.pack_size(kind)
	_log("%s 补给 %s（%d 金）" % [u["name"], "小弹丸 ×10" if kind == "small" else "大弹丸 ×1", cost])
	if lesson != "economy" and not _can_purchase():
		_start_move_phase()
	queue_redraw()

func _ai_buy() -> void:
	gold = AI.buy(units, "ally", gold, st)

# ---------------------------------------------------------------- 输入

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if motion.is_playing() or _lesson_volley_playing() or (busy and phase in ["resolve", "over"]):
		return
	if not board_drag.is_empty() and event.is_action_pressed("ui_cancel"):
		_finish_board_drag(true)
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press_pointer(event.position, event.index)
		else:
			_release_pointer(event.position, event.index, event.canceled)
		return
	if event is InputEventScreenDrag:
		_move_pointer(event.position, event.index)
		return
	if event.is_action_pressed("ui_cancel"):
		if log_open:
			_on_button("toggle_log")
			return
		if lesson.is_empty() and phase in ["move", "buy"]:
			_select(-1)
			return
		if phase == "interact":
			if aiming:
				aiming = false
			elif not attack_preview.is_empty():
				attack_preview.clear()
			elif lesson.is_empty() or lesson == "final_battle":
				_select(-1)
			queue_redraw()
			return
	if event is InputEventMouseMotion:
		if board_drag.get("pointer") == -1 and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_finish_board_drag(true)
		else:
			_move_pointer(event.position, -1)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not board_drag.is_empty():
		_finish_board_drag(true)
		return
	if phase == "interact" and selected != -1 and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if not log_open:
			_plan_grid_attack(View.cell_at(event.position, _board_area(), prep_route_edit))
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_pointer(event.position, -1)
		else:
			_release_pointer(event.position, -1)
		return
	if event.is_action_pressed("ui_accept"):
		if phase == "terrain" and not qte.get("demo", false):
			_lock_qte()
		elif phase == "over":
			new_game()
		elif not log_open and not aiming and board_drag.is_empty():
			if phase == "interact" and not attack_preview.is_empty():
				_edit_attack_preview("attack_confirm")
			else:
				match phase:
					"buy": _on_button("lesson_done" if lesson == "economy" else "end_buy")
					"move": _on_button("end_move")
					"interact": _on_button("resolve" if lesson.is_empty() else "lesson_confirm")

func _press_pointer(point: Vector2, pointer: int) -> void:
	if not board_drag.is_empty():
		return
	for button in View.buttons(snapshot()):
		if View.button_contains(button, point):
			if button["enabled"]:
				_on_button(button["id"])
			return
	if log_open:
		return
	var cell := View.cell_at(point, _board_area(), prep_route_edit)
	if phase == "deploy":
		var index := View.deploy_slot_at(point)
		if index == -1:
			index = _deploy_occupant(cell)
		if index != -1:
			_start_deploy_drag(index, cell, point, pointer)
		return
	if not Board.in_board(cell):
		return
	if phase in ["move", "sentry_setup"]:
		_start_board_drag(cell, point, pointer)
	else:
		_on_board_click(cell)

func _start_deploy_drag(index: int, cell: Vector2i, point: Vector2, pointer: int) -> void:
	_select(index)
	var allowed := []
	for id in Board.SUPPLY_ALLY:
		var target := Board.cell(id)
		if _can_place_unit(index, target):
			allowed.append(target)
	board_drag = {"kind": "deploy", "unit": index, "pointer": pointer, "point": point, "cell": cell, "allowed": allowed}
	queue_redraw()

func _start_board_drag(cell: Vector2i, point: Vector2, pointer: int) -> void:
	var unit_index := Units.index_at(units, cell)
	if phase == "move" and unit_index != -1 and units[unit_index]["side"] == "ally":
		_select(unit_index)
	if selected == -1 or (phase == "move" and units[selected]["type"] == "sentry"):
		return
	var path: Array = sentry_path if phase == "sentry_setup" else move_paths.get(selected, [])
	var origin: Vector2i = units[selected]["cell"]
	if cell != origin and (path.is_empty() or cell != path.back()):
		return
	board_drag = {
		"kind": phase, "unit": selected, "pointer": pointer, "point": point, "cell": cell,
		"backup": path.duplicate(), "replace": cell == origin and not path.is_empty(),
	}

func _move_pointer(point: Vector2, pointer: int) -> void:
	if not board_drag.is_empty() and board_drag["pointer"] != pointer:
		return
	var area := _board_area()
	var cell := View.cell_at(point, area, prep_route_edit)
	hover = cell
	if not board_drag.is_empty():
		if board_drag["kind"] != "deploy":
			for next in View.route_cells(board_drag["point"], point, area, prep_route_edit):
				if next != board_drag["cell"]:
					_extend_drawn_route(next)
					board_drag["cell"] = next
		board_drag["point"] = point
		board_drag["cell"] = cell
	queue_redraw()

func _extend_drawn_route(cell: Vector2i) -> void:
	if not _board_area().has_point(cell):
		return
	var sentry: bool = board_drag["kind"] == "sentry_setup"
	var origin: Vector2i = units[selected]["cell"]
	var replacing: bool = board_drag["replace"]
	if replacing:
		if sentry:
			sentry_path.clear()
			_refresh_sentry_setup()
		else:
			move_paths.erase(selected)
			reach = _move_reach(units[selected])
	var path: Array = sentry_path if sentry else move_paths.get(selected, [])
	if not path.is_empty() and cell == (origin if path.size() == 1 else path[-2]):
		if sentry:
			sentry_path.pop_back()
			_refresh_sentry_setup()
		else:
			_undo_move()
	elif sentry and reach.has(cell):
		sentry_path.append(cell)
		_refresh_sentry_setup()
	elif not sentry:
		_plan_move(cell)
	if replacing:
		var replacement: Array = sentry_path if sentry else move_paths.get(selected, [])
		board_drag["replace"] = replacement.is_empty()
		if board_drag["replace"]:
			_restore_drag_route(sentry)

func _release_pointer(point: Vector2, pointer: int, canceled := false) -> void:
	if board_drag.is_empty() or board_drag["pointer"] != pointer:
		return
	if not canceled:
		_move_pointer(point, pointer)
	_finish_board_drag(canceled)

func _finish_board_drag(canceled: bool) -> void:
	if board_drag.is_empty():
		return
	var kind: String = board_drag["kind"]
	if kind == "deploy":
		if not canceled and board_drag["cell"] in board_drag["allowed"]:
			_place_unit(board_drag["cell"])
		elif not canceled and View.deploy_slot_at(board_drag["point"]) == selected:
			deployment.erase(selected)
	elif canceled:
		_restore_drag_route(kind == "sentry_setup")
	board_drag.clear()
	queue_redraw()

func _restore_drag_route(sentry: bool) -> void:
	if sentry:
		sentry_path.assign(board_drag["backup"])
		_refresh_sentry_setup()
		return
	var path: Array = board_drag["backup"]
	if path.is_empty():
		move_paths.erase(selected)
	else:
		move_paths[selected] = path.duplicate()
	reach = _move_reach(units[selected])

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_finish_board_drag(true)

func _on_board_click(c: Vector2i) -> void:
	if not Board.in_board(c):
		return
	var ui := Units.index_at(units, c)
	if phase == "buy":
		if lesson == "economy" and c == Board.cell(Tutorial.SUPPLY_CELL) and units[0]["cell"] != c:
			var start: Vector2i = units[0]["cell"]
			units[0]["cell"] = c
			if DisplayServer.get_name() != "headless":
				motion.start({units[0]["id"]: [start, c]}, units, false, {}, {})
			return
		if ui != -1 and units[ui]["side"] == "ally":
			_select(ui)
			if Economy.can_buy_ammo(units[ui]):
				_toast("补给对象：%s" % units[ui]["name"])
			else:
				_toast("哨兵局内不可补弹。" if units[ui]["type"] == "sentry" else "只有在己方补给区才能兑换弹药。")
		return
	if phase == "interact":
		if aiming and selected != -1 and c != units[selected]["cell"]:
			_plan_grid_attack(c)
		elif ui != -1 and units[ui]["side"] == "ally" and units[ui]["alive"]:
			_select(ui)
		elif lesson.is_empty() or lesson == "final_battle":
			_select(-1)

func _plan_grid_attack(cell: Vector2i) -> void:
	if phase != "interact" or not _board_area().has_point(cell):
		return
	var shooter := _selected_unit()
	if shooter.is_empty():
		return
	if shooter["type"] == "sentry":
		_toast("哨兵由 AI 自动选择开火或规避")
		return
	var prescribed := ""
	var blind := Tutorial.is_blind_lesson(lesson, assessment_stage)
	if blind:
		prescribed = Tutorial.BLIND_CASES[assessment_stage - Tutorial.BLIND_FIRST_STAGE]
	elif lesson == "heavy":
		prescribed = Tutorial.HEAVY_TARGET
	elif lesson == "capture":
		prescribed = Tutorial.CAPTURE_ENEMY_TILE
	if not prescribed.is_empty() and cell != Board.cell(prescribed):
		_toast("请瞄准金框 " + prescribed, true)
		return
	var capacity := Combat.shot_capacity(shooter, st)
	if not Vision.in_range(shooter, cell):
		_toast("隧道内只能向正前方直线射击" if Board.terrain(shooter["cell"]) == "tunnel" else "目标超出射程", true)
	elif capacity <= 0:
		_toast("当前单位无法开火", true)
	else:
		var order: Dictionary = drafts.get(selected, {})
		var count := capacity if blind else clampi(int(order.get("count", 1)), 1, capacity)
		attack_preview = {"cell": cell, "count": count, "fixed": blind}
		aiming = false
		toast_is_error = false

func _edit_attack_preview(action: String) -> void:
	if phase != "interact" or attack_preview.is_empty() or selected == -1:
		return
	var capacity := Combat.shot_capacity(units[selected], st)
	if capacity <= 0:
		return
	var count: int = attack_preview["count"]
	if attack_preview["fixed"] and action != "attack_confirm":
		return
	match action:
		"attack_remove_one": attack_preview["count"] = maxi(count - 1, 1)
		"attack_add_one": attack_preview["count"] = mini(count + 1, capacity)
		"attack_add_five": attack_preview["count"] = mini(count + 5, capacity)
		"attack_confirm":
			var order: Dictionary = drafts.get_or_add(selected, {})
			order["cell"] = attack_preview["cell"]
			order["count"] = mini(count, capacity)
			attack_preview.clear()

func _selected_unit() -> Dictionary:
	if selected == -1 or not units[selected]["alive"]:
		_toast("先选中一个存活的我方单位")
		return {}
	return units[selected]

func _on_button(id: String) -> void:
	if phase == "tutorial_menu" and Tutorial.LESSONS.has(id):
		if Tutorial.LESSONS.keys().find(id) <= unlocked_lesson:
			_start_lesson(id, 1 if id in ["capture", "final_battle"] else 0)
		return
	match id:
		"toggle_fullscreen":
			_toggle_fullscreen()
		"prep_infantry", "prep_sentry", "prep_heavy", "prep_overview":
			if phase == "spec":
				prep_unit = "" if id == "prep_overview" else id.trim_prefix("prep_")
		"deploy_back":
			if phase == "sentry_setup" and prep_route_edit:
				_begin_deployment(false)
		"deploy_specs":
			if phase == "deploy":
				prep_route_edit = false
				phase = "spec"
		"prep_ally_back":
			if phase == "spec" and prep_side == "enemy":
				prep_side = "ally"
				prep_unit = ""
		"prep_enemy_random":
			if phase == "spec" and prep_side == "enemy":
				_random_enemy_build()
		"deploy_confirm":
			if phase == "deploy" and deployment.size() == 3:
				_begin_sentry_setup()
		"prep_start":
			if phase == "spec":
				var build := _prep_build()
				if build["spec"].is_empty() or build["sentry_spec"].is_empty():
					return
				if prep_side == "ally":
					prep_side = "enemy"
					prep_unit = ""
				else:
					_assign_specs()
					_begin_deployment()
		"standard_game":
			new_game()
		"main_menu":
			new_game()
			auto_mode = false
			phase = "menu"
		"tutorial_menu":
			new_game()
			auto_mode = false
			phase = "tutorial_menu"
		"lesson_retry":
			_start_lesson(lesson, assessment_stage)
		"lesson_intro_next":
			unlocked_lesson = maxi(unlocked_lesson, 1)
			_start_lesson("movement")
		"lesson_assemble", "lesson_assemble_demo":
			if lesson == "heavy" and phase == "move" and _lesson_ready():
				phase = "terrain"
				reach.clear()
				qte = {"unit": units[0], "pos": 0.0, "dir": 1.0, "width": Tutorial.ASSEMBLY_WIDTH,
					"tile": "assembly", "demo": id == "lesson_assemble_demo" and assessment_stage == 0}
		"lesson_full_power":
			if phase == "lesson_done" and lesson == "movement":
				_start_lesson("movement", 1)
		"lesson_defense":
			if phase == "lesson_done" and lesson == "combat" and assessment_stage == 0:
				_start_lesson(lesson, 2)
		"lesson_blind_next":
			if phase == "lesson_done" and Tutorial.is_blind_lesson(lesson, assessment_stage + 1):
				_start_lesson(lesson, assessment_stage + 1)
		"lesson_next":
			var ids := Tutorial.LESSONS.keys()
			var next := ids.find(lesson) + 1
			if phase == "lesson_done" and next <= unlocked_lesson and next < ids.size():
				var next_id: String = ids[next]
				_start_lesson(next_id, 1 if next_id == "final_battle" else 0)
		"lesson_done":
			if _lesson_ready():
				_finish_lesson()
		"lesson_confirm":
			_resolve_lesson()
		"lesson_cancel", "lesson_evade":
			_edit_draft(id)
		"spec_tunnel":
			_pick_spec("tunnel")
		"spec_dogleg":
			_pick_spec("dogleg")
		"chassis_health", "chassis_power":
			if phase == "spec" and prep_unit == "infantry":
				var choice := id.trim_prefix("chassis_")
				if prep_side == "enemy":
					enemy_build["infantry_chassis"] = choice
				else:
					infantry_chassis = choice
		"launcher_burst", "launcher_cooling":
			if phase == "spec" and prep_unit == "infantry":
				var choice := id.trim_prefix("launcher_")
				if prep_side == "enemy":
					enemy_build["infantry_launcher"] = choice
				else:
					infantry_launcher = choice
		"sentry_path_undo":
			if phase == "sentry_setup" and not sentry_path.is_empty():
				sentry_path.pop_back()
				_refresh_sentry_setup()
		"sentry_follow", "sentry_auto":
			_finish_sentry_setup(id == "sentry_auto")
		"buy_small":
			_buy("small")
		"buy_big":
			_buy("big")
		"attack_mode":
			if phase == "interact" and selected != -1 and units[selected]["type"] != "sentry" and Combat.shot_capacity(units[selected], st) > 0:
				attack_preview.clear()
				aiming = not aiming
		"attack_remove_one", "attack_add_one", "attack_add_five", "attack_confirm":
			_edit_attack_preview(id)
		"assemble_heavy":
			if phase == "interact" and lesson.is_empty() and not busy and not drafts.has(selected):
				var unit := _selected_unit()
				if not unit.is_empty() and unit["side"] == "ally" and Units.assemble(unit):
					_log("%s 完成装配，下回合可发射激活弹" % unit["name"])
					_toast("已装配。下一回合实际发射第一发后激活。")
		"end_buy":
			if phase == "buy" and lesson in ["", "final_battle"]:
				_start_move_phase()
		"end_move":
			_confirm_routes()
		"undo_move":
			_undo_move()
		"resolve":
			_confirm_standard_orders()
		"lock":
			_lock_qte()
		"toggle_log":
			log_open = not log_open
			log_page = 0
			queue_redraw()
		"log_newer", "log_older":
			var last := View.log_page_count(snapshot()) - 1
			log_page = clampi(mini(log_page, last) + (1 if id == "log_older" else -1), 0, last)
			queue_redraw()
		"auto":
			auto_mode = not auto_mode
			aiming = false
			attack_preview.clear()
			if phase == "move" and selected != -1:
				_select(selected)
			_toast("自动托管：%s" % ("开" if auto_mode else "关"))
		"restart":
			new_game()

# ---------------------------------------------------------------- 自动托管

func _process(delta: float) -> void:
	frames += 1
	RobotTextures.poll()
	motion.elapsed = minf(motion.elapsed + delta, motion.duration)
	if not assembly_flash.is_empty():
		assembly_flash["time"] += delta
		if assembly_flash["time"] >= 0.48:
			assembly_flash.clear()
	for unit: Dictionary in units:
		if unit["type"] != "heavy" or unit["side"] != "ally":
			continue
		var state := ArenaArt.assembly_state(unit)
		var id: String = unit["id"]
		if last_assembly_state.get(id, state) != state and unit["alive"]:
			assembly_flash = {"id": id, "time": 0.0}
		last_assembly_state[id] = state
	if toast_t > 0.0:
		toast_t -= delta
	if not motion.is_playing():
		for tr in tracers:
			tr["t"] = float(tr["t"]) + delta / BattleEffects.FLIGHT
	for i in range(tracers.size() - 1, -1, -1):
		if float(tracers[i]["t"]) >= 1.0 + BattleEffects.hold(tracers[i]) / BattleEffects.FLIGHT:
			tracers.remove_at(i)
	if phase == "terrain" and not qte.is_empty():
		var demo: bool = qte.get("demo", false)
		var speed := 0.36 if demo else 0.9
		qte["pos"] = float(qte["pos"]) + delta * speed * float(qte["dir"])
		if demo and qte["pos"] >= 0.5:
			qte["pos"] = 0.5
			_lock_qte()
		elif qte["pos"] >= 1.0:
			qte["pos"] = 1.0
			qte["dir"] = -1.0
		elif qte["pos"] <= 0.0:
			qte["pos"] = 0.0
			qte["dir"] = 1.0
	if auto_mode and not busy and not motion.is_playing() and board_drag.is_empty():
		auto_t += delta
		if auto_t > (0.02 if autoplay else 0.7):
			auto_t = 0.0
			_auto_step()
	queue_redraw()
	if shot_path != "" and frames >= 8 and (not RobotTextures.is_loading() or frames >= 600):
		var output := shot_path
		shot_path = ""
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(output)
		print("SHOT_SAVED ", output, " ", img.get_size())
		get_tree().quit()

func _exit_tree() -> void:
	RobotTextures.finish()

func _auto_step() -> void:
	match phase:
		"spec":
			_apply_spec("tunnel" if spec == "" else spec, true)
		"sentry_setup":
			_finish_sentry_setup(true)
		"buy":
			_ai_buy()
			_start_move_phase()
		"move":
			_confirm_routes(true)
		"terrain":
			_lock_qte()
		"interact":
			if drafts.is_empty():
				for line in AI.declare_side(units, "ally", st):
					_log(line)
				_start_resolve()
			else:
				_confirm_standard_orders()
		"over":
			if autoplay:
				print("AUTO_END round=", round_no, " ctl=", ctl_ally, ":", ctl_enemy, " msg=", over_msg)
				get_tree().quit()

# ---------------------------------------------------------------- 调试入口

func _sim() -> void:
	var wins := {"ally": 0, "enemy": 0, "draw": 0}
	for g in sim_games:
		@warning_ignore("integer_division")
		var pair_index := g / 2
		var game_seed := sim_seed + pair_index
		var first := "ally" if g % 2 == 0 else "enemy"
		seed(game_seed)
		new_game()
		_apply_spec("tunnel" if pair_index % 2 == 0 else "dogleg")
		var rounds := 0
		while phase != "over" and rounds < 40:
			_run_ai_round(first)
			rounds += 1
		if winner.is_empty():
			push_error("Simulation did not finish")
			get_tree().quit(1)
			return
		wins[winner] += 1
		print("SIM g=%d seed=%d first=%s spec=%s round=%d ctl=%d:%d dmg=%d:%d winner=%s" % [g, game_seed, first, spec, round_no, ctl_ally, ctl_enemy, damage_dealt["ally"], damage_dealt["enemy"], winner])
	print("SIM_TOTAL games=%d ally=%d enemy=%d draw=%d seed=%d" % [sim_games, wins["ally"], wins["enemy"], wins["draw"], sim_seed])
	get_tree().quit()

func _modtest() -> void:
	var r := ModuleTest.run()
	for f in r["failures"]:
		print("MODTEST_FAIL ", f)
	print("MODTEST passed=%d failed=%d" % [r["passed"], r["failed"]])
	print("MODTEST_OK" if int(r["failed"]) == 0 else "MODTEST_FAILED")
	get_tree().quit(0 if int(r["failed"]) == 0 else 1)

func _selftest() -> void:
	_apply_spec("tunnel")
	var rounds := 0
	while phase != "over" and rounds < 40:
		_run_ai_round("ally")
		rounds += 1
	print("SELFTEST rounds=", round_no, " ctl=", ctl_ally, ":", ctl_enemy, " result=", over_msg)
	print("SELFTEST logs_tail=", logs[0] if logs.size() > 0 else "-")
	print("SELFTEST_OK" if phase == "over" else "SELFTEST_FAILED")
	get_tree().quit(0 if phase == "over" else 1)

func _run_ai_round(first: String) -> void:
	var second := "enemy" if first == "ally" else "ally"
	_ai_buy()
	if phase != "move":
		_start_move_phase()
	for line in AI.move_side(units, first, st):
		_log(line, first == "enemy")
	for line in AI.move_side(units, second, st):
		_log(line, second == "enemy")
	for line in AI.declare_side(units, second, st):
		_log(line, second == "enemy")
	for line in AI.declare_side(units, first, st):
		_log(line, first == "enemy")
	_apply_resolve()
	_round_end()

func _preview() -> void:
	auto_mode = false
	if Tutorial.LESSONS.has(preview_mode):
		_start_lesson(preview_mode, 1 if preview_mode == "final_battle" else 0)
		return
	if preview_mode in ["spec", "prep-sentry", "prep-infantry"]:
		phase = "spec"
		if preview_mode != "spec":
			prep_unit = preview_mode.trim_prefix("prep-")
		_log("演示模式：停在选择构型")
		queue_redraw()
		return
	_apply_spec("dogleg")
	for i in 2:
		_ai_buy()
		_start_move_phase()
		for line in AI.move_side(units, "ally", st):
			_log(line)
		for line in AI.move_side(units, "enemy", st):
			_log(line, true)
		for line in AI.declare_side(units, "ally", st):
			_log(line)
		for line in AI.declare_side(units, "enemy", st):
			_log(line, true)
		_apply_resolve()
		_round_end()
	phase = "move"
	round_no = 4
	_select(Units.first_alive(units, "ally"))
	_log("演示模式：已模拟 3 回合")
	match preview_mode:
		"over":
			ctl_enemy = 0
			_check_over()
			_log("演示模式：对局结束")
		_:
			_log("演示模式：停在移动阶段")
	queue_redraw()

# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if DisplayServer.get_name() != "headless":
		View.draw_all(self, snapshot())
