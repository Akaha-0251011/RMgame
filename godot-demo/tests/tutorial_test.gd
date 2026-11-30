extends SceneTree
# 通过界面按钮和棋盘点击验证课程与攻防分支。

const GameScene := preload("res://main.tscn")
const View := preload("res://scripts/ui/view.gd")
const Board := preload("res://scripts/core/board.gd")
const AI := preload("res://scripts/core/ai.gd")
const Tutorial := preload("res://scripts/core/tutorial.gd")
const Qte := preload("res://scripts/core/qte.gd")
const Combat := preload("res://scripts/core/combat.gd")
const Capture := preload("res://scripts/core/capture.gd")
const Movement := preload("res://scripts/core/movement.gd")
const Settings := preload("res://scripts/core/settings.gd")
const Vision := preload("res://scripts/core/vision.gd")
const Units := preload("res://scripts/core/units.gd")
const RoundRules := preload("res://scripts/core/round_rules.gd")
const MatchResult := preload("res://scripts/ui/match_result.gd")

var game: Node2D
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _click(at: Vector2) -> void:
	_mouse_button(at, true)
	_mouse_button(at, false)

func _mouse_button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	game._unhandled_input(event)

func _button(id: String) -> void:
	if id == "deploy_confirm" and game.phase == "deploy" and game.deployment.is_empty():
		_deploy_default_positions()
	if id == "end_buy" and game.phase == "move":
		return
	for button in View.buttons(game.snapshot()):
		if button["id"] == id and button["enabled"]:
			_click(button["rect"].get_center())
			return
	_expect(false, "Button unavailable: " + id)

func _deploy_default_positions() -> void:
	for i in 3:
		var start := View.deploy_slot(i).get_center()
		_mouse_button(start, true)
		_mouse_button(_cell_point(["B1", "A2", "B2"][i]), false)

func _cell_point(id: String) -> Vector2:
	return View.board_center(Board.cell(id), game.snapshot()["board_area"], game.prep_route_edit)

func _lesson_target(id: String, count: int = 0) -> void:
	_button("attack_mode")
	_cell(id)
	if game.attack_preview.is_empty():
		return
	while count > 0 and game.attack_preview["count"] != count:
		var before: int = game.attack_preview["count"]
		_button("attack_add_one" if before < count else "attack_remove_one")
		if game.attack_preview["count"] == before:
			break
	_button("attack_confirm")

func _drag_cells(cells: Array[String]) -> void:
	_mouse_button(_cell_point(cells.front()), true)
	for id in cells.slice(1):
		var event := InputEventMouseMotion.new()
		event.position = _cell_point(id)
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		game._unhandled_input(event)
	_mouse_button(_cell_point(cells.back()), false)

