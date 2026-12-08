extends SceneTree

const Level = preload("res://main.tscn")
var failures: Array[String] = []
var scene: Control
var output := ""

func _initialize() -> void:
	call_deferred("_test")

func _press(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)
	await process_frame

func _check(ok: bool, caption: String) -> void:
	if not ok:
		failures.append(caption)

func _capture(label: String) -> void:
	if output.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	_check(not frame.is_empty() and frame.save_png(output.path_join(label + ".png")) == OK, "capture " + label)

func _ui_round(cell: String, move: String, cards: Array, target: String) -> void:
	if not move.is_empty():
		var index: int = scene.run.move_hand.find(move)
		if index < 0:
			failures.append("missing movement card " + move)
			return
		await _press(Vector2(105 + 162 * index, 823))
		await _press(_board_point(cell))
	await _press(Vector2(1200, 830))
	for i in cards.size():
		var index := -1
		for hand_index in scene.run.action_hand.size():
			if scene.run.action_hand[hand_index] == cards[i] and scene._assigned_slot(hand_index) < 0:
				index = hand_index
				break
		if index < 0:
			failures.append("missing action card " + cards[i])
			return
		await _press(Vector2(1040 + 201 * i, 185))
		await _press(Vector2(105 + 162 * index, 823))
		if cards[i] in ["shot", "aim", "burst"]:
			await _press(_board_point(target))
		_check(scene.run.plan[i] != null and scene.run.plan[i].id == cards[i], "card in selected slot")
	await _press(Vector2(1200, 830))

func _board_point(cell: String) -> Vector2:
	return Vector2(93 + (cell.unicode_at(0) - 65) * 70, 184 + (int(cell.substr(1)) - 1) * 70)

func _play_to_supply() -> void:
	await _press(Vector2(1280, 777))
	await _press(Vector2(970, 687))
	await _ui_round("C2", "", ["shot"], "E2")
	await _ui_round("C2", "", ["shot"], "E2")
	await _ui_round("C2", "", ["shot"], "E3")
	_check(scene.run.phase == "upgrade", "UI reaches upgrade from first kill")
	await _capture("04-upgrade")
	await _press(Vector2(670, 509))
	await _ui_round("E2", "sprint", [], "")
	await _ui_round("F2", "advance", ["aim"], "H2")
	await _ui_round("F3", "advance", ["shot"], "H2")
	await _ui_round("H3", "sprint", ["ready"], "")
	await _ui_round("J3", "sprint", [], "")
	await _ui_round("J3", "", ["aim", "guard"], "L2")
	await _ui_round("J2", "advance", ["shot"], "L2")
	await _ui_round("J2", "", ["burst", "shot"], "L2")
	await _ui_round("J2", "", ["shot", "burst"], "L2")
	_check(scene.run.phase == "supply" and scene.run.round_number == 12, "UI reaches supply from boss kill")
	_check(scene.run.state.melt and scene.run.state.hp == 225 and scene.run.state.gold == 26, "UI burst route ledger")


func _test() -> void:
	output = OS.get_environment("RM_FLOOR_CAPTURE")
	scene = Level.instantiate()
	root.add_child(scene)
	await process_frame
	if "--fullscreen-review" in OS.get_cmdline_user_args():
		root.mode = Window.MODE_FULLSCREEN
		await process_frame
		await process_frame
	await _capture("01-preparation")
	await _press(Vector2(970, 687))
	_check(scene.run.phase == "move" and scene.run.dice.size() == 1, "setup button deploys infantry")
	await _press(Vector2(271, 821))
	_check(scene.selected == 1, "movement card receives click")
	await _capture("02-movement")
	await _press(Vector2(303, 254))
	_check(scene.destination == Vector2i(3,1), "board click selects D2")
	await _press(Vector2(1200, 830))
	_check(scene.run.phase == "plan" and scene.run.state.cell == Vector2i(3,1), "confirm moves")
	await _press(Vector2(107, 821))
	await _press(Vector2(373, 254))
	_check(scene.run.plan[0] != null and scene.run.plan[0].id == "shot", "attack card and board click assign target")
	await _capture("03-planning")
	await _press(Vector2(1200, 831))
	_check(scene.run.round_number == 2 and scene.run.state.ammo == 29, "execute consumes ammo")
	await _play_to_supply()
	await _capture("05-supply")
	await _press(Vector2(960, 447))
	await _press(Vector2(960, 520))
	_check(scene.run.state.gold == 4 and scene.run.state.recruit, "supply clicks buy and recruit")
	await _press(Vector2(960, 616))
	_check(scene.run.phase == "complete", "supply end button")
	scene.audio.stop()
	scene.music.stop()
	await process_frame
	await process_frame
	print("AGENT_RESULT: ", JSON.stringify({"ok": failures.is_empty(), "failures": failures, "window": str(root.size)}))
	quit(0 if failures.is_empty() else 1)



