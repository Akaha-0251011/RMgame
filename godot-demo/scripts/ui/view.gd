extends RefCounted
# 表现层：调色板、按钮布局、全部绘制。只读 snapshot，不写任何状态。
# 换皮 / 改布局只动本文件，规则层不受影响。

const Board := preload("res://scripts/core/board.gd")
const Capture := preload("res://scripts/core/capture.gd")
const Units := preload("res://scripts/core/units.gd")
const Catalog := preload("res://scripts/core/catalog.gd")
const Combat := preload("res://scripts/core/combat.gd")
const Qte := preload("res://scripts/core/qte.gd")
const CALIBRATION_HOLD := Rect2(472, 465, 201, 43)
const CALIBRATION_CANCEL := Rect2(704, 465, 198, 43)
const Orders := preload("res://scripts/core/orders.gd")
const Movement := preload("res://scripts/core/movement.gd")
const Economy := preload("res://scripts/core/economy.gd")
const Tutorial := preload("res://scripts/core/tutorial.gd")
const AI := preload("res://scripts/core/ai.gd")
const RoundRules := preload("res://scripts/core/round_rules.gd")
const Vision := preload("res://scripts/core/vision.gd")
const ArenaArt := preload("res://scripts/ui/arena_art.gd")
const RobotPresentation := preload("res://scripts/ui/robot_presentation.gd")
const BattleEffects := preload("res://scripts/ui/battle_effects.gd")
const StatusFx := preload("res://scripts/ui/status_fx.gd")
const ArenaMap := preload("res://scripts/ui/arena_texture.gd")
const TunnelArt := preload("res://scripts/ui/tunnel_art.gd")
const MatchResult := preload("res://scripts/ui/match_result.gd")
const ButtonArt := preload("res://scripts/ui/button_art.gd")
const Typeface := preload("res://scripts/ui/typeface.gd")

const ORIGIN := Vector2(40.0, 104.0)
const CELL := 64.0
const BATTLE_ORIGIN := Vector2(286.0, 132.0)
const BATTLE_CELL := 76.0
const PRACTICE_CELL := 108.0
const PREP_ROUTE_ORIGIN := Vector2(24.0, 88.0)
const PREP_ROUTE_CELL := 76.0
const PANEL_LEFT := 672.0
const PANEL_CONTENT := 464.0
const LOG_PAGE_SIZE := 10
const VOLUME_LABELS := {"master": "总音量", "music": "背景音乐（BGM）", "sfx": "音效"}

const C_BG := Color("#0a1120")
const C_PANEL := Color("#16243a")
const C_LINE := Color("#344968")
const C_ALLY := Color("#3e8dff")
const C_ENEMY := Color("#fa4d59")
const C_DIM := Color("#8fa3c8")
const C_TEXT := Color("#e7eefc")
const C_GOLD := Color("#fbbf24")
const C_OK := Color("#34d399")
const C_ACTION := Color("#84c5ff")
const C_HEAT := Color("#ff9a65")
const PREP_TYPES := ["infantry", "sentry", "heavy"]
const PRIMARY_BUTTONS := ["prep_start", "deploy_confirm", "sentry_follow", "sentry_auto", "end_buy",
	"end_move", "resolve", "lesson_confirm", "field_menu", "field_standard", "restart"]

static func _cell_size(area: Rect2i, prep_route: bool) -> float:
	if prep_route:
		return PREP_ROUTE_CELL
	return BATTLE_CELL if area == Tutorial.FULL_BOARD else PRACTICE_CELL

static func _board_origin(area: Rect2i, prep_route: bool) -> Vector2:
	if prep_route:
		return PREP_ROUTE_ORIGIN
	var size := _cell_size(area, false)
	var center := BATTLE_ORIGIN + Vector2.ONE * BATTLE_CELL * Board.SIZE * 0.5
	return center - (Vector2(area.position) + Vector2(area.size) * 0.5) * size

static func cell_at(p: Vector2, area: Rect2i, prep_route: bool = false) -> Vector2i:
	var cell := Vector2i(_grid_point(p, area, prep_route).floor())
	return cell if area.has_point(cell) else Vector2i(-1, -1)

static func _grid_point(p: Vector2, area: Rect2i, prep_route: bool) -> Vector2:
	return (p - _board_origin(area, prep_route)) / _cell_size(area, prep_route)

static func board_center(cell: Vector2i, area: Rect2i, prep_route: bool = false) -> Vector2:
	var size := _cell_size(area, prep_route)
	return _board_origin(area, prep_route) + (Vector2(cell) + Vector2.ONE * (0.5 - 1.0 / CELL)) * size

static func route_cells(from: Vector2, to: Vector2, area: Rect2i, prep_route: bool) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var start := _grid_point(from, area, prep_route)
	var finish := _grid_point(to, area, prep_route)
	var cell := Vector2i(start.floor())
	var target := Vector2i(finish.floor())
	var travel := finish - start
	var step := Vector2i(int(signf(travel.x)), int(signf(travel.y)))
	while cell != target and cells.size() < 128:
		var boundary_x := float(cell.x + int(step.x > 0))
		var boundary_y := float(cell.y + int(step.y > 0))
		var time_x := INF if cell.x == target.x else (boundary_x - start.x) / travel.x
		var time_y := INF if cell.y == target.y else (boundary_y - start.y) / travel.y
		# At a shared corner, take the horizontal step first.
		if time_x <= time_y:
			cell.x += step.x
		else:
			cell.y += step.y
		cells.append(cell)
	return cells

static func log_page_count(s: Dictionary) -> int:
	return maxi(1, ceili(float(s["logs"].size()) / LOG_PAGE_SIZE))

static func _btn(rect: Rect2, label: String, id: String, enabled: bool = true) -> Dictionary:
	return {"rect": rect, "label": label, "id": id, "enabled": enabled}

static func _icon_button(center: Vector2, label: String, id: String, icon: String, enabled := true, active := false) -> Dictionary:
	var button := _btn(Rect2(center - Vector2(20, 20), Vector2(40, 40)), label, id, enabled)
	button["icon"] = icon
	button["active"] = active
	return button

static func button_contains(button: Dictionary, point: Vector2) -> bool:
	var rect: Rect2 = button["rect"]
	return rect.has_point(point) and (not button.has("icon") or point.distance_squared_to(rect.get_center()) <= 400.0)

static func deploy_slot(index: int) -> Rect2:
	return Rect2(PANEL_LEFT, 220 + index * 76, PANEL_CONTENT, 62)

static func deploy_slot_at(point: Vector2) -> int:
	for i in PREP_TYPES.size():
		if deploy_slot(i).has_point(point):
			return i
	return -1

static func _prep_option(rect: Rect2, label: String, id: String, active: bool) -> Dictionary:
	var button := _btn(rect, label, id)
	button["active"] = active
	return button

static func _purchase_option(rect: Rect2, kind: String, cost: int, enabled: bool) -> Dictionary:
	var small := kind == "small"
	var count := Economy.pack_size(kind)
	var label := "%s ×%d · %d 金" % ["小弹" if small else "大弹", count, cost]
	var button := _btn(rect, label, "buy_" + kind, enabled)
	button["choice_icon"] = "ammo" if small else "large_ammo"
	button["quantity"] = count
	button["cost"] = cost
	return button

static func _prep_missing(s: Dictionary) -> String:
	var build: Dictionary = s["prep_build"]
	if build["spec"].is_empty():
		return "请选择步兵地形构型"
	if build["sentry_spec"].is_empty():
		return "请选择哨兵地形构型"
	return ""

static func _prep_buttons(s: Dictionary) -> Array:
	var active: String = s["prep_unit"]
	var enemy: bool = s["prep_side"] == "enemy"
	var build: Dictionary = s["prep_build"]
	var result := []
	for i in PREP_TYPES.size():
		var unit: String = PREP_TYPES[i]
		var rect := Rect2(40 + 370 * i, 164, 350, 424) if active.is_empty() else Rect2(40 + 370 * i, 120, 350, 46)
		var label: String = Catalog.STATS[unit]["name"]
		if not active.is_empty():
			label += "  /  " + _prep_status(s, unit)
		result.append(_prep_option(rect, label, "prep_" + unit, unit == active))
	if enemy:
		var watching: bool = s["match_mode"] == "showcase"
		result.append(_btn(Rect2(40, 680, 172, 44), "返回蓝方配置" if watching else "返回我方配置", "prep_ally_back"))
		result.append(_btn(Rect2(384, 680, 154, 44), "随机红方构型" if watching else "随机敌方构型", "prep_enemy_random"))
	else:
		result.append(_btn(Rect2(40, 680, 172, 44), "返回课程" if not s["lesson"].is_empty() else "返回主菜单", "tutorial_menu" if not s["lesson"].is_empty() else "main_menu"))
	if not active.is_empty():
		result.append(_btn(Rect2(224, 680, 146, 44), "阵容总览", "prep_overview"))
	var next := "确认敌方构型 · 布置站位" if enemy else "确认我方 · 设置敌方"
	if s["match_mode"] == "field":
		next = "确认构型 · 布置站位"
	elif s["match_mode"] == "showcase":
		next = "确认构型 · 开始观战" if enemy else "确认蓝方 · 设置红方"
	result.append(_btn(Rect2(920, 680, 220, 44), next, "prep_start", _prep_missing(s).is_empty()))
	if active in ["infantry", "sentry"]:
		var current := _prep_spec(s, active)
		var options := Catalog.INFANTRY_SPECS if active == "infantry" else Catalog.SENTRY_SPECS
		var option_width := 104 if active == "infantry" else 158
		var labels := {"tunnel": "过洞 · 隧道", "dogleg": "狗腿 · 高地", "balance": "平衡"}
		for i in options.size():
			var option: String = options[i]
			result.append(_prep_option(Rect2(58 + i * (option_width + 10), 268, option_width, 42),
				labels[option], "spec_" + option, current == option))
	if active == "infantry":
		result.append(_prep_option(Rect2(58, 359, 158, 42), "血量优先", "chassis_health", build["infantry_chassis"] == "health"))
		result.append(_prep_option(Rect2(226, 359, 158, 42), "功率优先", "chassis_power", build["infantry_chassis"] == "power"))
		result.append(_prep_option(Rect2(58, 450, 158, 42), "爆发优先", "launcher_burst", build["infantry_launcher"] == "burst"))
		result.append(_prep_option(Rect2(226, 450, 158, 42), "冷却优先", "launcher_cooling", build["infantry_launcher"] == "cooling"))
	return result