func _touch_route(from: String, to: String, canceled: bool) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 2
	press.pressed = true
	press.position = _cell_point(from)
	game._unhandled_input(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = _cell_point(to)
	game._unhandled_input(drag)
	var release := InputEventScreenTouch.new()
	release.index = 2
	release.position = drag.position
	release.canceled = canceled
	game._unhandled_input(release)

func _cell(id: String) -> void:
	var path: Array = []
	if game.phase == "sentry_setup":
		path = game.sentry_path
	elif game.phase == "move":
		path = game.move_paths.get(game.selected, [])
	if game.phase in ["move", "sentry_setup"] and game.selected != -1 and game.reach.has(Board.cell(id)):
		var start: Vector2i = game.units[game.selected]["cell"] if path.is_empty() else path.back()
		_drag_cells([Board.cid(start), id])
	else:
		_click(_cell_point(id))

func _wait_for_resolution() -> void:
	var deadline := Time.get_ticks_msec() + 4000
	while game.busy and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(not game.busy, "The combat resolution must finish")

func _calibration_key(pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = pressed
	game._unhandled_input(key)

func _track_calibration() -> void:
	var previous: float = game.qte["target"]
	var held := true
	_calibration_key(held)
	for i in int(Qte.ATTEMPT_TIME * 60) + 1:
		if game.qte.has("result"):
			break
		var target: float = game.qte["target"]
		var speed := (target - previous) * 60.0
		var goal_speed := speed + (target - float(game.qte["center"])) * 5.0
		var hold_next := float(game.qte["velocity"]) < goal_speed
		if i > 0 and hold_next != held:
			held = hold_next
			_calibration_key(held)
		previous = target
		game._advance_qte(1.0 / 60.0)
	_calibration_key(false)

func _run() -> void:
	game = GameScene.instantiate()
	root.add_child(game)
	_expect(MatchResult.title_for("ally") == "蓝方胜利" and MatchResult.title_for("enemy") == "红方胜利",
		"The result must name the winning side in its battlefield color")
	_expect(MatchResult.title_for("draw") == "平局", "A draw must not name a winning side")
	_expect(MatchResult.reason_for("enemy", "我方控制度归零，失败") == "蓝方控制度归零",
		"Result reasons must use the same side names as the headline")
	_match_modes()
	_ai_levels()
	_opening_procurement_budget()
	_sentry_opening_path()
	await _stage_controls()
	_standard_routes()
	_staggered_routes()
	_corpse_on_planned_route()
	_highland_scoring()
	await _standard_orders()
	await _standard_heavy_activation()
	await _standard_match_to_result()
	_button("tutorial_menu")
	_button("infantry")
	_expect(game.phase == "lesson_intro" and game.assessment_stage == 0, "Infantry must start with an introduction")
	_button("lesson_intro_next")
	_expect(game.lesson == "movement", "Infantry introduction must lead directly to movement")
	_only_infantry()
	_cell("C2")
	_expect(game.units[0]["cell"] == Board.cell("B2"), "First step must guide the player to B3")
	_cell("B3")
	_cell("C3")
	_expect(game.units[0]["cell"] == Board.cell("B2") and game.move_paths[0].size() == 2, "Planning must not move the unit")
	_button("undo_move")
	_expect(not game._lesson_ready() and game.move_paths[0].size() == 1, "Undo must remove the last step")
	_cell("C3")
	_button("end_move")
	_expect(game.phase == "lesson_done" and game.units[0]["cell"] == Board.cell("B3") and game.units[0]["def_buff"] == 0, "Practice crossing failure must leave the unit at B3")
	_expect(not game.assessment_passed and game.unlocked_lesson == 2, "Finishing the demonstration must unlock combat without an assessment")
	_button("lesson_full_power")
	var area: Rect2i = game.snapshot()["board_area"]
	_expect(not area.has_point(Board.cell("E2")) and View.cell_at(_cell_point("E2"), area) == Vector2i(-1, -1),
		"Off-map tutorial cells must reject pointer input")
	_cell("B3")
	_cell("C3")
	_button("end_move")
	_expect(game.units[0]["cell"] == Board.cell("C3") and game.units[0]["def_buff"] > 0, "Full power must clear the same route")
	_button("lesson_next")
	_expect(game.lesson == "combat", "Next lesson must be combat")
	_only_infantry()

	_lesson_target("F3", 8)
	_lesson_target("F4")
	_expect(game.drafts[0]["cell"] == Board.cell("F4") and game.drafts[0]["count"] == 8, "Changing targets must preserve the draft amount")
	_lesson_target("F4", 7)
	_expect(game.drafts[0]["count"] == 7, "Draft amount must be reducible")
	_button("lesson_evade")
	_expect(game.drafts[0]["evade"] and game.drafts[0]["cell"] == Board.cell("F4") and game.drafts[0]["count"] == 7,
		"Adding evade must preserve the attack target and shot count")
	_button("lesson_evade")
	_expect(not game.drafts[0].has("evade") and game.drafts[0]["count"] == 7, "Canceling just evade must preserve the attack")
	_button("lesson_cancel")
	_expect(game.drafts.is_empty(), "Cancel must clear the current order")
	var first_target := _battle("F3", 8)
	_button("lesson_retry")
	var second_target := _battle("F4", 8)
	_expect(first_target[1] < 300 and first_target[2] == 300, "F3 should damage only the first enemy")
	_expect(second_target[1] == 300 and second_target[2] < 300, "F4 should damage only the second enemy")
	_button("lesson_retry")
	var conserve := _battle("F3", 2)
	_expect(first_target[0] == 0 and conserve[0] == 6, "Two rounds must save six ammo versus eight")
	_button("lesson_retry")
	_expect(_battle("F3", 2) == conserve, "Repeating the same plan must reproduce the outcome")
	_button("lesson_retry")
	_expect(not game.previous_result.is_empty(), "Retry must retain prior result for comparison")
	_button("lesson_evade")
	_button("lesson_confirm")
	_expect(game.phase == "lesson_done" and game.units[0]["evading"] and game.units[0]["ammo"] == 8 and game.units[0]["power"] == 30,
		"Defensive-only plans must preserve ammo and resolve incoming fire")
	_button("lesson_defense")
	_button("lesson_evade")
	_lesson_target("F4")
	_button("lesson_confirm")
	_expect(game.phase == "lesson_done" and game.unlocked_lesson == 2, "Defense must lead directly to blind-fire practice")
	_expect(game.units[0]["evading"] and game.units[0]["ammo"] == 7 and game.units[0]["heat"] == 1 and game.units[0]["power"] == 30,
		"Planning attack after evade must commit both orders on the same unit")
	for scenario in [["B3", 1, 0], ["C1", 1, 20], ["B4", 10, -1]]:
		_button("lesson_blind_next")
		var cell: String = scenario[0]
		_expect(not game.snapshot()["visible"].has(Board.cell(cell)), "Each blind-fire exercise must use a hidden tile")
		_expect(game.snapshot()["units"].slice(1).all(func(enemy: Dictionary) -> bool: return enemy.is_empty()), "Exercise must conceal enemy occupants")
		_button("attack_mode")
		_cell("D4")
		_expect(game.attack_preview.is_empty() and not game._lesson_ready(), "Only the designated tile may complete the exercise")
		_cell(cell)
		_button("attack_confirm")
		_expect(game.drafts[0]["count"] == scenario[1], "Blind exercise must use the configured volley size")
		_button("lesson_confirm")
		_expect(game.phase == "lesson_done" and game.units[0]["ammo"] == 0 and game.units[0]["heat"] == scenario[1] and (scenario[2] < 0 or game.damage_dealt["ally"] == scenario[2]),
			"Blind exercise must resolve the scripted damage on " + cell + " " + game.lesson_result)
	var stacked_result: String = game.lesson_result
	_button("lesson_retry")
	_lesson_target("B4")
	_button("lesson_confirm")
	_expect(game.lesson_result == stacked_result and game.units[1]["hp"] < game.units[1]["max_hp"] and game.units[2]["hp"] < game.units[2]["max_hp"] and game.damage_dealt["ally"] < 200,
		"Stacked exercise must reproduce hits on both targets and misses: " + stacked_result)
	print("TUTORIAL_BLIND_B4 ", stacked_result)
	_expect(game.unlocked_lesson == 3, "Completing blind-fire practice must unlock resource practice")
	_button("lesson_next")
	_expect(game.lesson == "reactor" and Combat.shot_capacity(game.units[0], game.st) == 3, "Resource lesson must start three shots below the heat cap")
	_lesson_target(Tutorial.REACTOR_TARGET, 2)
	_expect(not game._lesson_ready(), "A sub-cap salvo must leave the heat exercise open")
	_lesson_target(Tutorial.REACTOR_TARGET, 3)
	_button("lesson_confirm")
	_expect(game.assessment_stage == 1 and game.units[0]["overheat"] == 1 and Combat.shot_capacity(game.units[0], game.st) == 0, "Filling the heat bar must jam fire for the next round")
	_button("lesson_retry")
	_expect(game.assessment_stage == 0 and Combat.shot_capacity(game.units[0], game.st) == 3, "Retry must reset both lesson stages")
	_lesson_target(Tutorial.REACTOR_TARGET, 3)
	_button("lesson_confirm")
	_expect(game.units[0]["power"] == 34, "Power must recover before evade practice")
	_button("lesson_evade")
	_button("lesson_confirm")
	_expect(game.phase == "lesson_done" and game.units[0]["power"] == 13 and Combat.shot_capacity(game.units[0], game.st) > 0, "Evade must spend power, then recover power and reopen fire")
	_button("lesson_next")
	_expect(game.lesson == "economy", "Supply must follow heat and power")
	_only_infantry()
	game._buy("small")
	_expect(game.gold == 30 and game.units[0]["ammo"] == 8, "Field purchases must be rejected")
	_cell("B2")
	_button("buy_small")
	_expect(game.gold == 20 and game.units[0]["ammo"] == 18, "In-zone purchase must cost 10")
	_button("lesson_done")
	_button("lesson_next")
	_expect(game.lesson == "roles", "Roles must follow supply")
	_cell("A3")
	_cell("A4")
	_cell("B4")
	_button("sentry_follow")
	_expect(game.units[0]["cell"] == Board.cell("A4") and game.sentry_step == 2, "Tutorial must execute the first portion of the route")
	_cell("A5")
	_expect(game.drafts.is_empty() and game.units[0]["ammo"] == 3, "Sentry practice must reject manual orders")
	_button("lesson_confirm")
	_expect(game.units[0]["cell"] == Board.cell("B4") and game.damage_dealt["ally"] > 0 and game.units[0]["ammo"] == 1,
		"Sentry practice must continue its route and fire automatically")
	_expect(not game.assessment_passed and game.unlocked_lesson == 6, "Sentry practice must unlock heavy without an assessment")
	_button("lesson_next")
	_expect(game.lesson == "heavy" and game.units[0]["no_fire"], "Heavy practice must start unassembled")
	_cell("B1")
	_cell("A1")
	_button("end_move")
	_button("lesson_assemble")
	_expect(game.qte["width"] > 0.24, "Practice gives the player a wider control band")
	var pad := View.CALIBRATION_HOLD.get_center()
	_mouse_button(pad, true)
	game._advance_qte(0.2)
	_mouse_button(Vector2.ZERO, false)
	_expect(game.qte["started"] and not game.qte.has("pointer"), "Releasing the mouse outside the hold pad must stop pushing")
	game._advance_qte(Qte.ATTEMPT_TIME)
	_expect(game.qte.get("result") == "failed" and game.units[0]["no_fire"], "Failure must keep the weapon locked")
	game._advance_qte(Qte.FAILURE_HOLD)
	_expect(game.phase == "move", "Practice failure must allow a fresh attempt")
	_button("lesson_assemble")
	_track_calibration()
	_expect(game.qte.get("result") == "success", "Tracking the signal must complete practice")
	game._advance_qte(Qte.SUCCESS_HOLD)
	_expect(game.phase == "interact" and not game.units[0]["no_fire"], "Assembly must lead to firing")
	_lesson_target("A4", 2)
	_button("lesson_confirm")
	_expect(not game.assessment_passed and not game.units[1]["alive"] and game.unlocked_lesson == 7,
		"Destroying the target must unlock capture practice")
	_button("lesson_next")
	_capture_lesson()
	_button("lesson_next")
	await _final_battle()
	# 结束后可返回主菜单并进入标准对局。
	_button("tutorial_menu")
	_button("main_menu")
	game.new_game()
	_expect(game.phase == "spec" and game.units.size() == 6, "Standard game must still be available")
	print("TUTORIAL_TEST %s full=%s changed=%s conserve=%s" % ["OK" if failures == 0 else "FAILED", first_target, second_target, conserve])
	quit(0 if failures == 0 else 1)

func _battle(target: String, count: int) -> Array:
	_cell("D3")
	_lesson_target(target, count)
	_expect(game.units[0]["ammo"] == 8 and game.units[0]["heat"] == 0 and game.units[0]["power"] == 60, "Drafting must not spend resources")
	_button("lesson_confirm")
	_expect(game.phase == "lesson_done" and game.units[0]["heat"] == count, "Only confirmed shots must spend resources")
	return [game.units[0]["ammo"], game.units[1]["hp"], game.units[2]["hp"], game.units[0]["hp"]]

func _only_infantry() -> void:
	for unit in game.units:
		_expect(unit["type"] == "infantry", "A basic lesson must use only infantry")

func _open_standard_orders() -> void:
	game.new_game()
	_button("prep_infantry")
	_button("spec_tunnel")
	_button("prep_sentry")
	_button("spec_tunnel")
	_confirm_matching_builds()
	_button("deploy_confirm")
	_button("sentry_auto")
	_button("end_buy")
	_button("end_move")
	_expect(game.lesson.is_empty() and game.phase == "interact", "Standard play must enter order planning")
	for i in game.units.size():
		var unit: Dictionary = game.units[i]
		unit["cell"] = Board.cell(["D3", "H3", "E3", "D6", "E6", "H6"][i])
		unit["fired"] = 0
		unit["declared"] = "none"
		unit["evading"] = false
		unit["ammo"] = 8 if unit["type"] == "infantry" else (2 if unit["type"] == "heavy" else unit["ammo"])
		if unit["type"] == "heavy":
			unit["assembly"] = "active"
			unit["no_fire"] = false
	game.units[1]["ammo"] = 0
	game.st["baseHit"] = 500.0

func _standard_heavy_activation() -> void:
	game.new_game()
	_button("prep_infantry")
	_button("spec_tunnel")
	_button("prep_sentry")
	_button("spec_dogleg")
	_confirm_matching_builds()
	_button("deploy_confirm")
	_cell("A3")
	_button("sentry_follow")
	var heavy: Dictionary = game.units[2]
	var enemy_heavy: Dictionary = game.units[5]
	for index in [0, 2, 3, 5]:
		_expect(game.units[index]["ammo"] == 0, "Both infantry and both heavy units must start without allowed ammo")
	_expect(heavy["max_hp"] == 100 and Units.is_protected(heavy), "Unassembled heavy must start at 100 HP with supply protection")
	_cell("B2")
	_button("buy_big")
	_button("buy_big")
	_expect(Combat.shot_capacity(heavy, game.st) == 0, "Supplied but unassembled heavy cannot fire")
	_button("end_buy")
	_cell("B1")
	_cell("C1")
	_button("end_move")
	_cell("B2")
	game._on_button("assemble_heavy")
	_expect(heavy["assembly"] == "unassembled", "Assembly outside the workbench must be rejected")
	_button("resolve")
	await _wait_for_resolution()
	_button("end_buy")
	_cell("B2")
	_cell("A2")
	_cell("A1")
	_button("end_move")
	_cell("A1")
	_button("assemble_heavy")
	_expect(game.phase == "terrain" and heavy["assembly"] == "unassembled", "Selecting assembly opens calibration")
	_button("cancel_assembly")
	_expect(game.phase == "interact" and Units.can_assemble(heavy), "Canceling before input must leave the opportunity available")
	_button("assemble_heavy")
	_calibration_key(true)
	game._advance_qte(Qte.ATTEMPT_TIME)
	_calibration_key(false)
	_expect(game.qte.get("result") == "failed" and heavy["assembly"] == "unassembled", "Missing calibration must not install the launcher")
	game._advance_qte(Qte.FAILURE_HOLD)
	_expect(game.phase == "interact" and not Units.can_assemble(heavy), "A failed attempt closes calibration and blocks this round")
	game._on_button("assemble_heavy")
	_expect(game.qte.is_empty(), "Direct action cannot bypass the failed attempt")
	_button("resolve")
	await _wait_for_resolution()
	_button("end_buy")
	_button("end_move")
	_cell("A1")
	_expect(Units.can_assemble(heavy), "Assembly unlocks after the round advances")
	_button("assemble_heavy")
	_track_calibration()
	_expect(game.qte.get("result") == "success", "Tracking the signal must finish match calibration")
	_expect(heavy["assembly"] == "pending" and not Units.is_protected(heavy) and Combat.shot_capacity(heavy, game.st) == 0,
		"Assembly occupies the round and ends unassembled supply protection")
	game._advance_qte(Qte.SUCCESS_HOLD)
	_expect(game.phase == "interact", "Successful calibration returns to the combat phase")
	_button("resolve")
	await _wait_for_resolution()
	_button("end_buy")
	_button("end_move")
	_cell("A1")
	_button("attack_mode")
	_cell("A2")
	_button("attack_confirm")
	_expect(heavy["max_hp"] == 100 and Combat.shot_capacity(heavy, game.st) == 1, "Drafting the first shot must not activate the launcher")
	_button("resolve")
	await _wait_for_resolution()
	_expect(heavy["assembly"] == "active" and heavy["max_hp"] == 450 and heavy["ammo"] == 1,
		"The first shot must activate even when fired at an empty tile")
	_expect(enemy_heavy["assembly"] == "active" and enemy_heavy["max_hp"] == 450, "The opposing AI must buy, assemble and activate")
	game._on_button("main_menu")

func _standard_match_to_result() -> void:
	for route_mode in [false, true]:
		seed(2311)
		game.new_game()
		_button("prep_infantry")
		_button("spec_tunnel")
		_button("prep_sentry")
		_button("spec_dogleg")
		if route_mode:
			_confirm_matching_builds()
		else:
			_button("prep_start")
			_button("prep_enemy_random")
			_button("prep_start")
		_button("deploy_confirm")
		if route_mode:
			_cell("A3")
			_button("sentry_follow")
		else:
			_button("sentry_auto")
		_expect(game.sentry_ai != route_mode, "Preparation must commit the requested sentry movement mode")
		for turn in Board.MAX_ROUND:
			if game.phase == "over":
				break
			if game.phase not in ["buy", "move"]:
				_expect(false, "Each new round must open procurement or movement")
				break
			_button("end_buy")
			_button("end_move")
			_button("resolve")
			await _wait_for_resolution()
		_expect(game.phase == "over" and not game.over_msg.is_empty(), "Standard match from preparation must reach a result")
		print("STANDARD_MATCH route=", route_mode, " round=", game.round_no, " phase=", game.phase)
		_expect(View.buttons(game.snapshot()).is_empty(), "Result controls must wait for the entrance animation")
		# The result entrance starts after the last projectile finishes its playback.
		var deadline := Time.get_ticks_msec() + 10000
		while game.result_elapsed < MatchResult.ACTIONS_AT and Time.get_ticks_msec() < deadline:
			await process_frame
		_expect(game.result_elapsed >= MatchResult.ACTIONS_AT, "Result animation must unlock the controls")
		_button("toggle_log")
		_expect(game.log_open, "The result must allow viewing the battle log")
		_button("toggle_log")
		_expect(not game.log_open, "Closing the battle log must return to the result")
		_button("main_menu")
		_expect(game.phase == "menu" and game.result_elapsed < 0.0, "Leaving the result must reset the animation")

func _confirm_matching_builds() -> void:
	_button("prep_start")
	_button("prep_infantry")
	_button("spec_" + game.spec)
	_button("chassis_" + game.infantry_chassis)
	_button("launcher_" + game.infantry_launcher)
	_button("prep_sentry")
	_button("spec_" + game.sentry_spec)
	_button("prep_start")

func _match_modes() -> void:
	for level in AI.LEVELS:
		_button("field_menu")
		_button("field_" + level)
		_expect(game.match_mode == "field" and game.ai_level == level and not game.auto_mode, "Field matches must keep manual input and the selected level")
		_button("prep_infantry")
		_button("spec_dogleg")
		_button("prep_sentry")
		_button("spec_dogleg")
		_button("prep_start")
		_expect(game.phase == "deploy" and game.prep_side == "ally" and not game.enemy_build["spec"].is_empty(), "Field setup must assign the opponent automatically")
		_button("deploy_confirm")
		_button("sentry_auto")
		_button("end_buy")
		_expect(game.snapshot()["unplanned_units"] == [0, 2] and game.grid_focus, "Field movement must highlight both manually controlled units")
		_button("end_move")
		_expect(game.phase == "move" and game.confirm_stationary, "First confirmation must leave an escape from accidental stationary turns")
		_click(_cell_point("B2"))
		_click(_cell_point("B3"))
		_expect(not game.confirm_stationary and game.move_paths.size() == 1 and game.snapshot()["unplanned_units"].size() == 1, "A new route must clear the warning and mark only the remaining unit")
		_button("end_move")
		_button("end_move")
		_expect(game.phase == "interact" and not game.confirm_stationary and game.snapshot()["fog"], "Explicitly leaving a unit in place must proceed with fog intact")
		game.units[2]["cell"] = Board.cell("A1")
		game._select(2)
		_button("assemble_heavy")
		_expect(game.phase == "terrain" and game.qte.get("width") == Qte.LEVELS[level]["width"], "Live calibration must inherit the selected difficulty")
		_button("cancel_assembly")
		game._on_button("main_menu")
	_button("ai_showcase")
	_expect(game.phase == "spec" and game.prep_side == "ally" and not game.auto_mode,
		"AI showcase must wait for blue configuration")
	_button("prep_infantry")
	_button("spec_balance")
	_button("prep_sentry")
	_expect(View.buttons(game.snapshot()).all(func(button: Dictionary) -> bool: return button["id"] != "spec_balance"),
		"Balance must be offered only to infantry")
	_button("spec_tunnel")
	_button("prep_start")
	_expect(game.phase == "spec" and game.prep_side == "enemy" and not game.auto_mode,
		"AI showcase must wait for red configuration")
	_button("prep_enemy_random")
	_button("prep_infantry")
	_button("spec_dogleg")
	_button("prep_sentry")
	_button("spec_dogleg")
	_button("prep_start")
	_expect(game.match_mode == "showcase" and game.auto_mode and not game.snapshot()["fog"], "AI showcase must automate both teams and reveal the board")
	_expect(game.units[0]["spec"] == "balance" and game.units[1]["spec"] == "tunnel"
		and game.units[3]["spec"] == "dogleg" and game.units[4]["spec"] == "dogleg",
		"AI showcase must keep each team's confirmed configurations")
	_expect(Movement.can_enter(game.units[0], "plain") and not Movement.can_enter(game.units[0], "tunnel")
		and Movement.can_enter(game.units[0], "highland"), "Balance infantry must enter highland but not tunnels")
	game._auto_step()
	_expect(View.buttons(game.snapshot()).all(func(button: Dictionary) -> bool: return button["id"] in ["main_menu", "toggle_log"]), "Showcase must expose spectator controls only")
	_button("main_menu")

func _ai_levels() -> void:
	var shooter := Units.make("E1", "enemy", "infantry", "E4", 100)
	var target := Units.make("P1", "ally", "infantry", "D4", 60)
	for level in AI.LEVELS:
		var fresh := shooter.duplicate()
		fresh["heat"] = 24
		AI.declare_side([fresh, target], "enemy", game.st, "", -1, level)
		var expected := {"rookie": 3, "standard": 6, "veteran": 5}
		_expect(fresh["fired"] == expected[level], "AI level must change fire and heat decisions: " + level)
		_expect((fresh["overheat"] > 0) == (level == "standard"), "Veteran must avoid jamming on a healthy target")
	var rookie := Units.make("E1", "enemy", "infantry", "H4", 100)
	var standard := rookie.duplicate()
	AI.move_side([rookie], "enemy", game.st, 3, "", Callable(), "rookie")
	AI.move_side([standard], "enemy", game.st, 3, "", Callable(), "standard")
	_expect(rookie["moves_used"] == 1 and standard["moves_used"] > 1, "Rookie must give the player more time to contest control zones")

func _sentry_opening_path() -> void:
	game.new_game()
	_expect(game.prep_unit.is_empty(), "Preparation must begin with the roster overview")
	game._on_button("prep_start")
	_expect(game.phase == "spec", "Cannot start with unselected builds")
	_expect(game.infantry_chassis == "health" and game.infantry_launcher == "cooling", "An untouched setup should default to health and cooling")
	_button("prep_infantry")
	_button("chassis_power")
	_button("launcher_burst")
	_button("spec_dogleg")
	_button("spec_tunnel")
	_expect(game.phase == "spec" and game.spec == "tunnel", "Selecting infantry must leave a separate sentry choice")
	_button("prep_sentry")
	_button("spec_dogleg")
	_button("prep_heavy")
	_expect(game.infantry_chassis == "power" and game.infantry_launcher == "burst", "Unit switches must preserve the draft")
	_button("prep_start")
	_expect(game.prep_side == "enemy" and game.phase == "spec", "Ally confirmation must open a separate enemy setup")
	game._on_button("prep_start")
	_expect(game.phase == "spec", "Incomplete enemy builds must block deployment")
	var ally_build: Dictionary = game._ally_build()
	var random_builds := {}
	seed(2312)
	for attempt in 10:
		_button("prep_enemy_random")
		random_builds[str(game.enemy_build)] = true
	_expect(random_builds.size() > 1 and game._ally_build() == ally_build, "Randomizing enemy builds must leave all ally choices alone")
	_button("prep_infantry")
	_button("spec_dogleg")
	_button("chassis_health")
	_button("launcher_cooling")
	_button("prep_sentry")
	_button("spec_tunnel")
	_button("prep_ally_back")
	_expect(game._ally_build() == ally_build, "Returning to ally setup must preserve its choices")
	_button("prep_start")
	_button("prep_start")
	_expect(game.phase == "deploy" and game.sentry_path.is_empty(), "Builds must lead to deployment before route planning")
	_click(_cell_point("B2"))
	_click(_cell_point("A1"))
	_expect(game.deployment.is_empty(), "Deployment starts with all pieces on the workbench and taps cannot place pieces")
	_deploy_default_positions()
	_drag_cells(["B2", "A1"])
	_expect(game.units[2]["cell"] == Board.cell("A1") and game.units[5]["cell"] == Board.cell("H8"), "Heavy deployment must mirror")
	_drag_cells(["A2", "B1"])
	_expect(game.units[1]["cell"] == Board.cell("B1") and game.units[0]["cell"] == Board.cell("A2"), "Friendly deployment must swap occupied cells")
	_drag_cells(["B1", "A1"])
	_expect(game.units[1]["cell"] == Board.cell("A1") and game.units[2]["cell"] == Board.cell("B1") and not Units.can_assemble(game.units[1]),
		"Sentry can enter the workbench, but only Heavy can assemble")
	_drag_cells(["A1", "B1"])
	_button("deploy_confirm")
	_cell("C1")
	_expect(game.sentry_path.is_empty(), "The route must use the deployed sentry's terrain rules")
	_cell("B2")
	_expect(game.sentry_path == [Board.cell("B2")], "The route must originate at the deployed sentry")
	_button("deploy_back")
	_expect(game.sentry_path.is_empty(), "Returning to deployment must discard the route draft")
	_drag_cells(["A2", "B1"])
	_drag_cells(["A1", "B2"])
	_button("deploy_confirm")
	_drag_cells(["A2", "A4", "B4"])
	_expect(game.sentry_path == [Board.cell("A3"), Board.cell("A4"), Board.cell("B4")], "A fast drag must include each crossed cell")
	_drag_cells(["B4", "A4"])
	_expect(game.sentry_path == [Board.cell("A3"), Board.cell("A4")], "Dragging back along the path must undo one waypoint")
	_drag_cells(["A4", "B4"])
	_button("sentry_path_undo")
	_expect(game.sentry_path.size() == 2, "Opening route must be editable before confirmation")
	_cell("B4")
	_button("sentry_follow")
	_expect(game.phase == "buy" and game.units[0]["spec"] == "tunnel" and game.units[1]["spec"] == "dogleg"
		and game.units[3]["spec"] == "dogleg" and game.units[4]["spec"] == "tunnel", "Each side must apply its own terrain choices")
	var infantry: Dictionary = game.units[0].duplicate()
	var opponent: Dictionary = game.units[3]
	_expect(infantry["max_hp"] == 300 and infantry["heat_max"] == 16 and infantry["cooling"] == 4 and infantry["shots"] == 12, "Ally infantry must apply power and burst")
	_expect(opponent["max_hp"] == 350 and opponent["heat_max"] == 12 and opponent["cooling"] == 6 and opponent["shots"] == 9, "Enemy infantry must apply health and cooling")
	var health_cooling := infantry.duplicate()
	Units.configure_infantry(health_cooling, "health", "cooling")
	_expect(health_cooling["hp"] == 350 and health_cooling["max_hp"] == 350, "Health chassis must start at its full 350 HP")
	for unit in [infantry, health_cooling]:
		unit["power"] = 60
		unit["ammo"] = 50
	var profiles := [infantry, health_cooling]
	for turn in range(1, 4):
		RoundRules.apply(profiles, {"round": turn, "settings": game.st})
	_expect(infantry["power"] == 100 and health_cooling["power"] == 85
		and Movement.move_budget(infantry, game.st) == 3 and Movement.move_budget(health_cooling, game.st) == 2
		and is_equal_approx(Movement.crossing_rate(health_cooling["power"]), 0.91), "Chassis caps must change movement and crossing at full charge")
	for unit in profiles:
		unit["power"] = 60
	for turn in range(1, 3):
		for unit in profiles:
			unit["power"] -= game.st["evadeCost"]
		RoundRules.apply(profiles, {"round": turn, "settings": game.st})
	_expect(infantry["power"] == 32 and health_cooling["power"] == 18
		and Movement.move_budget(health_cooling, game.st) == 1, "Two consecutive evades must leave only the power chassis able to evade again")
	for unit in [infantry, health_cooling]:
		unit["heat"] = 11
	_expect(Combat.shot_capacity(infantry, game.st) == 5 and Combat.shot_capacity(health_cooling, game.st) == 1,
		"At heat 11, burst can fire five rounds and cooling can fire one")
	var shots := [[], []]
	for unit in profiles:
		unit["heat"] = 0
		unit["ammo"] = 100
	for turn in range(1, 9):
		for i in profiles.size():
			shots[i].append(Combat.declare(profiles[i], game.st))
		RoundRules.apply(profiles, {"round": turn, "settings": game.st})
	_expect(shots == [[12, 8, 0, 8, 0, 8, 0, 8], [9, 9, 0, 9, 9, 0, 9, 9]],
		"Heat must constrain sustained fire with both profiles: %s" % [shots])
	_expect(game.units[1]["cell"] == Board.cell("A2") and not game.sentry_ai, "Saving a route must not move the sentry")
	_button("end_buy")
	_cell("A2")
	_cell("A3")
	_expect(game.move_paths.is_empty() and game.sentry_path.size() == 3, "Round movement must not alter the opening route")
	_button("end_move")
	_expect(game.units[1]["cell"] == Board.cell("A4") and game.sentry_step == 2, "Sentry must spend at most its first-round move budget")
	game._round_end()
	_button("end_buy")
	game.units[0]["cell"] = Board.cell("B4")
	_button("end_move")
	_expect(game.units[1]["cell"] == Board.cell("A4") and game.sentry_step == 2, "An occupied waypoint must not skip the saved step")
	game._round_end()
	_button("end_buy")
	game.units[0]["cell"] = Board.cell("B1")
	_button("end_move")
	_expect(game.units[1]["cell"] == Board.cell("B4") and game.sentry_step == 3, "The route must resume in a later round after the waypoint clears")
	var sentry: Dictionary = game.units[1]
	sentry["alive"] = false
	RoundRules.revive(sentry, game.units)
	sentry["moves_used"] = 0
	sentry["power"] = 60
	game.units[0]["cell"] = Board.cell("A4")
	game._move_sentry()
	_expect(sentry["cell"] == Board.cell("B4") and game.sentry_step == 3, "Blocked retreat must wait instead of finding a shortcut to supply")
	game.units[0]["cell"] = Board.cell("B1")
	game._move_sentry()
	_expect(sentry["cell"] == Board.cell("A3") and sentry["weak"], "Revived sentry must retreat via B4 → A4 → A3")
	sentry["moves_used"] = 0
	game._move_sentry()
	_expect(sentry["cell"] == Board.cell("A2") and not sentry["weak"] and game.sentry_step == 0, "The planned start must complete retreat at supply")
	sentry["moves_used"] = 0
	game._move_sentry()
	_expect(sentry["cell"] == Board.cell("A4") and game.sentry_step == 2, "The sentry must resume the original route after recovery")
	game._on_button("main_menu")

func _opening_procurement_budget() -> void:
	for small_packs in [1, 3]:
		game.new_game()
		game._apply_spec("dogleg")
		_expect(game.phase == "buy" and game.gold == 50 and game.enemy_gold == 50,
			"Both sides must enter opening procurement with 50 gold")
		game._select(0)
		for i in small_packs:
			_button("buy_small")
		game._select(2)
		for i in 5 - small_packs:
			_button("buy_big")
		_expect(game.gold == 0 and game.phase == "move" and game.units[0]["ammo"] == small_packs * 10
			and game.units[2]["ammo"] == 5 - small_packs,
			"Opening procurement must support favoring either robot and advance on exact spend")
		game._round_end()
		_expect(game.round_no == 2 and game.gold == 40, "The second round must add the standard 40 gold")
	game._on_button("main_menu")

func _stage_controls() -> void:
	game.new_game()
	_button("prep_infantry")
	_button("spec_tunnel")
	_button("prep_sentry")
	_button("spec_tunnel")
	_confirm_matching_builds()
	_button("deploy_confirm")
	_button("sentry_auto")
	var sentry: Dictionary = game.units[1]
	var sentry_start: Vector2i = sentry["cell"]
	var gold_before: int = game.gold
	_cell("A2")
	game._buy("small")
	game._on_button("end_move")
	game._on_button("resolve")
	_expect(game.phase == "buy" and game.gold == gold_before and sentry["ammo"] == 60, "Procurement must reject sentry ammo and later controls")
	_button("end_buy")
	_cell("A2")
	_cell("A3")
	game._on_button("resolve")
	game._on_button("end_buy")
	_expect(game.phase == "move" and game.reach.is_empty() and not game.move_paths.has(1) and sentry["cell"] == sentry_start,
		"Movement must reject sentry paths and early attack resolution")
	_button("end_move")
	_expect(game.phase == "interact" and sentry["moves_used"] > 0, "Confirming movement must run the sentry AI and open attack controls")
	sentry["cell"] = Board.cell("D3")
	game.units[3]["cell"] = Board.cell("D5")
	_cell("D3")
	_cell("D5")
	game._on_button("lesson_evade")
	game._buy("small")
	game._on_button("end_buy")
	game._on_button("end_move")
	_expect(game.phase == "interact" and game.drafts.is_empty() and game.gold == gold_before and sentry["ammo"] == 60,
		"Attack planning must reject sentry commands and earlier-stage actions")
	_button("resolve")
	var remaining: int = sentry["ammo"]
	game._on_button("resolve")
	_expect(remaining < 60 and sentry["ammo"] == remaining, "Sentry must fire once through AI during confirmation")
	await _wait_for_resolution()
	_expect(game.phase == ("buy" if game._can_purchase() else "move") and game.round_no == 2, "The next round must skip unavailable purchases")
	game._on_button("main_menu")

func _standard_routes() -> void:
	for power in [60, 95, 100]:
		game.new_game()
		_button("prep_infantry")
		_button("spec_dogleg")
		_button("prep_sentry")
		_button("spec_dogleg")
		_confirm_matching_builds()
		_button("deploy_confirm")
		_button("sentry_auto")
		_button("end_buy")
		game.units[0]["cell"] = Board.cell("D2")
		game.units[0]["power"] = power
		game._select(0)
		if power == 60:
			_click(_cell_point("D3"))
			_expect(game.move_paths.is_empty(), "A tap on an adjacent cell must not add a waypoint")
			_touch_route("D2", "D4", true)
			_expect(game.move_paths.is_empty(), "Canceling a touch gesture must restore its original route")
			_touch_route("D2", "D4", false)
			_expect(game.move_paths.get(0, []) == [Board.cell("D3"), Board.cell("D4")], "A fast touch drag must plan both cells")
		else:
			_drag_cells(["D2", "D3", "C3", "C4"])
		_expect(game.units[0]["cell"] == Board.cell("D2") and game.move_paths[0].size() == (2 if power == 60 else 3),
			"A route must stay provisional until confirmation")
		seed(14)
		_button("end_move")
		_expect(game.phase == "interact" and game.qte.is_empty(), "Battles must proceed directly from movement to combat orders")
		var zones := Capture.initial_zones()
		Capture.resolve(zones, [game.units[0]])
		if power == 60:
			_expect(game.units[0]["cell"] == Board.cell("D4") and game.move_stops.is_empty() and zones["中央占领区"]["progress"]["ally"] == 1,
				"A safe route can reach and activate the center at starting power")
		elif power == 95:
			_expect(game.units[0]["cell"] == Board.cell("D3") and game.units[0]["moves_used"] == 2 and game.move_stops.size() == 1,
				"Crossing failure must cancel the remaining path and report the stop")
			_expect(game.snapshot()["visible"].has(Board.cell("D7")), "Visibility must be recalculated from the actual stop")
			_expect(zones["C4 高地"]["progress"]["ally"] == 0, "A failed route must not activate its planned destination")
		else:
			_expect(game.units[0]["cell"] == Board.cell("C4") and game.units[0]["def_buff"] == 2 and game.move_stops.is_empty() and zones["C4 高地"]["progress"]["ally"] == 1,
				"Full power must finish the same route and gain the highland bonus")
		game._on_button("main_menu")

func _staggered_routes() -> void:
	game.new_game()
	game._apply_spec("dogleg")
	_button("end_buy")
	var infantry: Dictionary = game.units[0]
	var heavy: Dictionary = game.units[2]
	infantry["cell"] = Board.cell("D3")
	heavy["cell"] = Board.cell("E5")
	game._select(0)
	_cell("D4")
	_cell("D5")
	game._select(2)
	_cell("E4")
	_expect(game.reach.has(Board.cell("D4")), "Step two may cross a cell used at step one")
	_cell("D4")
	game._execute_routes(game.move_paths, null)
	_expect(infantry["cell"] == Board.cell("D5") and heavy["cell"] == Board.cell("D4"), "Both staggered routes must resolve")

	infantry["cell"] = Board.cell("D3")
	heavy["cell"] = Board.cell("E4")
	infantry["moves_used"] = 0
	heavy["moves_used"] = 0
	var overlap := Board.cell("D4")
	game.move_paths = {0: [overlap]}
	game._select(2)
	_expect(not game.reach.has(overlap), "Step one cannot reuse another robot's step one")
	game._execute_routes({0: [overlap], 2: [overlap]}, null)
	_expect(infantry["cell"] == Board.cell("D3") and heavy["cell"] == Board.cell("E4"), "A same-step collision must stop both")

	heavy["cell"] = overlap
	game._execute_routes({0: [overlap], 2: [Board.cell("D3")]}, null)
	_expect(infantry["cell"] == Board.cell("D3") and heavy["cell"] == overlap, "A head-on exchange must not swap units")
	game._on_button("main_menu")

func _corpse_on_planned_route() -> void:
	game.new_game()
	game._apply_spec("tunnel")
	_button("end_buy")
	var mover: Dictionary = game.units[0]
	mover["cell"] = Board.cell("D3")
	mover["power"] = 100
	var fallen: Dictionary = game.units[3]
	fallen["cell"] = Board.cell("F2")
	fallen["alive"] = false
	_cell("D3")
	_expect(game.snapshot()["units"][3].is_empty(), "An unseen fallen enemy must not be revealed")
	for cell in ["D2", "E2", "F2"]:
		_cell(cell)
	_expect(game.move_paths[0].size() == 3, "An unseen obstacle must not leak through route planning")
	_button("end_move")
	_expect(mover["cell"] == Board.cell("E2") and not game.move_stops.is_empty(), "Confirmed moves must stop before a fallen robot")
	_expect(not game.snapshot()["units"][3].is_empty(), "A fallen enemy in sight must be shown as an obstacle")
	game._on_button("main_menu")

func _highland_scoring() -> void:
	game.new_game()
	game._apply_spec("dogleg")
	var ally: Dictionary = game.units[0]
	var enemy: Dictionary = game.units[3]
	var heavy: Dictionary = game.units[2]
	ally["cell"] = Board.cell("D4")
	enemy["cell"] = Board.cell("E5")
	heavy["cell"] = Board.cell("D3")
	ally["power"] = 100
	enemy["power"] = 100
	_expect(not Movement.can_stand(game.units, heavy, Board.cell("C4")), "Heavy must remain unable to occupy the highland")
	var lines := []
	_expect(Movement.advance(game.units, ally, Board.cell("C4"), game.st, lines)
		and Movement.advance(game.units, enemy, Board.cell("F5"), game.st, lines)
		and ally["def_buff"] == 2 and enemy["def_buff"] == 2, "Both mirrored highlands must be accessible to dogleg infantry and grant defense")
	game._round_end()
	var left: Dictionary = game.capture_zones["C4 高地"]
	var right: Dictionary = game.capture_zones["F5 高地"]
	_expect(left["progress"]["ally"] == 1 and right["progress"]["enemy"] == 1 and game.ctl_ally == Board.CTL_MAX and game.ctl_enemy == Board.CTL_MAX,
		"Neither highland should score at partial progress")
	game._round_end()
	_expect(left["owner"] == "ally" and right["owner"] == "enemy" and game.ctl_ally == Board.CTL_MAX - Capture.CONTROL_COST and game.ctl_enemy == Board.CTL_MAX - Capture.CONTROL_COST,
		"C4 and F5 must score independently using the same rate")
	for scenario in [[100, 100, "draw"], [101, 100, "ally"], [100, 101, "enemy"]]:
		game.phase = "resolve"
		game.ctl_ally = 1
		game.ctl_enemy = 1
		game.damage_dealt = {"ally": scenario[0], "enemy": scenario[1]}
		game._round_end()
		_expect(game.phase == "over" and game.ctl_ally == 0 and game.ctl_enemy == 0 and game.winner == scenario[2],
			"Simultaneous zero from real highland scoring must be decided by accumulated damage")

	game.new_game()
	game._apply_spec("dogleg")
	game.units[0]["cell"] = Board.cell("C4")
	game.units[1]["cell"] = Board.cell("F5")
	# 从实际可达的中盘驻守局面检查归零，双方均无击毁扣分。
	game.round_no = 6
	for i in range(6, Board.MAX_ROUND + 1):
		if game.phase == "over":
			break
		game._round_end()
	_expect(game.phase == "over" and game.winner == "ally" and game.ctl_enemy == 0 and game.round_no < Board.MAX_ROUND,
		"Sustained control of both highlands from round six must win by zero before the turn limit")

	game._on_button("main_menu")

func _standard_orders() -> void:
	_open_standard_orders()
	_expect(not game.log_open, "Standard battles must start with the report collapsed")
	for i in 12:
		game._log("Test log entry %d" % i)
	_button("toggle_log")
	_expect(game.log_open and game.log_page == 0, "Opening the report must show its newest page")
	_button("log_older")
	_expect(game.log_page == 1, "The player must be able to read older entries")
	_button("log_newer")
	_button("toggle_log")
	_expect(not game.log_open and game.log_page == 0, "The report must collapse again")
	game._on_button("main_menu")
	for scenario in [["D6", 2], ["E6", 2], ["D6", 8]]:
		_open_standard_orders()
		var target: String = scenario[0]
		var count: int = scenario[1]
		var infantry: Dictionary = game.units[0]
		var heavy: Dictionary = game.units[2]
		var original_power: int = heavy["power"]
		_cell("D3")
		game.units[3]["invincible"] = 1
		_cell("D6")
		_expect(not game.drafts.has(0), "A board click without aiming must not draft an attack")
		_cell("D3")
		_button("attack_mode")
		_expect(game.aiming, "Attack on the unit ring must enter aiming")
		_cell("D6")
		_expect(not game.aiming and not game.drafts.has(0) and game.attack_preview["cell"] == Board.cell("D6"), "Target choice must open a preview before confirming")
		_button("attack_confirm")
		_expect(game.drafts[0]["cell"] == Board.cell("D6"), "A visible tile remains selectable while its occupant is protected")
		game.units[3]["invincible"] = 0
		_button("lesson_cancel")
		_expect(not game.drafts.has(0) and infantry["ammo"] == 8 and infantry["heat"] == 0, "Canceling attack must preserve ammo and heat")
		_button("attack_mode")
		_cell("D6")
		for shot in range(1, count):
			_button("attack_add_one")
		_button("attack_confirm")
		_button("lesson_evade")
		_button("attack_mode")
		_cell(target)
		_button("attack_confirm")
		_expect(game.drafts[0]["count"] == count and game.drafts[0]["evade"], "Changing the target must preserve the requested quantity and evade")
		_cell("E3")
		_button("lesson_evade")
		_button("lesson_cancel")
		_expect(not game.drafts.has(2) and heavy["power"] == original_power, "Canceled evade must not spend power")
		_button("lesson_evade")
		_expect(infantry["ammo"] == 8 and infantry["heat"] == 0 and infantry["power"] == 60 and heavy["power"] == original_power, "Preview must not spend resources")
		infantry["power"] = 29
		_button("resolve")
		_expect(game.phase == "interact" and infantry["ammo"] == 8 and infantry["heat"] == 0 and heavy["power"] == original_power,
			"An invalid evade must reject the whole batch without spending resources")
		infantry["power"] = 30
		infantry["heat"] = infantry["heat_max"]
		_button("resolve")
		_expect(game.phase == "interact" and infantry["ammo"] == 8 and infantry["power"] == 30 and not infantry["evading"],
			"An invalid attack must not spend power or enable evade")
		infantry["heat"] = 0
		seed(42)
		_button("resolve")
		game._on_button("resolve")
		_expect(infantry["ammo"] == 8 - count and infantry["heat"] == count and infantry["power"] == 0 and infantry["evading"]
			and heavy["power"] == original_power - 30, "Batch confirmation must charge both actions exactly once")
		await _wait_for_resolution()
		var hit_index := 3 if target == "D6" else 4
		var other_index := 4 if hit_index == 3 else 3
		_expect(game.units[hit_index]["hp"] < game.units[hit_index]["max_hp"] and game.units[other_index]["hp"] == game.units[other_index]["max_hp"], "The selected target alone must take damage")
		game._on_button("main_menu")

	_open_standard_orders()
	game.units[3]["hp"] = 1
	_cell("D3")
	_button("attack_mode")
	_cell("D6")
	_button("attack_confirm")
	_cell("E3")
	_button("attack_mode")
	_cell("D6")
	_button("attack_add_one")
	_button("attack_confirm")
	seed(42)
	_button("resolve")
	await _wait_for_resolution()
	_expect(not game.units[3]["alive"] and game.units[2]["ammo"] == 0, "Remaining committed rounds must be spent after a teammate destroys the target")
	_expect(game.logs.any(func(line: String) -> bool: return line.contains("P3 → D6") and line.contains("目标已失效，余下 2 发作废且不退弹")), "Battle log must explain discarded rounds")
	game._on_button("main_menu")
	_open_standard_orders()
	game.units[5]["cell"] = Board.cell("A8")
	game._log("敌方坐标测试 A8", true)
	_expect(game.snapshot()["enemy_gold"] == null and game.snapshot()["units"][5].is_empty(), "Manual snapshots must conceal enemy gold and hidden units")
	_expect(not game.snapshot()["logs"].has("敌方坐标测试 A8"), "Manual logs must conceal enemy coordinates")
	game.auto_mode = true
	_expect(game.snapshot()["enemy_gold"] == game.enemy_gold and game.snapshot()["units"][5]["cell"] == Board.cell("A8"), "Automatic mode must show both sides")
	_expect(game.snapshot()["logs"].has("敌方坐标测试 A8"), "Automatic mode shows full logs")
	game.auto_mode = false
	_expect(game.snapshot()["units"][5].is_empty(), "Manual mode must apply fog")
	_cell("D3")
	_button("attack_mode")
	_cell("A8")
	_expect(not game.drafts.has(0), "Hidden and out-of-range tiles must reject orders")
	_cell("B3")
	_button("attack_confirm")
	_expect(not game.snapshot()["visible"].has(Board.cell("B3")) and game.drafts[0]["cell"] == Board.cell("B3"), "A hidden tile in range must accept orders")
	_button("attack_mode")
	_cell("H6")
	_expect(game.drafts[0]["cell"] == Board.cell("B3"), "A tile seen by a teammate beyond the shooter's range must reject orders")
	_cell("D4")
	_button("attack_confirm")
	_expect(game.drafts[0]["cell"] == Board.cell("D4"), "An empty visible tile must accept an order")
	_button("resolve")
	await _wait_for_resolution()
	_expect(game.units[0]["ammo"] == 7 and game.damage_dealt["ally"] == 0, "Shots at an empty tile must spend ammo without damage")
	game._on_button("main_menu")
	_open_standard_orders()
	var blind_cell := Board.cell("B3")
	for i in range(3, 6):
		game.units[i]["cell"] = blind_cell
		game.units[i]["hp"] = 20
	game.units[4]["invincible"] = 2
	var before: Dictionary = game.snapshot()
	_expect(not before["visible"].has(blind_cell) and before["units"].slice(3).all(func(enemy: Dictionary) -> bool: return enemy.is_empty()), "Stacked enemies must remain concealed before firing")
	_cell("D3")
	_button("attack_mode")
	_cell("B3")
	_button("attack_add_five")
	_expect(game.attack_preview["count"] == 6 and not game.drafts.has(0), "Adding five only updates pending shots")
	_button("attack_add_five")
	_expect(game.attack_preview["count"] == 8, "Adding five must stop at capacity")
	_button("attack_confirm")
	seed(42)
	_button("resolve")
	await _wait_for_resolution()
	_expect(game.units[0]["ammo"] == 0 and game.units[0]["hp"] == game.units[0]["max_hp"], "Blind volley must spend eight rounds without friendly damage")
	_expect(not game.units[3]["alive"] and not game.units[5]["alive"] and game.units[4]["hp"] == 20, "A single volley must continue onto remaining eligible targets and skip protected units")
	_expect(game.ctl_enemy == Board.CTL_MAX - 2 * Board.DEATH_CONTROL_COST and game.damage_dealt["ally"] == 40, "Both kills and actual damage must be counted")
	_expect(game.logs.any(func(line: String) -> bool: return line.contains("P1 → B3") and line.contains("击毁 2 台")), "The battle log must report both kills")
	_expect(game.snapshot()["units"][4].is_empty(), "Firing must not reveal the hidden survivor")
	game.st = Settings.fresh()
	game._on_button("main_menu")

func _capture_lesson() -> void:
	_expect(game.lesson == "capture" and game.unlocked_lesson == 7, "Capture must be required before the final battle")
	_only_infantry()
	game._on_button("end_move")
	_expect(game.phase == "move" and game.unlocked_lesson == 7, "The guided practice must wait for a route into the zone")
	_cell("D4")
	_button("end_move")
	var zone: Dictionary = game.capture_zones["中央占领区"]
	_expect(game.round_no == 2 and zone["owner"] == "enemy" and zone["progress"]["enemy"] == 2 and game.ctl_ally == Board.CTL_MAX - Capture.CONTROL_COST, "Contesting must freeze progress without stopping the owner's score")
	_lesson_target("E4")
	_button("lesson_confirm")
	_expect(not game.units[1]["alive"] and zone["progress"]["enemy"] == 1 and game.ctl_enemy == Board.CTL_MAX - Board.DEATH_CONTROL_COST and game.ctl_ally == Board.CTL_MAX - 2 * Capture.CONTROL_COST,
		"Clearing the zone must reduce enemy progress and count the kill separately")
	_button("end_move")
	_expect(not game.assessment_passed and game.unlocked_lesson == 8 and zone["owner"] == "ally" and zone["progress"]["ally"] == 2 and game.ctl_enemy == Board.CTL_MAX - Board.DEATH_CONTROL_COST - Capture.CONTROL_COST,
		"Clearing the last enemy progress must transfer control, score and unlock the final battle")

func _final_battle() -> void:
	_expect(game.lesson == "final_battle" and game.units.size() == 6, "Final battle must start with a 3V3 roster")
	_expect(game.units[1]["ammo"] == 60 and game.units[4]["ammo"] == 60, "Both sentries in final battle must start with 60 rounds")
	_button("prep_infantry")
	_button("spec_tunnel")
	_button("prep_sentry")
	_button("spec_dogleg")
	_confirm_matching_builds()
	_button("deploy_confirm")
	_button("sentry_auto")
	seed(42)
	var fired_by := {}
	for round_index in range(18):
		if game.phase == "lesson_done":
			break
		for unit in game.units.slice(0, 3):
			if unit["alive"]:
				_cell(Board.cid(unit["cell"]))
				if unit["type"] == "sentry":
					var ammo: int = unit["ammo"]
					var gold: int = game.gold
					game._buy("small")
					_expect(unit["ammo"] == ammo and game.gold == gold, "Sentry must not purchase ammo")
				elif Board.on_supply("ally", unit["cell"]):
					_button("buy_big" if unit["type"] == "heavy" else "buy_small")
		_button("end_buy")
		if round_index == 0:
			_cell("A2")
			_cell("A3")
			_expect(game.move_paths.is_empty(), "Capstone must reject manual sentry paths")
		var infantry: Dictionary = game.units[0]
		if infantry["alive"] and not infantry["weak"]:
			match Board.cid(infantry["cell"]):
				"B1":
					_cell("B1")
					_cell("C1")
					_cell("D1")
				"C1":
					_cell("C1")
					_cell("B1" if infantry["ammo"] < 6 else "D1")
				"D1":
					if infantry["ammo"] < 6:
						_cell("D1")
						_cell("C1")
						_cell("B1")
		_button("end_move")
		if round_index == 0:
			_expect(game.units[1]["moves_used"] > 0, "The sentry AI must move after confirmation")
		var enemy_shots := 0
		var targets := []
		for enemy in game.units.slice(3):
			enemy_shots += int(enemy["fired"])
			if enemy["alive"]:
				targets.append(enemy)
		_expect(enemy_shots <= (1 if round_index % 2 == 0 else 0), "Enemy fire exceeds training limit")
		var visible := Vision.visible_cells(game.units, "ally")
		for i in [0, 2]:
			var unit: Dictionary = game.units[i]
			var count := Combat.shot_capacity(unit, game.st)
			var in_range := targets.filter(func(enemy: Dictionary) -> bool:
				return visible.has(enemy["cell"]) and Vision.in_range(unit, enemy["cell"]) and enemy["invincible"] <= 0)
			if count == 0 or in_range.is_empty():
				continue
			_cell(Board.cid(unit["cell"]))
			_lesson_target(Board.cid(in_range[i % in_range.size()]["cell"]), count)
			fired_by[unit["type"]] = true
		var sentry_ammo: int = game.units[1]["ammo"]
		_button("lesson_confirm")
		if game.units[1]["ammo"] < sentry_ammo:
			fired_by["sentry"] = true
		await _wait_for_resolution()
	_expect(fired_by.size() == 3 and game.assessment_passed and game.unlocked_lesson == Tutorial.LESSONS.size(),
		"The final assessment must be winnable using all three robots")
	_expect(game.units.slice(3).all(func(enemy: Dictionary) -> bool: return not enemy["alive"]),
		"Victory requires destroying all three enemy robots")
