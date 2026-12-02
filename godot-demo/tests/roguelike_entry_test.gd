extends SceneTree

const League = preload("res://main.tscn")
const Cards = preload("res://scripts/roguelike/floor_data.gd")
const BattleHud = preload("res://scripts/roguelike/battle_hud.gd")
const Camera = preload("res://scripts/roguelike/battle_camera.gd")
const Maps = preload("res://scripts/roguelike/exploration_map.gd")
var game: Node
var failures: Array[String] = []
var output := ""

func _initialize() -> void:
	call_deferred("_run")

func _assert(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _press(point: Vector2) -> void:
	for down in [true, false]:
		_mouse_button(point, down)
	for frame in 3:
		await process_frame

func _mouse_button(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)

func _motion(point: Vector2, down: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)
	await process_frame

func _drag(from: Vector2, to: Vector2) -> void:
	_mouse_button(from, true)
	await _motion(from.lerp(to, 0.55), true)
	await _motion(to, true)
	_mouse_button(to, false)
	await process_frame

func _escape_during_drag() -> void:
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	root.push_input(cancel, true)
	cancel.pressed = false
	root.push_input(cancel, true)
	await process_frame

func _capture(name: String) -> void:
	if output.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_assert(not image.is_empty() and image.save_png(output.path_join(name + ".png")) == OK, "capture " + name)

func _card_point(screen: Control, index: int) -> Vector2:
	var point: Vector2 = screen._card_rect(index).get_center()
	if screen._hand_index_at(point) < 0:
		await _press(screen._hud_button_rect("hand").get_center())
		point = screen._card_rect(index).get_center()
	return point


func _board_point(screen: Control, x: int, y: int) -> Vector2:
	return screen._cell_rect(Vector2i(x, y)).get_center()


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _zoom() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.position = Camera.VIEW.get_center()
	event.global_position = event.position
	event.pressed = true
	root.push_input(event, true)
	await process_frame


func _run() -> void:
	output = OS.get_environment("RM_INTEGRATION_CAPTURE")
	game = League.instantiate()
	root.add_child(game)
	await process_frame
	if "--fullscreen-review" in OS.get_cmdline_user_args():
		root.mode = Window.MODE_FULLSCREEN
	if "--small-review" in OS.get_cmdline_user_args():
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1008, 650)
	for frame in 16:
		await process_frame
	var initial_size := root.content_scale_size
	var initial_aspect := root.content_scale_aspect
	game.unlocked_lesson = 2
	var initial_lesson: int = game.unlocked_lesson
	await _capture("01-league-menu")
	await _press(Vector2(590, 550))
	_assert(is_instance_valid(game.roguelike_layer), "main-menu button opens Roguelike")
	if not is_instance_valid(game.roguelike_layer):
		_finish()
		return
	_assert(root.content_scale_size == Vector2i(1440,900), "Roguelike screen scale")
	await _capture("02-roguelike-prep")
	await _press(Vector2(195, 824))
	_assert(not is_instance_valid(game.roguelike_layer) and game.phase == "menu", "back from preparation")
	await _press(Vector2(590, 550))
	var screen: Control = game.roguelike_layer.get_child(0)
	await _press(Vector2(830, 614))
	await _press(Vector2(970, 692))
	_assert(screen.run.phase == "move", "deploy on first floor")
	_assert(not screen.hand_open and screen.popup.is_empty(), "battle opens with no panels")
	_assert(screen._hand_index_at(screen._card_rect(0).get_center()) == -1, "hidden hand cannot capture input")
	_assert(screen._grid_cell(_board_point(screen, 0, 0)) == Vector2i(0, 0), "upper board tile is mapped")
	_assert(screen._grid_cell(_board_point(screen, 11, 7)) == Vector2i(11, 7), "lower board tile is mapped")
	for card_index in 6:
		for die_index in 2:
			_assert(not screen._card_rect(card_index).intersects(screen._slot_rect(die_index)), "hand cards cannot overlap dice inputs")
	await _capture("13-quiet-battlefield")
	await _press(screen._hud_button_rect("resources").get_center())
	_assert(screen.popup == "resources", "resources opens on request")
	await _press(BattleHud.close_rect("resources", screen).get_center())
	_assert(screen.popup.is_empty(), "visible close button dismisses resources")
	await _press(screen._hud_button_rect("resources").get_center())
	await _press(screen._hud_button_rect("log").get_center())
	_assert(screen.popup == "log", "log replaces the previous information window")
	await _escape_during_drag()
	_assert(screen.popup.is_empty(), "Escape closes the information window")
	await _motion((await _card_point(screen, 1)), false)
	_assert(screen.hovered_card == 1 and screen._detail_index() == 1, "hover previews the card in the upper detail panel")
	await _capture("07-card-hover")
	await _press((await _card_point(screen, 1)))
	await _motion((await _card_point(screen, 0)), false)
	_assert(screen._detail_index() == 1, "selected card keeps priority over another hovered card")
	await _capture("09-card-selected")
	await _drag((await _card_point(screen, 1)), _board_point(screen, 6, 6))
	_assert(screen.destination.x < 0 and screen.run.move_hand.size() == 2 and screen._detail_index() == 1, "invalid movement preserves hand and selected details")
	await _drag((await _card_point(screen, 1)), _board_point(screen, 3, 1))
	_assert(screen.destination == Vector2i(3,1) and screen.run.state.cell == Vector2i(2,1), "movement drop drafts without committing")
	await _press(screen._confirm_rect().get_center())
	await _drag((await _card_point(screen, 0)), _board_point(screen, 11, 1))
	_assert(screen.run.plan[0] == null and screen.run.state.ammo == 30, "out-of-range enemy cannot be assigned")
	await _drag((await _card_point(screen, 0)), screen._slot_rect(0).get_center())
	_assert(screen.selected == 0 and screen.run.plan[0] == null, "attack drop on die waits for target")
	await _press(_board_point(screen, 4, 1))
	_assert(screen.run.plan[0] != null and screen.run.plan[0].id == "shot", "target click assigns an armed drag")
	await _drag((await _card_point(screen, 0)), (screen._card_rect(0).get_center() + Vector2(17, 0)))
	_assert(screen.run.plan[0] != null, "sliding an assigned hand card within the hand keeps the draft")
	await _drag(screen._slot_rect(0).get_center(), (await _card_point(screen, 0)))
	_assert(screen.run.plan[0] == null and screen.run.action_hand.size() == 4, "dragging die to hand withdraws the draft")
	_mouse_button((await _card_point(screen, 0)), true)
	await _motion(_board_point(screen, 4, 1), true)
	_assert(screen.dragging and screen.run.plan[0] == null, "drag preview keeps orders unchanged")
	await _capture("08-target-drag")
	await _escape_during_drag()
	_mouse_button(_board_point(screen, 4, 1), false)
	_assert(not screen.dragging and screen.run.plan[0] == null, "Escape cancels a drag without assigning")
	await _drag((await _card_point(screen, 0)), _board_point(screen, 4, 1))
	_assert(screen.run.plan[0] != null and screen.run.plan[0].id == "shot" and screen.run.state.ammo == 30, "enemy drop drafts attack without spending ammo")
	await _capture("03-roguelike-battle")
	await _press(screen._confirm_rect().get_center())
	_assert(screen.run.state.ammo == 29, "execute first attack")
	await _press(screen._confirm_rect().get_center())
	await _press((await _card_point(screen, 0)))
	await _press(_board_point(screen, 4, 1))
	await _press(screen._confirm_rect().get_center())
	await _press(screen._confirm_rect().get_center())
	await _press((await _card_point(screen, 0)))
	await _press(_board_point(screen, 4, 2))
	await _press(screen._confirm_rect().get_center())
	_assert(screen.run.phase == "upgrade", "three shots reach upgrade")
	await _press(Vector2(660, 509))
	if screen.run.phase == "move":
		await _press((await _card_point(screen, 0)))
		await _press(_board_point(screen, 4, 1))
		await _press(screen._confirm_rect().get_center())
		_assert(screen.run.phase == "move" and screen.run.remaining_moves() == 1, "two dice allow a second move")
		await _capture("05-second-move")
		await _press((await _card_point(screen, 0)))
		await _press(_board_point(screen, 5, 1))
		await _press(screen._confirm_rect().get_center())
		_assert(screen.run.phase == "plan" and screen.run.state.cell == Vector2i(5, 1), "second move ends the phase")
		var guard_index: int = screen.run.action_hand.find("guard")
		_assert(guard_index >= 0, "defense available in fixed hand")
		if guard_index >= 0:
			var from := await _card_point(screen, guard_index)
			await _drag(from, screen._slot_rect(0).get_center())
			_assert(screen.run.plan[0] != null and screen.run.plan[0].id == "guard", "defense drops directly on die")
			_assert(screen._detail_index() == guard_index and screen._detail_timing(guard_index, Cards.CARDS["guard"]).contains("实际 7"), "first die shows expected speed")
			await _drag(screen._slot_rect(0).get_center(), screen._slot_rect(1).get_center())
			_assert(screen.run.plan[0] == null and screen.run.plan[1] != null and screen.run.plan[1].id == "guard", "dragging between dice moves the draft")
			_assert(screen._detail_index() == guard_index and screen._detail_timing(guard_index, Cards.CARDS["guard"]).contains("实际 5"), "moving a selected card updates upper detail speed")
			await _capture("10-card-die-detail")
	screen.run.phase = "supply"
	screen.run.state.reason = "已击败第 1 层首领"
	screen.run.state.gold = 26
	screen._refresh()
	await _press(Vector2(960, 450))
	await _press(Vector2(960, 518))
	_assert(screen.run.state.recruit and screen.run.state.gold == 4, "supply controls buy ammo and recruit")
	await _capture("11-supply-before-floor-two")
	await _press(Vector2(960, 617))
	_assert(screen.run.floor_number == 2 and screen.run.team.size() == 2, "supply button enters second floor")
	await _press(screen._unit_button_rect(1).get_center())
	_assert(screen.run.active_unit == 1, "select guard via team controls")
	await _press(screen._confirm_rect().get_center())
	_assert(screen.run.active_unit == 0 and screen.run.phase == "move", "guard finishing movement returns to infantry")
	await _press(screen._confirm_rect().get_center())
	_assert(screen.run.phase == "plan", "team enters action planning")
	await _press(screen._unit_button_rect(1).get_center())
	var cover_index: int = screen.run.action_hand.find("cover")
	_assert(cover_index >= 0, "guard's support card in opening hand")
	if cover_index >= 0:
		var ally_position := screen._cell_rect(screen.run.ally_state(0).cell).get_center() as Vector2
		await _drag((await _card_point(screen, cover_index)), ally_position)
		_assert(screen.run.plan[0] != null and screen.run.plan[0].id == "cover" and screen.run.plan[0].target == 0, "support card dragged onto ally")
		_assert(screen.shown_preview.timeline.back().target == 1, "opening shot preview redirects to the guard")
		await _press(screen._hud_button_rect("queue").get_center())
		_assert(screen.popup == "queue" and screen.shown_preview.timeline.back().target == 1, "queue opens with the real redirection preview")
		await _capture("12-floor-two-cover")
		await _press(screen._hud_button_rect("queue").get_center())
		_assert(screen.popup.is_empty(), "repeat press closes queue")
		await _press(screen._unit_button_rect(0).get_center())
		_assert(screen.run.active_unit == 0 and screen.run.plan[0] == null, "infantry has a separate action plan")
		await _press(screen._unit_button_rect(1).get_center())
		_assert(screen.run.plan[0] != null and screen.run.plan[0].id == "cover", "switching preserves guard order")
	await _press(screen._confirm_rect().get_center())
	_assert(screen.run.round_number == 2, "shared turn executes from guard selection")
	await _press(screen._return_rect().get_center())
	_assert(not is_instance_valid(game.roguelike_layer) and game.phase == "menu", "back from active battle")
	_assert(root.content_scale_size == initial_size and root.content_scale_aspect == initial_aspect, "restores original canvas")
	_assert(game.is_processing() and game.is_processing_unhandled_input(), "league resumes input and processing")
	_assert(game.unlocked_lesson == initial_lesson, "preserves lesson progress")
	await _capture("04-league-return")
	await _press(Vector2(590, 550))
	var roaming_screen: Control = game.roguelike_layer.get_child(0)
	await _press(Vector2(970, 692))
	_assert(not roaming_screen.run.fixture and roaming_screen.run.layout.tiles.size() == 100, "random map is the default")
	var boundary: Vector2i = roaming_screen.run.layout.boundary.keys().front()
	var boundary_point := _board_point(roaming_screen, boundary.x, boundary.y)
	_assert(roaming_screen._grid_cell(boundary_point) == Vector2i(-1, -1), "irregular boundary has no playfield hitbox")
	var start: Vector2i = roaming_screen.run.state.cell
	var opening: Vector2 = await _card_point(roaming_screen, 0)
	var reach: Dictionary = roaming_screen.run.reachable(0)
	_assert(not reach.is_empty(), "spawn has a legal move")
	if not reach.is_empty():
		var destination: Vector2i = reach.keys().front()
		await _drag(opening, _board_point(roaming_screen, destination.x, destination.y))
		_assert(roaming_screen.destination == destination, "generated terrain hitbox matches visible tile")
		await _press(roaming_screen._confirm_rect().get_center())
		_assert(roaming_screen.run.state.cell != start and roaming_screen.run.is_explored(start), "movement preserves explored spawn tile")
	var focused: Vector2i = roaming_screen.run.state.cell
	var center := _board_point(roaming_screen, focused.x, focused.y)
	_assert(Camera.VIEW.has_point(center) and roaming_screen._grid_cell(center) == focused, "live camera follows the active unit and preserves tile coordinates")
	var view_size: Vector2 = roaming_screen.camera.visible_cells(roaming_screen.run).size
	_assert(view_size.x < float(roaming_screen.run.map_size().x), "follow view shows an enlarged subsection")
	await _capture("06-free-play")
	await _press(Maps.MINI.get_center())
	_assert(roaming_screen.map_open, "minimap opens the full map")
	await _capture("14-exploration-overview")
	var phase: String = roaming_screen.run.phase
	await _press(center)
	_assert(roaming_screen.map_open and roaming_screen.run.phase == phase and roaming_screen.run.state.cell == focused, "overview blocks battlefield orders")
	await _key(KEY_ESCAPE)
	_assert(not roaming_screen.map_open, "Escape closes the full map")
	await _key(KEY_M)
	_assert(roaming_screen.map_open, "M opens the full map")
	await _press(Maps.CLOSE.get_center())
	_assert(not roaming_screen.map_open, "map return button restores battle")
	var zoom_before: float = roaming_screen.camera.zoom
	await _zoom()
	_assert(roaming_screen.camera.zoom > zoom_before, "wheel zooms the live map")
	var zoomed: Vector2 = _board_point(roaming_screen, focused.x, focused.y)
	_assert(roaming_screen._grid_cell(zoomed) == focused, "zoom keeps click alignment")

	var expedition = roaming_screen.run
	expedition.phase = "plan"
	expedition.state.enemies.back().hp = 0
	expedition.execute()
	expedition.state.gold = 16
	roaming_screen._refresh()
	await _press(Vector2(960, 518))
	await _press(Vector2(960, 617))
	_assert(expedition.floor_number == 2 and expedition.layout.tiles.size() == 128 and expedition.team.size() == 2,
		"normal menu takes the expedition to a generated second floor")
	if expedition.floor_number == 2 and expedition.team.size() == 2:
		expedition.ally_state(1).hp = 0
		expedition.phase = "plan"
		expedition.state.enemies.back().hp = 0
		expedition.execute()
		expedition.state.gold = expedition.revival_cost()
		roaming_screen._refresh()
		await _capture("15-expedition-revival")
		await _press(Vector2(960, 518))
		_assert(expedition.ally_state(1).hp > 0 and expedition.state.gold == 0, "supply revival button spends gold and revives guard")
		await _press(Vector2(960, 617))
		_assert(expedition.floor_number == 3 and expedition.layout.room_location == "edge", "normal route opens the third-floor edge room")
		await _capture("16-expedition-third-floor")

	await _press(roaming_screen._return_rect().get_center())
	await _press(Vector2(590, 330))
	_assert(game.phase == "difficulty", "standard battle option")
	await _press(Vector2(590, 556))
	await _press(Vector2(590, 476))
	_assert(game.phase == "tutorial_menu", "tutorial option")
	if game.match_music != null:
		game.match_music.stop()
	if game.battle_audio != null:
		game.battle_audio.stop_all()
	for frame in 5:
		await process_frame
	_finish()

func _finish() -> void:
	print("AGENT_RESULT: ", JSON.stringify({"ok": failures.is_empty(), "failures": failures, "window": str(root.size)}))
	quit(0 if failures.is_empty() else 1)