# 当前阶段可点的按钮（输入判定与绘制共用同一份）
static func buttons(s: Dictionary) -> Array:
	if s["phase"] == "terrain":
		var q: Dictionary = s["qte"]
		if q.is_empty() or q.has("result"):
			return []
		var cancel := "结束尝试 · Esc" if q["match"] and q["started"] else "取消 · Esc"
		var controls := [_btn(CALIBRATION_CANCEL, cancel, "cancel_assembly")]
		if not q["demo"]:
			var hold := _btn(CALIBRATION_HOLD, "按住推进 · 空格", "calibration_hold")
			hold["active"] = q.get("key_held", false) or q.has("pointer")
			controls.push_front(hold)
		return controls
	if s["phase"] == "over" and not s["log_open"]:
		if s["result_elapsed"] < MatchResult.ACTIONS_AT:
			return []
		return [
			_btn(Rect2(257, 638, 198, 56), "查看战报", "toggle_log"),
			_btn(Rect2(491, 638, 198, 56), "返回主菜单", "main_menu"),
			_btn(Rect2(725, 638, 198, 56), "再来一局", "restart"),
		]
	if s["phase"] == "spec":
		return _prep_buttons(s)
	if s["phase"] == "menu":
		return [
			_btn(Rect2(365, 303, 450, 56), "实战 · 对抗 AI", "field_menu"),
			_btn(Rect2(365, 376, 450, 56), "AI 对局 · 观战", "ai_showcase"),
			_btn(Rect2(365, 449, 450, 56), "教学模式", "tutorial_menu"),
			_btn(Rect2(365, 522, 450, 56), "Roguelike · 远征测试", "roguelike"),
			_btn(Rect2(465, 607, 250, 44), "设置", "settings"),
		]
	if s["phase"] == "settings":
		return [
			_prep_option(Rect2(563, 249, 130, 44), "窗口", "setting_windowed", not s["fullscreen"]),
			_prep_option(Rect2(707, 249, 130, 44), "全屏", "setting_fullscreen", s["fullscreen"]),
			_btn(Rect2(465, 631, 250, 44), "返回主菜单", "close_settings"),
		]
	if s["phase"] == "difficulty":
		var levels := []
		for level in AI.LEVELS:
			var label: String = "%s   ·   %s" % [AI.LEVELS[level], AI.LEVEL_HINTS[level]]
			levels.append(_btn(Rect2(365, 303 + levels.size() * 73, 450, 56), label, "field_" + level))
		levels.append(_btn(Rect2(465, 535, 250, 44), "返回主菜单", "main_menu"))
		return levels
	if s["phase"] == "tutorial_menu":
		var lessons := []
		for id in Tutorial.LESSONS:
			var unlocked: bool = lessons.size() <= s["unlocked_lesson"]
			var title: String = Tutorial.LESSONS[id]
			if not unlocked:
				title += " · 先通过上一课"
			lessons.append(_btn(Rect2(365, 236 + lessons.size() * 41, 450, 37), title, id, unlocked))
		lessons.append(_btn(Rect2(465, 250 + lessons.size() * 41, 250, 42), "返回主菜单", "main_menu"))
		return lessons
	if s["phase"] == "deploy":
		return [
			_btn(Rect2(672, 642, 222, 40), "返回构型", "deploy_specs"),
			_btn(Rect2(905, 642, 231, 40), "确认站位 · 设置哨兵", "deploy_confirm", s["deployment"].size() == PREP_TYPES.size()),
		]
	if s["phase"] == "sentry_setup":
		if s["prep_route_edit"]:
			return [
				_btn(Rect2(672, 505, 464, 40), "撤销上一步", "sentry_path_undo", not s["sentry_path"].is_empty()),
				_btn(Rect2(672, 553, 464, 40), "确认路线 · 开始对局", "sentry_follow", not s["sentry_path"].is_empty()),
				_btn(Rect2(672, 601, 464, 40), "由 AI 移动 · 开始对局", "sentry_auto"),
				_btn(Rect2(672, 649, 464, 36), "返回布置站位", "deploy_back"),
			]
	var b := [_icon_button(Vector2(60, 709), "收起战报" if s["log_open"] else "战报", "toggle_log", "log", true, s["log_open"])]
	if s["log_open"]:
		var page := mini(int(s["log_page"]), log_page_count(s) - 1)
		b.append(_icon_button(Vector2(702, 428), "较新", "log_newer", "left", page > 0))
		b.append(_icon_button(Vector2(1106, 428), "较早", "log_older", "right", page < log_page_count(s) - 1))
		return b
	if s["match_mode"] == "showcase":
		b.append(_btn(Rect2(26, 654, 145, 32), "结束观战", "main_menu"))
		return b
	var st: Dictionary = s["st"]
	var training: bool = not s["lesson"].is_empty()
	var buying_practice: bool = s["lesson"] == "economy"
	if training:
		b.append_array(_lesson_buttons(s))
	match s["phase"]:
		"buy":
			var u := buyer(s)
			var small_cost := Economy.base_price("small", st)
			var big_cost := Economy.base_price("big", st)
			var gold: int = s["gold"]
			var can_buy := Economy.can_buy_ammo(u)
			b.append(_purchase_option(Rect2(949, 584, 176, 36), "small", small_cost, can_buy and Economy.ammo_kind(u) == "small" and gold >= small_cost and (not buying_practice or not s["lesson_ready"])))
			if not buying_practice:
				b.append(_purchase_option(Rect2(949, 628, 176, 36), "big", big_cost, can_buy and Economy.ammo_kind(u) == "big" and gold >= big_cost))
			b.append(_icon_button(Vector2(1105, 709), "完成补给" if buying_practice else "完成采购", "lesson_done" if buying_practice else "end_buy", "check", not buying_practice or s["lesson_ready"], true))
		"move":
			if s["move_paths"].has(s["selected"]):
				b.append(_icon_button(Vector2(1054, 709), "撤销一步", "undo_move", "undo"))
			if s["lesson"] != "heavy" or not s["lesson_ready"]:
				var guided: bool = s["lesson"] in ["movement", "capture"]
				var label := "确认留守" if s["confirm_stationary"] else "确认移动"
				b.append(_icon_button(Vector2(1105, 709), label, "end_move", "check", s["lesson_ready"] if guided else (not s["move_paths"].is_empty() if s["lesson"] == "heavy" else true), true))
		"interact":
			var picking: bool = not s["attack_preview"].is_empty()
			if picking:
				b.append_array(_target_actions(s))
			elif not s["aiming"]:
				b.append_array(_unit_actions(s))
			var confirm := "运行哨兵 AI" if s["lesson"] == "roles" else "确认攻防"
			b.append(_icon_button(Vector2(1105, 709), confirm, "lesson_confirm" if training else "resolve", "check", not s["aiming"] and not picking and (not training or s["lesson_ready"]), true))
	return b

static func _unit_actions(s: Dictionary) -> Array:
	var unit := selected_unit(s)
	if unit.is_empty():
		return []
	var center := board_center(unit["cell"], s["board_area"])
	if unit["type"] == "sentry":
		return [
			_icon_button(center + Vector2(-40, -33), "哨兵自动攻击", "attack_mode", "attack", false),
			_icon_button(center + Vector2(40, -33), "哨兵自动规避", "lesson_evade", "shield", false),
		]
	var order: Dictionary = s["drafts"].get(s["selected"], {})
	var count: int = order.get("count", 0)
	var capacity := Combat.shot_capacity(unit, s["st"])
	var guarding: bool = order.get("evade", false)
	var attack_label := "取消选靶" if s["aiming"] else "攻击"
	if unit["overheat"] > 0:
		attack_label = "过热 · 本轮停火"
	elif capacity == 0 and unit["ammo"] == 0:
		attack_label = "弹药耗尽"
	var result := [_icon_button(center + Vector2(-40, -33), attack_label, "attack_mode", "attack", capacity > 0, s["aiming"] or count > 0)]
	var can_show_evade: bool = s["lesson"] in ["", "final_battle", "combat"] or (s["lesson"] == "reactor" and s["assessment_stage"] == 1)
	if can_show_evade and not Tutorial.is_blind_lesson(s["lesson"], s["assessment_stage"]):
		var available := Orders.can_evade(unit, s["st"])
		var cost: int = s["st"]["evadeCost"]
		var label := "规避 · −%d 功率" % cost if unit["power"] >= cost else "功率不足 · 需 %d" % cost
		result.append(_icon_button(center + Vector2(40, -33), "取消规避" if guarding else label, "lesson_evade", "shield", guarding or available, guarding))
	var lower := 36.0 if unit["cell"].y == Board.SIZE - 1 else 49.0
	if not order.is_empty():
		result.append(_icon_button(center + Vector2(0, lower), "撤销指令", "lesson_cancel", "undo"))
	if s["lesson"].is_empty() and Units.can_assemble(unit) and order.is_empty():
		result.append(_icon_button(center + Vector2(0, lower), "装配发射机构", "assemble_heavy", "assemble"))
	elif s["lesson"].is_empty() and unit.get("assembly_failed", false) and order.is_empty():
		result.append(_icon_button(center + Vector2(0, lower), "装配失败 · 下回合可重试", "assemble_heavy", "assemble", false))
	return result

static func _target_actions(s: Dictionary) -> Array:
	var preview: Dictionary = s["attack_preview"]
	var cell: Vector2i = preview["cell"]
	var center := board_center(cell, s["board_area"])
	var capacity := Combat.shot_capacity(selected_unit(s), s["st"])
	var available: bool = not preview["fixed"] and preview["count"] < capacity
	var bottom: int = s["board_area"].end.y - 1
	var sign_y := -1.0 if cell.y == bottom else 1.0
	return [
		_icon_button(center + Vector2(-38, 27), "−1 发", "attack_remove_one", "−1", not preview["fixed"] and preview["count"] > 1),
		_icon_button(center + Vector2(-38, -29), "+1 发", "attack_add_one", "+1", available),
		_icon_button(center + Vector2(38, -29), "+5 发", "attack_add_five", "+5", available),
		_icon_button(center + Vector2(0, 54 * sign_y), "确认攻击参数", "attack_confirm", "check", capacity > 0, true),
	]

static func _lesson_buttons(s: Dictionary) -> Array:
	var result := [
		_btn(Rect2(24, 610, 232, 34), "重开本关", "lesson_retry"),
		_btn(Rect2(24, 650, 232, 34), "返回课程", "tutorial_menu"),
	]
	match s["phase"]:
		"lesson_intro":
			result.append(_btn(Rect2(926, 640, 230, 42), "开始练习移动", "lesson_intro_next"))
		"lesson_done":
			var ids := Tutorial.LESSONS.keys()
			var next := ids.find(s["lesson"]) + 1
			var primary := {}
			if s["lesson"] == "combat" and s["assessment_stage"] == 0:
				primary = {"label": "继续练习 · 规避", "id": "lesson_defense"}
			elif Tutorial.is_blind_lesson(s["lesson"], s["assessment_stage"] + 1):
				var label := "继续练习 · 盲射" if s["assessment_stage"] == 2 else "下一个盲射局面"
				primary = {"label": label, "id": "lesson_blind_next"}
			elif next <= s["unlocked_lesson"] and next < ids.size():
				primary = {"label": "下一课 · " + Tutorial.LESSONS[ids[next]], "id": "lesson_next"}
			if not primary.is_empty():
				result.append(_btn(Rect2(926, 640, 230, 42), primary["label"], primary["id"]))
			if s["lesson"] == "movement" and s["assessment_stage"] == 0:
				result.append(_btn(Rect2(926, 588, 230, 38), "对照练习 · 满功率跨越", "lesson_full_power"))
		"sentry_setup":
			result.append(_btn(Rect2(926, 546, 230, 38), "撤销上一步", "sentry_path_undo", not s["sentry_path"].is_empty()))
			result.append(_btn(Rect2(926, 592, 230, 38), "确认哨兵路线", "sentry_follow", not s["sentry_path"].is_empty()))
			result.append(_btn(Rect2(926, 638, 230, 38), "由 AI 决定路线", "sentry_auto"))
		"move":
			if s["lesson"] == "heavy" and s["lesson_ready"]:
				result.append(_btn(Rect2(926, 592, 230, 38), "观看装配演示", "lesson_assemble_demo"))
				result.append(_btn(Rect2(926, 638, 230, 38), "亲自装配", "lesson_assemble"))
	return result

static func buyer(s: Dictionary) -> Dictionary:
	var sel: int = s["selected"]
	var units: Array = s["units"]
	if sel == -1 or not units[sel]["alive"] or units[sel]["side"] != "ally":
		for unit in units:
			if unit.get("side") == "ally" and unit["alive"]:
				return unit
		return {}
	return units[sel]

static func selected_unit(s: Dictionary) -> Dictionary:
	var sel: int = s["selected"]
	if sel < 0 or sel >= s["units"].size() or not s["units"][sel].get("alive", false):
		return {}
	return s["units"][sel]

# ---------------------------------------------------------------- 绘制

static func draw_all(cv: CanvasItem, s: Dictionary, pieces: Array[RobotPresentation]) -> void:
	cv.draw_rect(Rect2(Vector2.ZERO, cv.get_viewport_rect().size), C_BG, true)
	_draw_chrome(cv)
	if s["phase"] == "spec":
		_draw_prep(cv, s, pieces)
		return
	if s["prep_route_edit"] and s["phase"] in ["deploy", "sentry_setup"]:
		_draw_prep_board(cv, s, pieces)
		return
	if s["phase"] == "settings":
		_draw_settings(cv, s)
		return
	if s["phase"] in ["menu", "tutorial_menu", "difficulty"]:
		cv.draw_line(Vector2(129, 122), Vector2(252, 122), C_ALLY, 3)
		cv.draw_line(Vector2(928, 122), Vector2(1051, 122), C_ENEMY, 3)
		_center(cv, Rect2(140, 125, 900, 56), "RM 自走棋 · 联盟赛 2027", 42, C_TEXT)
		var title := "按顺序练习，最后完成 3V3 模拟实战验收" if s["phase"] == "tutorial_menu" else "3V3 回合制机甲对抗"
		if s["phase"] == "difficulty":
			title = "实战 · 选择 AI 对手"
		if s["phase"] == "tutorial_menu" and s["unlocked_lesson"] >= Tutorial.LESSONS.size():
			title = "教学已全部完成，可任选一课复习"
		_center(cv, Rect2(140, 191, 900, 35), title, 18, C_DIM)
		_draw_buttons(cv, s)
		return
	_draw_battle_hud(cv, s)
	var scale := _cell_size(s["board_area"], false) / CELL
	var board_transform := Transform2D(0.0, Vector2.ONE * scale, 0.0, _board_origin(s["board_area"], false) - ORIGIN * scale)
	cv.draw_set_transform_matrix(board_transform)
	_draw_board(cv, s)
	_draw_lesson_focus(cv, s)
	var muzzles := _draw_units(cv, s, pieces, board_transform)
	_draw_tracers(cv, s, board_transform, muzzles)
	_draw_tunnel_roofs(cv, s)
	_draw_control_zones(cv, s)
	cv.draw_set_transform(Vector2.ZERO)
	_draw_damage_numbers(cv, s)
	if s["match_mode"] != "":
		var label: String = "AI 对局 · 观战" if s["match_mode"] == "showcase" else "实战 · " + AI.LEVELS[s["ai_level"]]
		_text(cv, Vector2(27, 41), label, 16, C_TEXT)
	if s["phase"] == "move" and s["match_mode"] == "field" and not s["log_open"]:
		_draw_move_guide(cv, s)
	if not s["lesson"].is_empty():
		_draw_lesson_brief(cv, s)
	if s["phase"] == "interact" and not s["log_open"]:
		_draw_confirmed_attacks(cv, s)
		if not s["attack_preview"].is_empty():
			_draw_target_picker(cv, s)
		elif s["aiming"]:
			var pointer: Vector2 = s["pointer"]
			var cell := cell_at(pointer, s["board_area"])
			var unit := selected_unit(s)
			var valid: bool = not unit.is_empty() and cell != unit["cell"] and Vision.in_range(unit, cell)
			_draw_reticle(cv, pointer, C_GOLD if valid else Color("#b78085"))
			if not unit.is_empty() and Board.terrain(unit["cell"]) == "tunnel":
				_center(cv, Rect2(931, 558, 214, 32), "隧道内仅瞄准正前方", 14, C_GOLD)
		else:
			_draw_order_ring(cv, s)
	elif s["phase"] == "over" and not s["log_open"] and s["result_elapsed"] >= 0.0:
		MatchResult.draw(cv, s)
	if s["log_open"]:
		cv.draw_rect(Rect2(647, 81, 514, 387), C_PANEL)
		cv.draw_rect(Rect2(647, 81, 514, 387), C_LINE, false)
		_draw_battle_log(cv, s)
	elif s["toast_t"] > 0.0 and (s["toast_is_error"] or s["phase"] == "terrain"):
		_text(cv, Vector2(927, 493), s["toast"], 13, C_GOLD, 229)
	_draw_qte(cv, s)
	_draw_buttons(cv, s)

static func volume_track(channel: String) -> Rect2:
	return Rect2(401, 392 + VOLUME_LABELS.keys().find(channel) * 75, 397, 7)

static func _draw_settings(cv: CanvasItem, s: Dictionary) -> void:
	_center(cv, Rect2(310, 105, 560, 58), "设置", 38, C_TEXT)
	var panel := Rect2(337, 197, 506, 398)
	cv.draw_rect(panel, C_PANEL)
	cv.draw_rect(panel, C_LINE, false)
	cv.draw_line(panel.position, panel.position + Vector2(72, 0), C_ACTION, 2.0)
	cv.draw_line(panel.end - Vector2(72, 0), panel.end, C_ENEMY, 2.0)
	_text(cv, Vector2(371, 275), "显示模式", 20, C_TEXT)
	_text(cv, Vector2(371, 300), "F11 切换全屏", 13, C_DIM)
	cv.draw_line(Vector2(371, 326), Vector2(810, 326), C_LINE)
	for channel: String in VOLUME_LABELS:
		var track := volume_track(channel)
		var selected: bool = s["volume_channel"] == channel
		var level: int = s["volume_levels"][channel]
		var ink := C_ACTION if selected else Color("#6389ad")
		var text_y := track.position.y - 16.0
		_text(cv, Vector2(371, text_y), VOLUME_LABELS[channel], 17, C_TEXT)
		_text(cv, Vector2(710, text_y), "%d%%" % level, 19, ink.lightened(0.15), 100, HORIZONTAL_ALIGNMENT_RIGHT)
		var fill := track.size.x * level / 100.0
		var cursor := Vector2(track.position.x + fill, track.get_center().y)
		cv.draw_rect(track, Color("#273b52"))
		if fill > 0.0:
			cv.draw_rect(Rect2(track.position, Vector2(fill, track.size.y)), ink)
		cv.draw_circle(cursor, 9.0, ink, true, -1.0, true)
		cv.draw_circle(cursor, 4.0, C_TEXT, true, -1.0, true)
	_center(cv, Rect2(385, 566, 428, 18), "拖动滑杆，或按 Tab 选择后用 ← → 调节", 13, C_DIM)
	_draw_buttons(cv, s)

static func _draw_battle_hud(cv: CanvasItem, s: Dictionary) -> void:
	var left := BATTLE_ORIGIN.x
	var width := BATTLE_CELL * Board.SIZE
	var score_width := (width - 168.0) * 0.5
	if s["lesson"] in ["", "final_battle", "capture"]:
		_draw_control_score(cv, Rect2(left, 13, score_width, 32), "我方控制度", s["ctl_ally"], C_ALLY, true)
		_draw_control_score(cv, Rect2(left + width - score_width, 13, score_width, 32), "敌方控制度", s["ctl_enemy"], C_ENEMY, false)
	var phase_title := "攻防阶段" if s["phase"] == "interact" else _phase_name(s["phase"])
	_center(cv, Rect2(left + score_width, 9, 168, 28), phase_title, 24, C_TEXT)
	if s["lesson"] in ["", "final_battle"]:
		_center(cv, Rect2(left + score_width, 36, 168, 15), "%02d / %02d 回合" % [s["round_no"], Board.MAX_ROUND], 11, C_DIM)
	if s["lesson"] in ["", "final_battle", "economy"]:
		var purse := Rect2(949, 13, 118, 32)
		cv.draw_rect(purse, Color("#142134"))
		cv.draw_rect(purse, C_LINE, false, 1.0)
		ButtonArt.draw_resource_value(cv, purse.position + Vector2(10, 23), "gold", str(s["gold"]), C_GOLD, 18)

	var gap := 7.0
	var card_width := (width - gap * 2.0) / 3.0
	var slot := 0
	for i in s["units"].size():
		var unit: Dictionary = s["units"][i]
		if unit.get("side") != "ally":
			continue
		var rect := Rect2(left + slot * (card_width + gap) + ((width - card_width) * 0.5 if s["board_area"] != Tutorial.FULL_BOARD else 0.0), 56, card_width, 60)
		_draw_squad_card(cv, rect, unit, s, i)
		slot += 1

static func _draw_move_guide(cv: CanvasItem, s: Dictionary) -> void:
	var waiting: Array = s["unplanned_units"]
	if s["confirm_stationary"] and not waiting.is_empty():
		var names := PackedStringArray()
		for index in waiting:
			names.append(s["units"][index]["name"])
		_text(cv, Vector2(926, 613), "留守？", 20, C_GOLD)
		_text(cv, Vector2(926, 640), "、".join(names), 14, C_TEXT)
		_text(cv, Vector2(926, 664), "继续画线，或再次确认", 13, C_DIM)
	elif not waiting.is_empty():
		_text(cv, Vector2(926, 650), "拖动机甲，或点绿格", 15, C_TEXT)

	var unit := selected_unit(s)
	if unit.is_empty() or unit["type"] == "sentry":
		return
	var path: Array = s["move_paths"].get(s["selected"], [])
	var origin: Vector2i = unit["cell"] if path.is_empty() else path.back()
	var hover: Vector2i = s["hover"]
	if s["reach"].has(hover) and Movement.needs_crossing(origin, hover):
		var rate := roundi(Movement.crossing_rate(unit["power"]) * 100.0)
		_text(cv, Vector2(926, 582), "跨越 %d%%" % rate, 16, C_ACTION)
	_text(cv, Vector2(926, 609 if not s["confirm_stationary"] else 555), "路线  %d / %d 格" % [path.size(), Movement.move_budget(unit, s["st"])], 13, C_ACTION)

static func _draw_control_score(cv: CanvasItem, rect: Rect2, label: String, score: int, color: Color, fill_from_right: bool) -> void:
	cv.draw_rect(rect, Color("#142134"))
	var ratio := clampf(float(score) / Board.CTL_MAX, 0.0, 1.0)
	var track := Rect2(rect.position + Vector2(0, 28), Vector2(rect.size.x, 4))
	var fill := Rect2(track.position, Vector2(track.size.x * ratio, track.size.y))
	if fill_from_right:
		fill.position.x += track.size.x - fill.size.x
	cv.draw_rect(track, Color(color, 0.18))
	cv.draw_rect(fill, color)
	var x_label := rect.position.x + (9 if fill_from_right else 73)
	var x_score := rect.position.x + (rect.size.x - 60.0 if fill_from_right else 9.0)
	_text(cv, Vector2(x_label, rect.position.y + 19), label, 12, C_TEXT, 138, HORIZONTAL_ALIGNMENT_LEFT if fill_from_right else HORIZONTAL_ALIGNMENT_RIGHT)
	cv.draw_string(Typeface.READOUT, Vector2(x_score, rect.position.y + 22), str(score),
		HORIZONTAL_ALIGNMENT_RIGHT if fill_from_right else HORIZONTAL_ALIGNMENT_LEFT, 51, 24, color.lightened(0.35))

static func _draw_squad_card(cv: CanvasItem, rect: Rect2, unit: Dictionary, s: Dictionary, index: int) -> void:
	var hp := _visual_hp(unit, s)
	var alive := hp > 0
	var selected: bool = alive and index == s["selected"] and s["grid_focus"]
	var color := C_ACTION if alive else Color("#8090a3")
	var edge := C_GOLD if selected else C_LINE
	cv.draw_rect(rect, Color("#192b42") if selected else Color("#142134"))
	cv.draw_rect(rect, edge, false, 1.2)
	var pos := rect.position
	var portrait := Rect2(pos + Vector2(4, 3), Vector2(57, 54))
	cv.draw_rect(portrait, Color("#0b192a"))
	ArenaArt.draw_squad_portrait(cv, portrait, unit, alive)
	var data_x := pos.x + 68.0
	var data_width := rect.size.x - 76.0
	_text(cv, Vector2(data_x, pos.y + 16), unit["name"], 13, C_TEXT if alive else C_DIM)
	var status := _squad_status(unit, s, index, alive)
	_text(cv, Vector2(data_x, pos.y + 16), status, 11, _squad_status_color(status), data_width, HORIZONTAL_ALIGNMENT_RIGHT)
	var health := clampf(float(hp) / maxi(1, unit["max_hp"]), 0.0, 1.0)
	var health_color := Color("#ffb172") if alive and health <= 0.2 else color
	ButtonArt.draw_resource_value(cv, Vector2(data_x, pos.y + 32), "hp", "%d/%d" % [hp, unit["max_hp"]], health_color, 11)
	_bar(cv, Rect2(data_x, pos.y + 37, data_width, 4), health, health_color)
	if alive:
		_draw_resource_strips(cv, Rect2(data_x, pos.y + 43, data_width, 17), unit, s, index)
	elif s["phase"] not in ["over", "lesson_done"] and s["lesson"] in ["", "final_battle"]:
		var wait := RoundRules.revive_remaining(unit, s["round_no"], s["st"])
		var revive := "回合末复活" if wait == 0 else "%d 回合后复活" % wait
		_text(cv, Vector2(data_x, pos.y + 54), revive, 11, C_DIM)

static func _squad_status(unit: Dictionary, s: Dictionary, index: int, alive: bool) -> String:
	if not alive:
		return "阵亡"
	if unit.get("assembly_failed", false):
		return "装配失败"
	if unit["weak"]:
		return "虚弱"
	if unit["overheat"] > 0:
		return "过热"
	if unit["evading"]:
		return "规避"
	if s["phase"] == "interact" and s["drafts"].get(index, {}).get("evade", false):
		return "预设规避"
	if s["unplanned_units"].has(index):
		return "待移动"
	if unit["invincible"] > 0:
		return "复活保护"
	if unit["def_buff"] > 0:
		return "减伤"
	if unit["heat_buff"] > 0:
		if Combat.has_sentry_tunnel_cooling(unit):
			return "冷却%d轮" % unit["heat_buff"]
		return "冷却增益"
	if unit["type"] == "heavy":
		match RobotPresentation.assembly_state(unit):
			"unassembled": return "待装配"
			"pending": return "待激活"
	return ""

static func _squad_status_color(status: String) -> Color:
	if status.begins_with("冷却"):
		return StatusFx.COOLING
	match status:
		"阵亡": return C_DIM
		"装配失败": return C_ENEMY.lightened(0.22)
		"虚弱": return StatusFx.WEAK
		"过热": return StatusFx.HEAT
		"规避", "预设规避": return StatusFx.EVADE
		"复活保护": return StatusFx.PROTECTED
		"减伤": return StatusFx.DEFENSE
	return C_GOLD

static func _draw_resource_strips(cv: CanvasItem, rect: Rect2, unit: Dictionary, s: Dictionary, index: int) -> void:
	var order: Dictionary = s["drafts"].get(index, {}) if s["phase"] == "interact" else {}
	var aimed: bool = s["phase"] == "interact" and index == s["selected"] and not s["attack_preview"].is_empty()
	var shots: int = s["attack_preview"]["count"] if aimed else order.get("count", 0)
	var heat: int = unit["heat"]
	var heat_max: int = unit["heat_max"]
	var power: int = unit["power"]
	var power_max := Units.power_cap(unit)
	var cost := int(s["st"]["evadeCost"]) if order.get("evade", false) else 0
	var heat_color := C_HEAT if unit["overheat"] == 0 and heat + shots < heat_max else C_ENEMY.lightened(0.38)
	var power_color := C_ACTION if power - cost >= s["st"]["evadeCost"] else C_DIM
	var heat_x := rect.position.x + 30.0
	var power_x := heat_x + 45.0
	var y := rect.position.y
	ButtonArt.draw_resource_value(cv, Vector2(rect.position.x, y + 10), "ammo", str(unit["ammo"]), C_TEXT)
	ButtonArt.draw_resource_value(cv, Vector2(heat_x, y + 10), "heat", "%d/%d" % [heat + shots, heat_max], heat_color)
	ButtonArt.draw_resource_value(cv, Vector2(power_x, y + 10), "power", "%d/%d" % [power - cost, power_max], power_color)
	var heat_bar := Rect2(heat_x, y + 12, power_x - heat_x - 5.0, 3)
	var power_bar := Rect2(power_x, y + 12, rect.end.x - power_x, 3)
	_bar(cv, heat_bar, float(heat + shots) / heat_max, heat_color)
	_bar(cv, power_bar, float(power) / power_max, Color(C_ACTION, 0.34))
	cv.draw_rect(Rect2(power_bar.position, Vector2(power_bar.size.x * float(power - cost) / power_max, 3)), C_ACTION)
	if shots > 0:
		var tail := Vector2(heat_bar.size.x * float(heat) / heat_max, 0)
		cv.draw_rect(Rect2(heat_bar.position + tail, Vector2(heat_bar.size.x * float(shots) / heat_max, 3)), heat_color.lightened(0.48))

static func _draw_order_ring(cv: CanvasItem, s: Dictionary) -> void:
	var unit := selected_unit(s)
	if unit.is_empty():
		return
	var center := board_center(unit["cell"], s["board_area"])
	cv.draw_arc(center, 51.5, 0.0, TAU, 60, Color(C_BG, 0.84), 4.0, true)
	cv.draw_arc(center, 51.5, 0.0, TAU, 60, Color(C_ACTION, 0.78), 1.4, true)

static func _draw_reticle(cv: CanvasItem, center: Vector2, color: Color) -> void:
	cv.draw_arc(center, 15, 0.0, TAU, 32, C_BG, 4.0, true)
	cv.draw_arc(center, 15, 0.0, TAU, 32, color, 1.7, true)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		cv.draw_line(center + direction * 10, center + direction * 21, color, 1.7, true)
	cv.draw_circle(center, 2, color, true, -1.0, true)

static func _draw_target_picker(cv: CanvasItem, s: Dictionary) -> void:
	var preview: Dictionary = s["attack_preview"]
	var center := board_center(preview["cell"], s["board_area"])
	cv.draw_arc(center, 47, 0.0, TAU, 52, Color(C_GOLD, 0.48), 1.4, true)
	_draw_reticle(cv, center, C_GOLD)
	var y := -24 if preview["cell"].y == s["board_area"].end.y - 1 else 23
	var shooter := selected_unit(s)
	var maxed: bool = shooter["heat"] + preview["count"] == shooter["heat_max"]
	var label := "%d 发" % preview["count"]
	if maxed:
		label += " · 下轮停火"
	var width := 106.0 if maxed else 48.0
	var badge := Rect2(center + Vector2(-width / 2, y - 9), Vector2(width, 18))
	cv.draw_rect(badge, C_BG)
	_center(cv, badge, label, 12, C_HEAT if maxed else C_TEXT)

static func _draw_confirmed_attacks(cv: CanvasItem, s: Dictionary) -> void:
	for index in s["drafts"]:
		var order: Dictionary = s["drafts"][index]
		var unit: Dictionary = s["units"][index]
		if not order.has("cell") or not unit.get("alive", false):
			continue
		var a := board_center(unit["cell"], s["board_area"])
		var b := board_center(order["cell"], s["board_area"])
		var direction := a.direction_to(b)
		var points := PackedVector2Array()
		if a == b:
			for i in range(25):
				points.append(a + Vector2.from_angle(-PI * 0.35 + TAU * i / 29.0) * 30.0)
		else:
			var normal := direction.orthogonal()
			var middle := (a + b) * 0.5
			var bend := clampf(a.distance_to(b) * 0.27, 30.0, 94.0)
			var control := middle + normal * bend
			var area: Rect2i = s["board_area"]
			var size := _cell_size(area, false)
			var board := Rect2(_board_origin(area, false) + Vector2(area.position) * size, Vector2(area.size) * size)
			if not board.has_point(control):
				control = middle - normal * bend
			a += direction * 28
			b -= direction * 17
			for i in range(25):
				var t := i / 24.0
				points.append(a.lerp(control, t).lerp(control.lerp(b, t), t))
		var color := Color("#ffc96c") if index == s["selected"] else C_ACTION
		cv.draw_polyline(points, Color(C_BG, 0.90), 5.0, true)
		cv.draw_polyline(points, color, 2.3, true)
		var tip := points[-1]
		var tangent := points[-2].direction_to(tip)
		cv.draw_colored_polygon(PackedVector2Array([tip + tangent * 2, tip - tangent.rotated(0.49) * 11, tip - tangent.rotated(-0.49) * 11]), color)

static func _draw_lesson_brief(cv: CanvasItem, s: Dictionary) -> void:
	var lesson: String = s["lesson"]
	var done: bool = s["phase"] == "lesson_done"
	var lessons := Tutorial.LESSONS.keys()
	var rect := Rect2(24, 132, 232, 404)
	cv.draw_rect(rect, C_PANEL)
	cv.draw_rect(rect, C_LINE, false)
	_text(cv, Vector2(40, 161), "教学  %d / %d" % [lessons.find(lesson) + 1, lessons.size()], 13, C_ACTION)
	_brief_line(cv, 194, Tutorial.LESSONS[lesson], 20, C_TEXT)
	cv.draw_line(Vector2(40, 213), Vector2(239, 213), C_LINE)
	var y := 242.0
	var lines := _lesson_cues(s)
	if done and (s["motion"].is_playing() or not s["tracers"].is_empty()):
		lines = ["观察棋盘，正在播放结算。"]
	for i in lines.size():
		y = _brief_line(cv, y, lines[i], 15 if i == 0 else 14, C_TEXT if i == 0 else C_DIM) + 10

static func _brief_line(cv: CanvasItem, baseline: float, message: String, font_size: int, color: Color) -> float:
	var font := Typeface.for_size(font_size)
	var line := ""
	for character in message:
		var next := line + character
		if not line.is_empty() and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > 198:
			_text(cv, Vector2(40, baseline), line, font_size, color)
			baseline += 21
			line = character
		else:
			line = next
	_text(cv, Vector2(40, baseline), line, font_size, color)
	return baseline + 20

static func _lesson_cues(s: Dictionary) -> Array:
	var done: bool = s["phase"] == "lesson_done"
	match s["lesson"]:
		"reactor":
			if done:
				return ["已冷却 · 可开火", s["lesson_result"]]
			if s["assessment_stage"] == 1:
				return ["过热 · 本轮停火", "点击护盾规避 · −%d 功率" % s["st"]["evadeCost"]]
			return ["瞄准靶车，发射 3 发", "热量满格将停火一轮"]
		"infantry":
			return ["步兵负责机动争点。", "查看上方单位卡的生命、弹药、热量和功率。", "步兵使用小弹丸，射程 4 格。"]
		"movement":
			if done:
				if s["units"][0]["def_buff"] > 0:
					return ["成功进入高地", "满功率必定跨越成功。", "高地防御使受到的伤害减少 %.0f%%。" % ((1.0 - s["st"]["defBuffMul"]) * 100.0)]
				return ["跨越失败，停在 B3。", "这轮剩余路线取消。", "可用满功率重走同一路线，比较结果。"]
			var unit: Dictionary = s["units"][0]
			var cue := ["按住步兵拖到 B3。", "从 B3 继续拖到高地 C3。", "点右下角勾，执行路线。"]
			return [cue[s["lesson_step"]], "当前功率 %d · 跨越成功率 %.0f%%" % [unit["power"], Movement.crossing_rate(unit["power"]) * 100]]
		"combat":
			return _combat_cues(s, done)
		"economy":
			match s["lesson_step"]:
				0: return ["点金框 B2，返回补给区。", "场外无法兑换弹药。"]
				1: return ["用右侧采购按钮购买小弹丸。", "观察金币与单位卡余弹。", "实战先采购后移动，回区后下回合才能换弹。"]
				_: return ["补给完成 · 余弹 %d 发" % s["units"][0]["ammo"], "剩余 %d 金" % s["gold"]]
		"roles":
			if done:
				return [s["lesson_result"], "哨兵局内不能补弹。实战 Demo 开局 %d 发，官方联盟赛初始为 750 发。" % Catalog.STATS["sentry"]["ammo"]]
			if s["phase"] == "sentry_setup":
				return ["沿亮格拖出哨兵路线，或交给 AI 规划。", "已规划 %d 步" % s["sentry_path"].size()]
			return ["点右下角勾，运行下一轮 AI。", "哨兵按设置移动，攻击和规避由 AI 决定。"]
		"heavy":
			if done:
				return ["重装演练结果", s["lesson_result"]]
			if s["phase"] == "terrain":
				return ["让校准带持续覆盖振动信号。"]
			if s["phase"] == "interact":
				return ["用攻击图标瞄准 A4 靶车。", "一发大弹丸命中可造成 200 伤害。"]
			return ["在 A1 工作台装配发射单元。" if s["lesson_ready"] else "拖动重装前往 A1 工作台。", "装配前无法开火。"]
		"capture":
			if done:
				return ["已接管中央区", s["lesson_result"], "旧进度清零时，我方仍驻守即可接管。"]
			match s["round_no"]:
				1: return ["拖步兵进入 D4，确认移动。", "双方在场时进度冻结，原持有方继续计分。"]
				2: return ["射击 E4，清除敌方驻守。", "结算后看中央区的敌方进度。"]
				_: return ["留在控制区，确认移动。", "旧进度降到 0 时，观察归属和顶部扣分。"]
		"final_battle":
			if done:
				return ["验收通过" if s["assessment_passed"] else "验收未通过", s["lesson_result"]]
			var lines := ["击毁敌机  %d / 3" % (3 - s["enemy_remaining"]), "敌机攻击性较低，阵亡后不会复活。"]
			if s["round_no"] == 1 and s["phase"] == "buy":
				lines.append("本关重装已装配。可用右侧按钮为步兵和重装换弹。")
			return lines
	return []

static func _combat_cues(s: Dictionary, done: bool) -> Array:
	var stage: int = s["assessment_stage"]
	if Tutorial.is_blind_lesson("combat", stage):
		var index := stage - Tutorial.BLIND_FIRST_STAGE
		if not done:
			return ["盲射 %d / 3 · %s" % [index + 1, Tutorial.BLIND_CASES[index]],
				"用攻击图标瞄准金框，确认 %d 发。" % Tutorial.BLIND_SHOTS[index],
				"射程内的暗格也能开火。"]
		var results := ["空格：耗弹并产生热量。", "单台：命中时正常扣血。", "多台：每发先按权重抽取目标，再判命中。步兵 1、哨兵 1、重装 2。"]
		return [s["lesson_result"], results[index]]
	if done:
		var lines: Array = [s["lesson_result"], "重开可用同一局面换目标或留弹。"]
		if not s["previous_result"].is_empty():
			lines.append("上次：" + s["previous_result"])
		return lines
	if not s["attack_preview"].is_empty():
		var preview: Dictionary = s["attack_preview"]
		return ["目标 %s · %d 发" % [Board.cid(preview["cell"]), preview["count"]],
			"预计余弹 %d 发" % (s["units"][0]["ammo"] - preview["count"]),
			"目标旁的勾确认发弹量。右下角的勾执行全部指令。"]
	var order: Dictionary = s["drafts"].get(0, {})
	if order.get("evade", false):
		var power: int = s["units"][0]["power"]
		return ["已安排规避 · 功率 %d → %d" % [power, power - s["st"]["evadeCost"]],
			"还可以同时安排开火。点右下角勾执行。"]
	if order.has("count"):
		return ["已确认 %d 发 · 预计余弹 %d 发" % [order["count"], s["units"][0]["ammo"] - order["count"]],
			"可重新选靶、撤销或加上规避，再统一结算。"]
	if stage == 2:
		return ["红色箭头表示来袭。", "点步兵旁的盾牌，安排规避。"]
	return ["点步兵旁的攻击图标。", "选择 F3 或 F4，再调整发弹量。"]

static func _draw_lesson_focus(cv: CanvasItem, s: Dictionary) -> void:
	if s["phase"] == "lesson_done" or s["motion"].is_playing() or s["lesson_volley_playing"]:
		return
	match s["lesson"]:
		"movement":
			var step: int = s["lesson_step"]
			if step < 2:
				_mark_cell(cv, s, Board.cell(Tutorial.MOVE_CHECKPOINT if step == 0 else Tutorial.TARGET_CELL))
		"reactor":
			if s["assessment_stage"] == 0:
				_mark_cell(cv, s, Board.cell(Tutorial.REACTOR_TARGET))
		"economy":
			if s["lesson_step"] == 0:
				_mark_cell(cv, s, Board.cell(Tutorial.SUPPLY_CELL))
		"combat":
			var stage: int = s["assessment_stage"]
			if Tutorial.is_blind_lesson("combat", stage):
				_mark_cell(cv, s, Board.cell(Tutorial.BLIND_CASES[stage - Tutorial.BLIND_FIRST_STAGE]))
			else:
				var threat := _local_center(s["units"][1]["cell"])
				var recipient := _local_center(s["units"][0]["cell"])
				_draw_threat(cv, s, threat, recipient)
		"roles":
			if s["phase"] == "interact":
				_mark_cell(cv, s, Board.cell(Tutorial.SENTRY_TARGET))
		"heavy":
			var cell := Tutorial.HEAVY_TARGET if s["phase"] == "interact" else Tutorial.HEAVY_BENCH
			_mark_cell(cv, s, Board.cell(cell))
		"capture":
			if s["round_no"] == 1 and not s["lesson_ready"]:
				_mark_cell(cv, s, Board.cell(Tutorial.CAPTURE_ALLY_TILE))
			elif s["phase"] == "interact":
				_mark_cell(cv, s, Board.cell(Tutorial.CAPTURE_ENEMY_TILE))
		"final_battle":
			if s["phase"] == "interact":
				for unit in s["units"]:
					if unit.get("side") == "enemy" and unit["fired"] > 0:
						_draw_threat(cv, s, _local_center(unit["cell"]), _local_center(unit["target_cell"]))

static func _local_center(cell: Vector2i) -> Vector2:
	return ORIGIN + (Vector2(cell) + Vector2.ONE * 0.5) * CELL

static func _mark_cell(cv: CanvasItem, s: Dictionary, cell: Vector2i) -> void:
	var pulse := (1.0 + sin(float(s["guide_time"]) * TAU * 1.3)) * 0.5
	var rect := Rect2(_local_center(cell) - Vector2.ONE * CELL * 0.5, Vector2.ONE * CELL).grow(-3)
	cv.draw_rect(rect, Color(C_GOLD, lerpf(0.12, 0.24, pulse)))
	cv.draw_rect(rect, Color(C_GOLD, lerpf(0.65, 1.0, pulse)), false, 2.2)

static func _draw_threat(cv: CanvasItem, s: Dictionary, from: Vector2, to: Vector2) -> void:
	var dir := from.direction_to(to)
	if dir.is_zero_approx():
		return
	var start := from + dir * 25.0
	var end := to - dir * 27.0
	cv.draw_dashed_line(start, end, Color(C_ENEMY, 0.86), 2.0, 6.0, true, true)
	var tip := start.lerp(end, fposmod(float(s["guide_time"]) * 1.1, 1.0))
	cv.draw_polyline(PackedVector2Array([tip - dir.rotated(0.5) * 8.0, tip, tip - dir.rotated(-0.5) * 8.0]), C_ENEMY, 2.2, true)

static func _text(cv: CanvasItem, pos: Vector2, txt: String, size: int, col: Color, width: float = -1.0, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	cv.draw_string(Typeface.for_size(size), pos, txt, align, width, size, col)

static func _center(cv: CanvasItem, rect: Rect2, txt: String, size: int, col: Color, font: Font = null) -> void:
	var f := font if font != null else Typeface.for_size(size)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := (f.get_ascent(size) - f.get_descent(size)) * 0.5
	cv.draw_string(f, rect.get_center() + Vector2(-w * 0.5, baseline), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

static func _label_at(cv: CanvasItem, center: Vector2, txt: String, size: int, col: Color, dy: float) -> void:
	var f := Typeface.for_size(size)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	cv.draw_string(f, Vector2(center.x - w / 2.0, center.y + dy), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

static func _bar(cv: CanvasItem, rect: Rect2, ratio: float, col: Color) -> void:
	cv.draw_rect(rect, Color("#000000", 0.45), true)
	cv.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), col, true)
	cv.draw_rect(rect, C_LINE, false, 1.0)

static func _phase_name(p: String) -> String:
	match p:
		"spec": return "选择构型"
		"sentry_setup": return "设置哨兵路线"
		"buy": return "采购阶段"
		"move": return "移动阶段"
		"terrain": return "装配判定"
		"enemy": return "敌方行动"
		"interact": return "攻击与规避"
		"resolve": return "结算"
		"lesson_intro": return "单位介绍"
		"lesson_done": return "教学回顾"
		"over": return "对局结束"
		_: return p

static func _draw_board(cv: CanvasItem, s: Dictionary) -> void:
	var board := Rect2(ORIGIN, Vector2.ONE * CELL * Board.SIZE)
	var area: Rect2i = s["board_area"]
	if area == Tutorial.FULL_BOARD:
		var texture := ArenaMap.get_map(s["capture_zones"])
		if texture == null:
			cv.draw_rect(board, Color("#536b80"))
		else:
			cv.draw_texture_rect(texture, board, false)
		if s["fog"]:
			ArenaArt.draw_fog(cv, board, s["visible"])
	else:
		board = Rect2(ORIGIN + Vector2(area.position) * CELL, Vector2(area.size) * CELL)
		_draw_practice_tiles(cv, s, board, area)
	if s["grid_focus"] and not selected_unit(s).is_empty() and s["phase"] in ["deploy", "sentry_setup", "buy", "move", "interact"]:
		_draw_tactical_grid(cv, s, board)
	if s["phase"] == "move":
		_draw_move_paths(cv, s)
	if s["phase"] == "sentry_setup" or (s["lesson"] == "roles" and s["phase"] == "interact"):
		_draw_sentry_path(cv, s)

static func _draw_practice_tiles(cv: CanvasItem, s: Dictionary, board: Rect2, area: Rect2i) -> void:
	cv.draw_rect(board.grow(6), Color("#101d2e"))
	cv.draw_rect(board.grow(6), C_LINE, false)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var tile := Rect2(ORIGIN + Vector2(cell) * CELL, Vector2.ONE * CELL)
			var terrain := Board.terrain(cell)
			var base := Color("#294056") if (x + y) % 2 == 0 else Color("#263b51")
			var accent := Color.TRANSPARENT
			var legend := ""
			match terrain:
				"supply_ally":
					if s["lesson"] in ["economy", "roles"]:
						accent = C_ACTION
						legend = "补给"
				"highland":
					accent = C_OK if s["lesson"] == "movement" else C_DIM
					legend = "高地"
				"workbench":
					if s["lesson"] == "heavy":
						accent = C_GOLD
						legend = "工作台"
				"tunnel":
					legend = "隧道"
					accent = C_DIM
				"capture":
					if s["lesson"] == "capture":
						var zone: Dictionary = s["capture_zones"][Tutorial.CAPTURE_ZONE]
						accent = C_ALLY if zone["owner"] == "ally" else (C_ENEMY if zone["owner"] == "enemy" else C_DIM)
			cv.draw_rect(tile, base)
			if accent.a > 0.0:
				cv.draw_rect(tile.grow(-2), Color(accent, 0.19))
				cv.draw_line(tile.position + Vector2(3, 3), tile.position + Vector2(CELL - 3, 3), Color(accent, 0.8), 2.0)
			if s["fog"] and not s["visible"].has(cell):
				cv.draw_rect(tile, Color("#080f1c", 0.82))
			cv.draw_rect(tile, Color(C_DIM, 0.3), false)
			_text(cv, tile.position + Vector2(5, CELL - 6), Board.cid(cell), 9, C_DIM)
			if not legend.is_empty():
				_text(cv, tile.position + Vector2(5, 13), legend, 9, C_TEXT)

static func _draw_tactical_grid(cv: CanvasItem, s: Dictionary, board: Rect2) -> void:
	var unit := selected_unit(s)
	var targeting: bool = s["phase"] == "interact" and unit["type"] != "sentry"
	if s["match_mode"] == "field":
		targeting = targeting and (s["aiming"] or not s["attack_preview"].is_empty())
	var area: Rect2i = s["board_area"]
	var hover: Vector2i = s["hover"]
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var tile := Rect2(ORIGIN + Vector2(cell) * CELL, Vector2.ONE * CELL).grow(-2)
			if targeting and Vision.in_range(unit, cell):
				cv.draw_rect(tile, Color(C_ACTION, 0.26 if cell == hover else 0.115))
				if cell == hover:
					cv.draw_rect(tile, Color(C_ACTION, 0.74), false, 1.2)
			if s["reach"].has(cell):
				cv.draw_rect(tile, Color(C_OK, 0.24 if cell == hover else 0.15))
				cv.draw_circle(tile.get_center(), 3.4, Color(C_OK, 0.9), true, -1, true)
	if area == Tutorial.FULL_BOARD:
		for i in range(1, Board.SIZE):
			var offset := i * CELL
			cv.draw_line(board.position + Vector2(offset, 0), board.position + Vector2(offset, board.size.y), Color("#d0e2f0", 0.37), 1.0, true)
			cv.draw_line(board.position + Vector2(0, offset), board.position + Vector2(board.size.x, offset), Color("#d0e2f0", 0.37), 1.0, true)
		if Board.in_board(hover):
			_text(cv, ORIGIN + Vector2(hover) * CELL + Vector2(CELL - 25, CELL - 7), Board.cid(hover), 10, Color("#d0e2f0", 0.85))

static func _draw_tunnel_roofs(cv: CanvasItem, s: Dictionary) -> void:
	if s["board_area"] != Tutorial.FULL_BOARD:
		return
	for id: String in Board.TUNNEL:
		var cell := Board.cell(id)
		var rect := Rect2(ORIGIN + Vector2(cell) * CELL, Vector2.ONE * CELL)
		var visible: bool = not s["fog"] or s["visible"].has(cell)
		TunnelArt.draw_roof(cv, rect, 1.0 if visible else 0.67)

static func _draw_control_zones(cv: CanvasItem, s: Dictionary) -> void:
	for zone_name: String in s["capture_zones"]:
		var zone: Dictionary = s["capture_zones"][zone_name]
		var cells: Array = Board.CAPTURE_ZONES[zone_name]
		var central := cells.size() > 1
		var anchor := ORIGIN + Vector2(Board.cell(cells[0])) * CELL
		var center := anchor + (Vector2.ONE * CELL if central else Vector2(CELL - 16.0, 16.0))
		var progress: Dictionary = zone["progress"]
		if s["lesson"] == "capture":
			var owner: String = {"none": "中立", "ally": "我方控制", "enemy": "敌方控制"}[zone["owner"]]
			var score := "%s · 我 %d/%d 敌 %d/%d" % [owner, progress["ally"], Capture.MAX_PROGRESS, progress["enemy"], Capture.MAX_PROGRESS]
			var tag := Rect2(center + Vector2(-83, -45 if central else -19), Vector2(166, 18))
			cv.draw_rect(tag, C_BG)
			_center(cv, tag, score, 10, C_TEXT)
		var y := 33.0 if central else 36.0
		cv.draw_rect(Rect2(center + Vector2(-13, y - 2), Vector2(26, 7)), Color("#142536", 0.85))
		for side in ["ally", "enemy"]:
			var x := -11 if side == "ally" else 3
			var col := C_ACTION if side == "ally" else C_ENEMY.lightened(0.25)
			for pip in Capture.MAX_PROGRESS:
				cv.draw_rect(Rect2(center + Vector2(x + pip * 4, y), Vector2(3, 3)), Color(col, 1.0 if pip < progress[side] else 0.28))

static func _draw_sentry_path(cv: CanvasItem, s: Dictionary) -> void:
	if s["sentry_path"].is_empty():
		return
	for unit in s["units"]:
		if unit.get("type") != "sentry" or unit["side"] != "ally" or not unit["alive"]:
			continue
		var path: Array = s["sentry_path"].slice(s["sentry_step"])
		var returning: bool = unit["weak"]
		if returning:
			path = [s["sentry_origin"]]
			path.append_array(s["sentry_path"].slice(0, maxi(0, int(s["sentry_step"]) - 1)))
			path.reverse()
		var color := C_GOLD if returning else Color("#67e8f9")
		var previous: Vector2i = unit["cell"]
		for cell in path:
			var start := ORIGIN + (Vector2(previous) + Vector2(0.5, 0.5)) * CELL
			var end := ORIGIN + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
			cv.draw_line(start, end, color, 2.5, true)
			cv.draw_circle(end, 4.0, color)
			if returning and Board.on_supply("ally", cell):
				break
			previous = cell
		break

static func _draw_move_paths(cv: CanvasItem, s: Dictionary) -> void:
	for index in s["round_paths"]:
		var unit: Dictionary = s["units"][index]
		var cell: Vector2i = unit["cell"]
		var base: Color = {"infantry": C_OK, "heavy": Color("#dbb0ff"), "sentry": C_GOLD if unit["weak"] else Color("#67e8f9")}[unit["type"]]
		for next in s["round_paths"][index]:
			var color := C_GOLD if Movement.needs_crossing(cell, next) else base
			var start := ORIGIN + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
			var end := ORIGIN + (Vector2(next) + Vector2(0.5, 0.5)) * CELL
			cv.draw_line(start, end, Color(C_BG, 0.84), 5.0, true)
			cv.draw_line(start, end, color, 3.0 if index == s["selected"] else 2.0, true)
			cv.draw_circle(end, 5.0, C_BG, true, -1.0, true)
			cv.draw_circle(end, 3.4, color, true, -1.0, true)
			cell = next

static func _visual_hp(unit: Dictionary, s: Dictionary) -> int:
	return int(s["piece_fx"].get(unit["id"], {}).get("hp", unit["hp"] if unit["alive"] else 0))

static func _draw_units(cv: CanvasItem, s: Dictionary, pieces: Array[RobotPresentation], board_transform: Transform2D) -> Dictionary:
	var units: Array = s["units"]
	var muzzles := {}
	var drafting: bool = s["phase"] == "interact"
	var full_board: bool = s["board_area"] == Tutorial.FULL_BOARD
	for i in units.size():
		var unit: Dictionary = units[i]
		if unit.is_empty() or not s["board_area"].has_point(unit["cell"]):
			continue
		var drag: Dictionary = s["board_drag"]
		if drag.get("kind") == "deploy" and drag["unit"] == i:
			continue
		var hp := _visual_hp(unit, s)
		var pose: Dictionary = s["motion"].pose(unit)
		var order: Dictionary = s["drafts"].get(i, {})
		if hp > 0 and s["phase"] in ["interact", "resolve"] and order.has("cell") and order["cell"] != unit["cell"]:
			pose["heading"] = Vector2(order["cell"] - unit["cell"]).angle()
		var cell := Vector2(unit["cell"]) if hp <= 0 else Vector2(pose["cell"])
		var center := ORIGIN + cell * CELL + Vector2.ONE * (CELL / 2.0 - 1.0)
		var local_numbers: bool = not s["lesson"].is_empty() or s["phase"] in ["deploy", "sentry_setup"]
		var order_ring_open: bool = (
			i == s["selected"] and drafting
			and not s["log_open"] and not s["aiming"] and s["attack_preview"].is_empty()
		)
		var options := {
			"cover": _tunnel_cover(cell) if full_board or hp <= 0 else 0.0,
			"motion_elapsed": s["motion"].elapsed,
			"selected": i == s["selected"] and s["grid_focus"],
			"clock": s["guide_time"],
			"show_overheat": s["phase"] != "resolve",
			"burst": s.get("status_bursts", {}).get(unit["id"], {}),
			"assembly_flash": s["assembly_flash"],
			"show_numbers": (local_numbers and not order_ring_open) or (unit["side"] != "ally" and unit["cell"] == s["hover"]),
			"waiting_move": s["unplanned_units"].has(i),
			"evade_draft": drafting and order.get("evade", false),
			"wreck_label": _wreck_label(unit, s) if hp <= 0 else "",
		}
		var reaction: Dictionary = s["piece_fx"].get(unit["id"], {})
		var muzzle := pieces[i].draw_board(cv, board_transform, center, unit, hp, pose, reaction, options)
		if not unit.has("glyph"):
			muzzles[unit["id"]] = muzzle
	return muzzles

static func _wreck_label(unit: Dictionary, s: Dictionary) -> String:
	if s["lesson"].is_empty() and unit["cell"] != s["hover"]:
		return ""
	var revives: bool = s["lesson"].is_empty() or (s["lesson"] == "final_battle" and unit["side"] == "ally")
	if revives and (unit["side"] == "ally" or s["auto_mode"]) and s["phase"] not in ["over", "lesson_done"]:
		var wait := RoundRules.revive_remaining(unit, s["round_no"], s["st"])
		return "本回合末复活" if wait == 0 else "复活等待 %d" % wait
	return "阵亡 · 阻路"

static func _tunnel_cover(cell: Vector2) -> float:
	var distance := 1.0
	for id: String in Board.TUNNEL:
		distance = minf(distance, cell.distance_to(Vector2(Board.cell(id))))
	return 1.0 - smoothstep(0.1, 0.65, distance)

static func _draw_tracers(cv: CanvasItem, s: Dictionary, board_transform: Transform2D, muzzles: Dictionary) -> void:
	for trace: Dictionary in s["tracers"]:
		var a := ORIGIN + (Vector2(trace["from"]) + Vector2.ONE * (0.5 - 1.0 / CELL)) * CELL
		var b := ORIGIN + (Vector2(trace["to"]) + Vector2.ONE * (0.5 - 1.0 / CELL)) * CELL
		var muzzle: Vector2 = muzzles.get(trace.get("unit_id"), a + a.direction_to(b) * 15.0)
		BattleEffects.pellet(cv, board_transform, trace, a, b, muzzle)

static func _draw_damage_numbers(cv: CanvasItem, s: Dictionary) -> void:
	var area: Rect2i = s["board_area"]
	# Draw after the tunnel roof so a visible unit's health feedback stays legible.
	for trace: Dictionary in s["tracers"]:
		var cell: Vector2i = trace["to"]
		if float(trace["t"]) < 1.0 or trace.get("damage", 0) <= 0 or not area.has_point(cell):
			continue
		var clear_side := 0.0
		if s["units"].any(func(unit: Dictionary) -> bool: return unit.get("cell") == cell + Vector2i.UP):
			clear_side = -1.0 if cell.x == area.end.x - 1 else 1.0
		BattleEffects.damage_number(cv, board_center(cell, area), trace, clear_side)

static func _draw_battle_log(cv: CanvasItem, s: Dictionary) -> void:
	var pages := log_page_count(s)
	var page := mini(int(s["log_page"]), pages - 1)
	_text(cv, Vector2(PANEL_LEFT, 128), "战报", 19, C_GOLD)
	_text(cv, Vector2(976, 126), "%d / %d　·　%d : %d" % [s["round_no"], Board.MAX_ROUND, s["ctl_ally"], s["ctl_enemy"]], 14, C_TEXT, 160, HORIZONTAL_ALIGNMENT_RIGHT)
	var offset := page * LOG_PAGE_SIZE
	var lines: Array = s["logs"].slice(offset, offset + LOG_PAGE_SIZE)
	if lines.is_empty():
		_text(cv, Vector2(PANEL_LEFT, 173), "暂无战报", 14, C_DIM)
	for i in lines.size():
		_text(cv, Vector2(PANEL_LEFT, 167 + i * 25), "· " + str(lines[i]), 13, C_TEXT, PANEL_CONTENT)
	_center(cv, Rect2(772, 410, 264, 30), "%d / %d" % [page + 1, pages], 13, C_DIM)

static func _draw_qte(cv: CanvasItem, s: Dictionary) -> void:
	var q: Dictionary = s["qte"]
	if q.is_empty() or s["phase"] != "terrain":
		return

	var result: String = q.get("result", "")
	var ink := C_ACTION
	var status := "按住右移 · 松开左移"
	if q["demo"]:
		status = "演示 · 校准带跟踪信号"
	if result == "success":
		ink = C_OK
		status = "装配完成 · 待首发激活" if q["match"] else "装配完成"
	elif result == "failed":
		ink = Color("#ff888c")
		status = "装配失败 · 下回合可重试" if q["match"] else "装配失败 · 可重新练习"
	cv.draw_rect(cv.get_viewport_rect(), Color("#080f1c", 0.77))
	var panel := Rect2(237, 209, 706, 324)
	cv.draw_rect(panel.grow(3), Color("#091424"))
	cv.draw_rect(panel, Color("#142439"))
	cv.draw_rect(panel, Color(ink, 0.52), false)
	cv.draw_line(panel.position + Vector2(0, 2), panel.position + Vector2(119, 2), ink, 3.0)
	cv.draw_line(panel.end - Vector2(0, 2), panel.end - Vector2(119, 2), ink, 3.0)
	_text(cv, Vector2(272, 255), "发射机构校准", 28, C_TEXT)
	var unit: Dictionary = q["unit"]
	var mode: String = AI.LEVELS[s["ai_level"]] if q["match"] else "教学"
	_text(cv, Vector2(714, 251), "%s · %s 工作台" % [mode, Board.cid(unit["cell"])], 15, ink, 185, HORIZONTAL_ALIGNMENT_RIGHT)
	cv.draw_line(Vector2(269, 272), Vector2(907, 272), C_LINE)
	var portrait := Rect2(274, 287, 164, 203)
	cv.draw_rect(portrait, Color("#0c1929"))
	ArenaArt.draw_portrait(cv, portrait.grow(-8), "heavy")
	cv.draw_rect(portrait, Color(ink, 0.32), false)
	var t: float = s["guide_time"]
	var scan_y := portrait.position.y + fposmod(t * 65.0, portrait.size.y)
	if result.is_empty():
		cv.draw_line(Vector2(portrait.position.x + 5, scan_y), Vector2(portrait.end.x - 5, scan_y), Color(ink, 0.32), 1.0)
	else:
		var duration := Qte.SUCCESS_HOLD if result == "success" else Qte.FAILURE_HOLD
		var pulse := clampf(float(q["remaining"]) / duration, 0.0, 1.0)
		cv.draw_rect(portrait, Color(ink, pulse * 0.16))
		cv.draw_rect(panel.grow(7.0 * (1.0 - pulse)), Color(ink, pulse * 0.38), false, 2.0)
	_text(cv, Vector2(472, 305), status, 19, ink if not result.is_empty() else C_TEXT)
	if result.is_empty() and not q["demo"]:
		_text(cv, Vector2(472, 324), "让校准带持续覆盖信号", 13, C_DIM)
	var bar := Rect2(483, 340, 408, 28)
	var width := bar.size.x * float(q["width"])
	var center_x := bar.position.x + bar.size.x * float(q["center"])
	var zone := Rect2(Vector2(center_x - width * 0.5, bar.position.y), Vector2(width, bar.size.y))
	var tracking := Qte.tracking(q)
	var zone_ink := C_OK if tracking else C_ACTION
	cv.draw_rect(bar.grow(10), Color("#0a1726"))
	cv.draw_rect(bar.grow(10), C_LINE, false)
	cv.draw_rect(zone, Color(zone_ink, 0.33))
	for i in 21:
		var x := bar.position.x + i * bar.size.x / 20.0
		var tall := 20.0 if i % 5 == 0 else 9.0
		var tick := Color(zone_ink, 0.76) if x >= zone.position.x and x <= zone.end.x else Color("#3f5971")
		cv.draw_line(Vector2(x, bar.get_center().y - tall * 0.5), Vector2(x, bar.get_center().y + tall * 0.5), tick)
	cv.draw_rect(zone, zone_ink, false, 1.5)
	var signal_pos := Vector2(bar.position.x + bar.size.x * float(q["target"]), bar.get_center().y)
	var diamond := PackedVector2Array([signal_pos + Vector2(0, -10), signal_pos + Vector2(10, 0),
		signal_pos + Vector2(0, 10), signal_pos + Vector2(-10, 0)])
	cv.draw_colored_polygon(diamond, C_GOLD)
	cv.draw_circle(signal_pos, 3.0, C_BG)
	var progress: float = q["progress"]
	var meter := Rect2(472, 421, 430, 14)
	_text(cv, Vector2(472, 411), "装配进度", 14, C_DIM)
	_text(cv, Vector2(826, 411), "%d%%" % floori(progress * 100.0), 14, zone_ink, 76, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 20:
		var segment := Rect2(meter.position + Vector2(i * 21.6, 0), Vector2(19, meter.size.y))
		cv.draw_rect(segment, Color("#263a50"))
		segment.size.x *= clampf(progress * 20 - i, 0.0, 1.0)
		cv.draw_rect(segment, ink if not result.is_empty() else zone_ink)
	_bar(cv, Rect2(472, 444, 430, 3), 1.0 - float(q["elapsed"]) / Qte.ATTEMPT_TIME, C_GOLD)

static func _sentry_setup_lines(s: Dictionary) -> Array:
	var lines := [
		"开局设置哨兵移动",
		"按住哨兵，从当前位置沿高亮棋格画路线。",
		"每回合按功率走几步，抵达终点后驻守。",
		"受阻或跨越失败时停下，下一回合继续。",
		"也可完全交给 AI 移动。开火与规避始终由 AI 决定。",
		"已规划 %d 步  ·  哨兵构型 %s" % [s["sentry_path"].size(), Catalog.spec_name(s["sentry_spec"])],
	]
	if s["lesson"] == "roles":
		lines.append("标准对局开局 %d 发，哨兵局内不能补弹。" % Catalog.STATS["sentry"]["ammo"])
	return lines

static func _draw_chrome(cv: CanvasItem) -> void:
	var size := cv.get_viewport_rect().size
	for x in range(-760, int(size.x), 64):
		cv.draw_line(Vector2(x, size.y), Vector2(x + 560, 0), Color(C_ALLY, 0.05), 1.0, true)
	cv.draw_rect(Rect2(0, 0, size.x * 0.5, 4), C_ALLY)
	cv.draw_rect(Rect2(size.x * 0.5, 0, size.x * 0.5, 4), C_ENEMY)

static func _prep_spec(s: Dictionary, type: String) -> String:
	var build: Dictionary = s["prep_build"]
	return build["spec"] if type == "infantry" else build["sentry_spec"]

static func _prep_status(s: Dictionary, type: String) -> String:
	if type == "heavy":
		return "固定配置"
	var spec := _prep_spec(s, type)
	if spec.is_empty():
		return "待选构型"
	if type == "infantry":
		return Catalog.spec_name(spec) + " · 已配置"
	return Catalog.spec_name(spec)

static func _prep_panel(cv: CanvasItem, rect: Rect2, accent: Color = C_ALLY) -> void:
	cv.draw_rect(rect, C_PANEL)
	cv.draw_rect(rect, C_LINE, false)
	cv.draw_line(rect.position, rect.position + Vector2(54, 0), accent, 2)

static func _draw_prep(cv: CanvasItem, s: Dictionary, pieces: Array[RobotPresentation]) -> void:
	var enemy: bool = s["prep_side"] == "enemy"
	var build: Dictionary = s["prep_build"]
	var accent := C_ENEMY if enemy else C_ALLY
	var title := "敌方构型" if enemy else "我方构型"
	if s["match_mode"] == "showcase":
		title = "红方构型" if enemy else "蓝方构型"
	_text(cv, Vector2(40, 66), title, 37, C_TEXT)
	var label := "教学模拟实战" if s["lesson"] == "final_battle" else "标准对局"
	if s["match_mode"] == "field":
		label = "实战 · " + AI.LEVELS[s["ai_level"]]
	elif s["match_mode"] == "showcase":
		label = "AI 对局 · 观战"
	_text(cv, Vector2(42, 95), label, 15, C_ENEMY if enemy else C_DIM)
	var active: String = s["prep_unit"]
	if active.is_empty():
		for i in PREP_TYPES.size():
			var type: String = PREP_TYPES[i]
			var x := 40.0 + i * 370.0
			var card := Rect2(x, 164, 350, 424)
			var hovering := card.has_point(s["pointer"])
			_prep_panel(cv, card, accent.lightened(0.32) if hovering else accent)
			ArenaArt.draw_portrait(cv, Rect2(x + 16, 176, 318, 315), type, _prep_spec(s, type))
			ButtonArt.draw_plate(cv, Rect2(x + 12, 509, 326, 69),
				ButtonArt.Scene.PREPARATION, accent, true, hovering, false)
			_text(cv, Vector2(x + 43, 546), Catalog.STATS[type]["name"], 25, C_TEXT)
			_text(cv, Vector2(x + 140, 544), _prep_status(s, type), 15, accent.lightened(0.30))
			if type == "infantry":
				var profile := "%s · %s" % [Catalog.INFANTRY_CHASSIS[build["infantry_chassis"]]["name"],
					Catalog.INFANTRY_LAUNCHER[build["infantry_launcher"]]["name"]]
				_text(cv, Vector2(x + 140, 566), profile, 14, C_DIM, 173)
		_text(cv, Vector2(40, 627), "点击单位查看或配置", 16, C_DIM)
	else:
		_prep_panel(cv, Rect2(40, 189, 362, 459), accent)
		_prep_panel(cv, Rect2(416, 189, 362, 459), accent)
		_prep_panel(cv, Rect2(792, 189, 348, 459), accent)
		_text(cv, Vector2(58, 226), Catalog.STATS[active]["name"] + "配置", 22, C_TEXT)
		var spec := _prep_spec(s, active)
		ArenaArt.draw_portrait(cv, Rect2(430, 210, 334, 416), active, spec)
		if not spec.is_empty() or active == "heavy":
			var preview := Vector2(722, 587)
			cv.draw_circle(preview, 25, C_BG)
			cv.draw_arc(preview, 25, 0.0, TAU, 36, accent, 1.5, true)
			pieces[PREP_TYPES.find(active)].draw_body(cv, Transform2D.IDENTITY, preview,
				{"type": active, "spec": spec}, PI * 0.5)
			_center(cv, Rect2(688, 615, 68, 22), "棋子预览", 13, C_DIM)
		_draw_prep_stats(cv, s, active)
		if active == "heavy":
			_text(cv, Vector2(58, 260), "固定配置，无需额外设置。", 16, C_DIM)
			_text(cv, Vector2(58, 297), "可进工作台，无法进入高地与隧道。", 15, C_DIM)
			_text(cv, Vector2(58, 330), "外观样片使用英雄机器人。", 15, C_DIM)
			if s["lesson"].is_empty():
				_text(cv, Vector2(58, 370), "在己方工作台装配，首发有效后强化至 450 HP。", 14, C_DIM, 325)
		else:
			_text(cv, Vector2(58, 257), "地形构型", 15, C_DIM)
		if active == "infantry":
			_text(cv, Vector2(58, 348), "底盘", 15, C_DIM)
			if spec in ["balance", "dogleg"]:
				var profile := {"type": "infantry", "spec": spec}
				var role := "机动抢点" if spec == "balance" else "稳定交战"
				var hint := "%s · 命中 %.0f%% · 规避 +%.0f%%" % [
					role, Combat.base_hit_of(profile, s["st"]), Combat.evade_bonus(profile, s["st"]) * 100.0]
				_text(cv, Vector2(58, 329), hint, 14, C_DIM)
			if spec == "balance":
				var thresholds: Array = Catalog.INFANTRY_TERRAIN_TRAITS[spec]["move_thresholds"]
				_text(cv, Vector2(58, 578), "移动功率门槛  2格 %d / 3格 %d / 4格 %d" % thresholds, 14, C_DIM)
			_text(cv, Vector2(58, 439), "发射机构", 15, C_DIM)
			_text(cv, Vector2(58, 526), "血量优先适合驻守，功率优先适合抢点。", 14, C_DIM)
			_text(cv, Vector2(58, 552), "爆发优先适合短交火，冷却优先适合持续输出。", 14, C_DIM, 326)
		elif active == "sentry":
			_text(cv, Vector2(58, 437), "开火与规避始终由 AI 决定。", 15, C_DIM)
			if not enemy:
				_text(cv, Vector2(58, 465), "确认初始站位后设置哨兵路线。", 15, C_DIM)
	var missing := _prep_missing(s)
	_text(cv, Vector2(612, 707), "出战后锁定本局配置" if missing.is_empty() else missing, 15, C_DIM if missing.is_empty() else C_GOLD, 296)
	_draw_buttons(cv, s)

static func _draw_prep_stats(cv: CanvasItem, s: Dictionary, type: String) -> void:
	var build: Dictionary = s["prep_build"]
	var unit := Units.make("", "ally", type, "A1", int(s["st"]["powerStart"]))
	unit["spec"] = _prep_spec(s, type)
	if s["lesson"].is_empty():
		Units.prepare_standard(unit)
	if type == "infantry":
		Units.configure_infantry(unit, build["infantry_chassis"], build["infantry_launcher"])
	var terrain: String = "工作台" if type == "heavy" else Catalog.SPEC_TERRAIN_LABELS.get(_prep_spec(s, type), "待选构型")
	var rows := [
		["最大生命", "%d HP" % unit["max_hp"], unit["max_hp"], 450],
		["地形通行", terrain, 0, 0],
		["开局功率 / 上限", "%d / %d" % [unit["power"], Units.power_cap(unit)], unit["power"], Units.power_cap(unit)],
		["首回合移动", "%d 格" % Movement.move_budget(unit, s["st"]), Movement.move_budget(unit, s["st"]), 4 if unit["spec"] == "balance" else 3],
		["单发伤害", str(unit["dmg"]), unit["dmg"], 200],
		["射程", "%d 格" % Catalog.attack_range(type), Catalog.attack_range(type), Board.SIZE],
		["初始弹药", "%d 发" % unit["ammo"], unit["ammo"], 80],
		["单轮发弹上限", "%d 发" % unit["shots"], unit["shots"], 15],
		["热量上限", str(unit["heat_max"]), unit["heat_max"], 50],
		["回合末散热", str(unit["cooling"]), unit["cooling"], 8],
	]
	if unit.get("assembly") == "unassembled":
		rows.insert(4, ["发射机构", "未装配", 0, 0])
		rows[5][0] = "装配后单发伤害"
		rows[8][0] = "激活后单轮上限"
	var power_recovery := Units.power_recovery(unit, s["st"])
	rows.insert(4, ["回合末恢复功率", "+%d" % power_recovery, power_recovery, Catalog.INFANTRY_CHASSIS["power"]["power_regen"]])
	_text(cv, Vector2(812, 226), "开局属性", 22, C_TEXT)
	for i in rows.size():
		var y := 257.0 + 34.0 * i
		var row: Array = rows[i]
		_text(cv, Vector2(812, y), row[0], 14, C_DIM)
		_text(cv, Vector2(1014, y), row[1], 15, C_ACTION, 106, HORIZONTAL_ALIGNMENT_RIGHT)
		if row[3] > 0:
			_bar(cv, Rect2(812, y + 7, 308, 4), clampf(float(row[2]) / float(row[3]), 0.0, 1.0), C_ACTION)
		else:
			cv.draw_rect(Rect2(812, y + 7, 308, 2), C_LINE)

static func _draw_prep_board(cv: CanvasItem, s: Dictionary, pieces: Array[RobotPresentation]) -> void:
	var deploying: bool = s["phase"] == "deploy"
	_text(cv, Vector2(40, 56), "布置初始站位" if deploying else "哨兵开局路线", 30, C_TEXT)
	_prep_panel(cv, Rect2(652, 88, 504, 608))
	var board_state := s.duplicate()
	board_state["fog"] = false
	var setup_units := []
	for i in s["units"].size():
		var unit: Dictionary = s["units"][i]
		setup_units.append(unit if unit.get("side") == "ally" and (not deploying or s["deployment"].has(i)) else {})
	board_state["units"] = setup_units
	var scale := PREP_ROUTE_CELL / CELL
	var board_transform := Transform2D(0.0, Vector2.ONE * scale, 0.0, PREP_ROUTE_ORIGIN - ORIGIN * scale)
	cv.draw_set_transform_matrix(board_transform)
	_draw_board(cv, board_state)
	var drag: Dictionary = s["board_drag"]
	if deploying and not drag.is_empty():
		for cell: Vector2i in drag["allowed"]:
			var target := Rect2(ORIGIN + Vector2(cell) * CELL + Vector2.ONE * 3, Vector2.ONE * (CELL - 9))
			var highlight: bool = cell == drag["cell"]
			cv.draw_rect(target, Color(C_OK, 0.32 if highlight else 0.14))
			cv.draw_rect(target, Color(C_OK, 0.92 if highlight else 0.58), false, 1.5)
	_draw_units(cv, board_state, pieces, board_transform)
	_draw_tunnel_roofs(cv, board_state)
	_draw_control_zones(cv, board_state)
	cv.draw_set_transform(Vector2.ZERO)
	var lines := []
	if deploying:
		lines = ["从右侧工作区拖动棋子到己方补给区。", "部署全部三台后确认站位。"]
		for i in PREP_TYPES.size():
			var unit: Dictionary = s["units"][i]
			var row := deploy_slot(i)
			var placed: bool = s["deployment"].has(i)
			ButtonArt.draw_plate(cv, row, ButtonArt.Scene.PREPARATION, C_ACTION, true,
				row.has_point(s["pointer"]), drag.get("unit", -1) == i)
			var icon_center := row.position + Vector2(35, 31)
			cv.draw_circle(icon_center, 24, C_BG, true, -1, true)
			if not placed and drag.get("unit", -1) != i:
				cv.draw_arc(icon_center, 24, 0, TAU, 36, C_ACTION, 1.5, true)
				pieces[i].draw_body(cv, Transform2D.IDENTITY, icon_center, unit, -PI * 0.5)
			_text(cv, row.position + Vector2(70, 36), unit["name"], 17, C_TEXT)
			_text(cv, row.position + Vector2(row.size.x - 116, 36), Board.cid(unit["cell"]) if placed else "待部署", 15, C_ACTION, 104, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		lines = [
			"路线规划 · " + Catalog.spec_name(s["sentry_spec"]),
			"从 %s 按住哨兵，沿相邻格画线。" % Board.cid(s["units"][s["selected"]]["cell"]),
			"续画时从路线末端开始，沿原路回划可撤步。",
			"开局后按行动力分回合执行，抵达终点后驻守。",
			"复活后沿已走路段原路返回己方补给区。",
			"已规划 %d 步" % s["sentry_path"].size(),
		]
	for i in lines.size():
		_text(cv, Vector2(PANEL_LEFT, 129 + i * 34), lines[i], 18 if i == 0 else 14, C_TEXT if i == 0 else C_DIM, PANEL_CONTENT)
	_draw_buttons(cv, s)
	if deploying and not drag.is_empty():
		var point: Vector2 = drag["point"]
		var valid: bool = drag["cell"] in drag["allowed"]
		var color := C_OK if valid else C_ENEMY
		cv.draw_circle(point, 25, C_BG, true, -1, true)
		cv.draw_arc(point, 25, 0.0, TAU, 40, color, 2.2, true)
		pieces[drag["unit"]].draw_body(cv, Transform2D.IDENTITY, point, s["units"][drag["unit"]], -PI * 0.5)

static func _draw_buttons(cv: CanvasItem, s: Dictionary) -> void:
	var tooltip := {}
	var context := ButtonArt.scene_for(s)
	var pointer: Vector2 = s["pointer"]
	var animating: bool = s["motion"].is_playing() or s["lesson_volley_playing"]
	for b: Dictionary in buttons(s):
		var id: String = b["id"]
		if s["phase"] == "spec" and s["prep_unit"].is_empty() and id in ["prep_infantry", "prep_sentry", "prep_heavy"]:
			continue
		var rect: Rect2 = b["rect"]
		var on: bool = b["enabled"] and not animating
		var hovered := button_contains(b, pointer)
		var selected: bool = b.get("active", false)
		var primary := selected or id in PRIMARY_BUTTONS
		var accent := _button_accent(s, b, context)
		if b.has("icon"):
			var center := rect.get_center()
			var ink := Color("#e1f1ff") if on else Color("#7f91a9")
			if on and (primary or hovered or b["icon"] == "attack"):
				ink = accent.lightened(0.23)
			ButtonArt.draw_socket(cv, rect, accent, on, hovered, primary)
			if not ButtonArt.draw_icon(cv, center, b["icon"], ink):
				_center(cv, rect, b["icon"], 15, ink)
			if center.y == 709 and (id == "end_move" or (not s["lesson"].is_empty() and id != "undo_move")):
				_center(cv, Rect2(center.x - 66, 732, 132, 18), b["label"], 12, ink)
			elif hovered:
				tooltip = b
			continue
		ButtonArt.draw_plate(cv, rect, context, accent, on, hovered, primary)
		var text_color := Color("#8798b1") if not on else (accent.lightened(0.43) if primary else C_TEXT)
		if b.has("choice_icon"):
			var pos := rect.get_center() + Vector2(-52, 5)
			ButtonArt.draw_resource_value(cv, pos, b["choice_icon"], "×%d" % b["quantity"], text_color, 14)
			ButtonArt.draw_resource_value(cv, pos + Vector2(59, 0), "gold", str(b["cost"]), C_GOLD if on else text_color, 14)
			if hovered:
				tooltip = b
			continue
		var font_size := 16
		if context == ButtonArt.Scene.NAVIGATION and s["phase"] == "menu":
			font_size = 21 if rect.size.y >= 50 else 17
		elif context == ButtonArt.Scene.RESULT:
			font_size = 19
		if selected and (context == ButtonArt.Scene.PREPARATION or s["phase"] == "settings"):
			ButtonArt.draw_icon(cv, rect.position + Vector2(17, rect.size.y * 0.5), "check", text_color, 16)
			var label_rect := Rect2(rect.position + Vector2(18, 0), rect.size - Vector2(18, 0))
			_center(cv, label_rect, b["label"], font_size, text_color, Typeface.BODY)
		else:
			_center(cv, rect, b["label"], font_size, text_color, Typeface.BODY)
	if not tooltip.is_empty():
		_draw_button_tooltip(cv, tooltip)

static func _button_accent(s: Dictionary, b: Dictionary, context: ButtonArt.Scene) -> Color:
	if context == ButtonArt.Scene.RESULT:
		return MatchResult.accent_for(s["winner"]) if b["id"] == "restart" else MatchResult.MUTED
	if s["phase"] == "spec" and s["prep_side"] == "enemy":
		return C_ENEMY.lightened(0.22)
	if b["id"] == "end_move" and s["confirm_stationary"]:
		return C_GOLD
	if b.get("icon") == "attack":
		return C_ENEMY.lightened(0.28)
	return C_ACTION

static func _draw_button_tooltip(cv: CanvasItem, button: Dictionary) -> void:
	var rect: Rect2 = button["rect"]
	var text: String = button["label"]
	var width := maxf(112.0, Typeface.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 27.0)
	var x := clampf(rect.get_center().x - width * 0.5, 12.0, cv.get_viewport_rect().end.x - width - 12.0)
	var anchor := Rect2(x, maxf(rect.position.y - 34.0, 6.0), width, 28.0)
	ButtonArt.draw_plate(cv, anchor, ButtonArt.Scene.BATTLE, C_ACTION, true, false, false)
	_center(cv, anchor, text, 14, C_TEXT)
