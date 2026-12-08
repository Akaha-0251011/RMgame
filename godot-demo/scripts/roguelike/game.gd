extends Control

signal exit_requested
signal fullscreen_requested

const Data = preload("res://scripts/roguelike/floor_data.gd")
const Run = preload("res://scripts/roguelike/floor_run.gd")
const CardFace = preload("res://scripts/roguelike/card_face.gd")
const Type = preload("res://scripts/ui/typeface.gd")
const Art = preload("res://scripts/ui/button_art.gd")
const Arena = preload("res://assets/arena/arena_deck.png")
const ResultBlue = preload("res://assets/ui/match_result/blue_background.png")
const ResultRed = preload("res://assets/ui/match_result/red_background.png")
const Crest = preload("res://assets/ui/match_result/blue_victory_crest.png")
const Infantry = preload("res://assets/robots/infantry-battle.png")
const Tunnel = preload("res://assets/robots/infantry-tunnel-battle.png")
const Dogleg = preload("res://assets/robots/infantry-dogleg-battle.png")
const AudioMove = preload("res://assets/sfx/move.wav")
const AudioFire = preload("res://assets/sfx/fire.wav")
const AudioResult = preload("res://assets/sfx/result.wav")
const AudioClick = preload("res://assets/sfx/button.wav")
const Ambient = preload("res://assets/music/menu.ogg")
const BLUE := Color("#72dfff")
const RED := Color("#ff777b")
const GOLD := Color("#ffd284")
const TEXT := Color("#ecf5ff")
const SOFT := Color("#a4b9ce")
const PANEL := Color("#101b29")

var run = Run.new()
var widgets: Control
var audio: AudioStreamPlayer
var music: AudioStreamPlayer
var selected := -1
var slot := 0
var destination := Vector2i(-1, -1)
var message := ""
var hover := Vector2i(-1, -1)
var theme_ui: Theme
var terrain_choice: OptionButton
var chassis_choice: OptionButton
var weapon_choice: OptionButton
var fixture_choice: CheckBox
var shown_preview: Dictionary
var drag_overlay: Control
var hovered_card := -1
var inspected_card := -1
var pressed_card := -1
var pressed_slot := -1
var dragging := false
var pointer := Vector2.ZERO
var press_point := Vector2.ZERO
const BattleHud = preload("res://scripts/roguelike/battle_hud.gd")
const Camera = preload("res://scripts/roguelike/battle_camera.gd")
const BattleStage = preload("res://scripts/roguelike/battle_stage_3d.gd")
const Maps = preload("res://scripts/roguelike/exploration_map.gd")
var camera = Camera.new()
var world_clip: Control
var world_canvas: Node2D
var stage: TextureRect
var orbit_button := MOUSE_BUTTON_NONE
var minimap_button: Button
var map_open := false
var hand_open := false
var popup := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var background := ColorRect.new()
	background.color = Color("#0a101a")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.show_behind_parent = true
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_clip = Control.new()
	world_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_clip.clip_contents = true
	world_clip.show_behind_parent = true
	add_child(world_clip)
	world_clip.position = Camera.CLIP.position
	world_clip.size = Camera.CLIP.size
	stage = BattleStage.new()
	world_clip.add_child(stage)
	world_canvas = Node2D.new()
	world_canvas.position = -Camera.CLIP.position
	world_clip.add_child(world_canvas)
	world_canvas.draw.connect(func(): BattleHud.grid(world_canvas, self))
	widgets = Control.new()
	widgets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(widgets)
	drag_overlay = Control.new()
	drag_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_overlay.z_index = 10
	drag_overlay.draw.connect(_draw_card_overlay)
	add_child(drag_overlay)
	get_window().focus_exited.connect(_abort_card_pointer)
	audio = AudioStreamPlayer.new()
	audio.volume_db = -12.0
	audio.bus = &"SFX"
	add_child(audio)
	music = AudioStreamPlayer.new()
	music.volume_db = -23.0
	music.bus = &"Music"
	music.stream = Ambient
	add_child(music)
	music.finished.connect(func(): music.play())
	theme_ui = _make_theme()
	_refresh()

func _make_theme() -> Theme:
	var style := Theme.new()
	style.default_font = Type.BODY
	style.default_font_size = 16
	style.set_color("font_color", "Button", TEXT)
	style.set_color("font_hover_color", "Button", Color.WHITE)
	style.set_color("font_disabled_color", "Button", Color("#627489"))
	for name in ["normal", "hover", "pressed", "disabled", "focus"]:
		var colors := {
			"normal": [Color("#1c2e43"), Color("#405b72")], "hover": [Color("#293e56"), BLUE],
			"pressed": [Color("#214e66"), BLUE], "disabled": [Color("#111b29"), Color("#293a4d")],
			"focus": [Color.TRANSPARENT, GOLD],
		}
		var box := _box(colors[name][0], colors[name][1], 1 if name != "focus" else 2)
		style.set_stylebox(name, "Button", box)
		style.set_stylebox(name, "OptionButton", box)
		style.set_stylebox("panel", "PopupMenu", _box(Color("#1c2e43"), Color("#405b72")))
		style.set_color("font_color", "PopupMenu", TEXT)
	return style

func _box(fill: Color, edge: Color, border := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(border)
	box.set_corner_radius_all(4)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(side, 10)
	return box

func _position(node: Control, pos: Vector2, extent: Vector2) -> void:
	node.position = pos
	node.size = extent
	node.theme = theme_ui
	widgets.add_child(node)

func _button(rect: Rect2, caption: String, action: Callable, active := false, disabled := false, font_size := 17) -> Button:
	var button := Button.new()
	button.text = caption
	button.disabled = disabled
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", font_size)
	button.clip_text = true
	if active:
		button.add_theme_stylebox_override("normal", _box(Color("#1c4d63"), BLUE, 2))
	button.pressed.connect(action)
	_position(button, rect.position, rect.size)
	return button

func _options(rect: Rect2, values: Array, index: int) -> OptionButton:
	var control := OptionButton.new()
	for item: String in values:
		control.add_item(item)
	control.select(index)
	_position(control, rect.position, rect.size)
	return control

func _play(sound: AudioStream) -> void:
	if DisplayServer.get_name() == "headless":
		return
	audio.stream = sound
	audio.play()

func _reset_selection() -> void:
	inspected_card = -1
	_clear_pointer()
	selected = -1
	slot = 0
	destination = Vector2i(-1, -1)
	message = ""

func _refresh() -> void:
	hovered_card = -1
	minimap_button = null
	var in_battle: bool = run.phase in ["move", "plan", "upgrade"]
	world_clip.visible = in_battle
	if in_battle:
		var previous_focus: Vector3 = camera.focus
		stage.sync(run, camera)
		if previous_focus != camera.focus:
			hover = Vector2i(-1, -1)
		world_canvas.queue_redraw()
	else:
		map_open = false
	drag_overlay.queue_redraw()
	for child in widgets.get_children():
		widgets.remove_child(child)
		child.queue_free()
	shown_preview = run.preview() if run.phase == "plan" else {}
	match run.phase:
		"setup": _setup_controls()
		"move", "plan":
			if map_open:
				_button(Maps.CLOSE, "返回", _toggle_map, true, false, 16)
			else:
				_battle_controls()
		"upgrade": _reward_controls()
		"supply", "complete", "lost": _end_controls()
	queue_redraw()

func _setup_controls() -> void:
	terrain_choice = _options(Rect2(810, 345, 420, 48), ["过洞 · 隧道", "狗腿 · 高地", "平衡 · 高地"], 0)
	chassis_choice = _options(Rect2(810, 431, 420, 48), ["血量优先 · 350 生命", "功率优先 · 100 功率上限"], 1)
	weapon_choice = _options(Rect2(810, 517, 420, 48), ["爆发优先 · 双段射击", "冷却优先 · 散热整备"], 0)
	terrain_choice.item_selected.connect(func(_index): queue_redraw())
	fixture_choice = CheckBox.new()
	fixture_choice.text = "固定战报（测试）"
	fixture_choice.button_pressed = false
	_position(fixture_choice, Vector2(805, 595), Vector2(430, 38))
	var start := _button(Rect2(810, 664, 420, 58), "部署步兵　→", _start, true, false, 22)
	start.grab_focus()
	_button(Rect2(91, 804, 230, 40), "返回联盟赛主菜单", _leave_mode, false, false, 16)

func _start() -> void:
	run.start({
		"terrain": terrain_choice.selected, "chassis": chassis_choice.selected,
		"weapon": weapon_choice.selected, "fixture": fixture_choice.button_pressed,
	})
	_reset_selection()
	_play(AudioClick)
	if DisplayServer.get_name() != "headless":
		music.play()
	_refresh()

func _battle_controls() -> void:
	_button(_camera_button_rect(0), "左旋", _camera_command.bind(KEY_Q), false, false, 14).tooltip_text = "左旋（Q），右键拖动也可自由调视角"
	_button(_camera_button_rect(1), "右旋", _camera_command.bind(KEY_E), false, false, 14).tooltip_text = "右旋（E），右键拖动也可自由调视角"
	_button(_camera_button_rect(2), "视角", _camera_command.bind(KEY_V), false, false, 14).tooltip_text = "切换视角（V），右键拖动也可自由调视角"
	_button(_camera_button_rect(3), "复位", _camera_command.bind(KEY_R), false, false, 14).tooltip_text = "恢复默认镜头（R），中键拖动可平移"
	minimap_button = _button(Maps.MINI, "", _toggle_map)
	minimap_button.accessibility_name = "打开本层地图"
	minimap_button.tooltip_text = "大地图（M）"
	for style in ["normal", "hover", "pressed"]:
		minimap_button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	minimap_button.visible = not _aiming()
	var moving: bool = run.phase == "move"
	for key: String in BattleHud.KEYS:
		var toggle := _button(BattleHud.hud_button_rect(key), BattleHud.LABELS[key], _toggle_popup.bind(key), popup == key or key == "hand" and hand_open, false, 18)
		toggle.tooltip_text = BattleHud.TIPS[key]
	var menu := _button(BattleHud.hud_button_rect("menu"), "菜单", _leave_mode, false, false, 15)
	menu.tooltip_text = "返回联盟赛主菜单"
	if run.team.size() > 1:
		for index in run.team.size():
			var ally: Dictionary = run.ally_state(index)
			var unit_button := _button(BattleHud.unit_button_rect(index), ("步" if index == 0 else "护") + ("✕" if ally.hp <= 0 else ""), _switch_unit.bind(index), index == run.active_unit, ally.hp <= 0 or moving and run.team[index].move_done, 16)
			unit_button.tooltip_text = run.unit_name(index) + (" · 阵亡" if ally.hp <= 0 else " · 已移动" if moving and run.team[index].move_done else "")
	if hand_open:
		for i in _hand().size():
			_hand_card(i)
	if not moving:
		for i in run.dice.size():
			var draft = run.plan[i]
			var caption: String = str(run.dice[i])
			var slot_button := _button(BattleHud.slot_rect(i), caption, _select_slot.bind(i), slot == i, false, 16)
			slot_button.tooltip_text = ("骰槽 %d · %s" % [i + 1, Data.CARDS[draft.id].label]) if draft != null else "骰槽 %d · 空，拖牌入槽" % (i + 1)
		if run.plan.size() == 2:
			_button(BattleHud.hud_button_rect("swap"), "换骰", _swap_slots, false, run.plan[0] == null and run.plan[1] == null, 15)
	var undo := _button(BattleHud.hud_button_rect("undo"), "撤销", _cancel, false, false, 15)
	undo.tooltip_text = "Esc · 取消选牌或清空当前骰槽"
	var confirm_caption := "待命"
	if moving:
		confirm_caption = "移动" if destination.x >= 0 else "结束" if run.move_cards_used > 0 else "待命"
	else:
		confirm_caption = "执行"
	var confirm := _button(BattleHud.confirm_rect(), confirm_caption, _confirm, true, false, 20)
	confirm.tooltip_text = "确认此张移动卡" if destination.x >= 0 else "结束移动阶段" if moving and run.move_cards_used > 0 else "原地待命" if moving else "执行本回合编排"
	if not popup.is_empty():
		var close := _button(BattleHud.close_rect(popup, self), "×", _toggle_popup.bind(popup), false, false, 16)
		close.tooltip_text = "关闭浮窗（Esc）"


func _switch_unit(index: int) -> void:
	if run.select_unit(index):
		_reset_selection()
		inspected_card = -1
		_refresh()

func _aiming() -> bool:
	return selected >= 0 or dragging

func _toggle_map() -> void:
	map_open = not map_open
	orbit_button = MOUSE_BUTTON_NONE
	popup = ""
	_clear_pointer()
	_refresh()

func _needs_target(card: Dictionary) -> bool:
	return card.kind in ["attack", "cover", "taunt"]

func _hand() -> Array:
	return run.move_hand if run.phase == "move" else run.action_hand

func _card_rect(index: int) -> Rect2:
	return BattleHud.card_rect(index)


func _slot_rect(index: int) -> Rect2:
	return BattleHud.slot_rect(index)


func _hand_index_at(point: Vector2) -> int:
	if not hand_open:
		return -1
	for i in _hand().size():
		if _card_rect(i).has_point(point):
			return i
	return -1


func _slot_at(point: Vector2) -> int:
	if run.phase == "plan":
		for i in run.plan.size():
			if _slot_rect(i).has_point(point):
				return i
	return -1


func _card_enabled(card: Dictionary) -> bool:
	return card.kind != "attack" or (not run.state.locked and not run.state.melt)

func _hand_card(index: int) -> void:
	var card: Dictionary = Data.CARDS[_hand()[index]]
	var item := _button(_card_rect(index), "", _choose_card.bind(index), false, not _card_enabled(card))
	item.accessibility_name = card.label + "，" + card.detail
	for style in ["normal", "hover", "pressed", "disabled"]:
		item.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	item.draw.connect(_paint_hand_card.bind(item, index, card))
	item.mouse_entered.connect(_peek_card.bind(index))
	item.mouse_exited.connect(_leave_card.bind(index))

func _paint_hand_card(item: Button, index: int, card: Dictionary) -> void:
	var assigned := _assigned_slot(index) if run.phase == "plan" else -1
	var picked := _detail_index() == index or assigned >= 0
	CardFace.compact(item, Rect2(Vector2.ZERO, item.size), card, picked, hovered_card == index and not dragging, item.disabled, assigned)

func _peek_card(index: int) -> void:
	hovered_card = index
	_refresh_card_art()

func _leave_card(index: int) -> void:
	if hovered_card == index:
		hovered_card = -1
		_refresh_card_art()

func _refresh_card_art() -> void:
	for item in widgets.get_children():
		item.queue_redraw()
	drag_overlay.queue_redraw()
	queue_redraw()

func _clear_pointer() -> void:
	pressed_card = -1
	pressed_slot = -1
	dragging = false

func _abort_card_pointer() -> void:
	orbit_button = MOUSE_BUTTON_NONE
	if pressed_card >= 0:
		_clear_pointer()
		_refresh_card_art()

func _input(event: InputEvent) -> void:
	if not run.phase in ["move", "plan"]:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		_toggle_map()
		get_viewport().set_input_as_handled()
		return
	if map_open:
		if event.is_action_pressed("ui_cancel"):
			_toggle_map()
			get_viewport().set_input_as_handled()
		return
	if pressed_card < 0 and _camera_input(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		if pressed_card >= 0:
			_clear_pointer()
			_refresh_card_art()
		elif selected >= 0 or inspected_card >= 0:
			_cancel()
		elif not popup.is_empty():
			popup = ""
			_refresh()
		elif hand_open:
			hand_open = false
			_refresh()
		else:
			_cancel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and pressed_card >= 0:
		pointer = event.position
		dragging = dragging or pointer.distance_to(press_point) >= 9.0
		if dragging:
			hover = _grid_cell(pointer)
			_refresh_card_art()
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and pressed_card >= 0:
		_clear_pointer()
		_refresh_card_art()
		get_viewport().set_input_as_handled()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var point: Vector2 = event.position
	if event.pressed:
		var index: int = _hand_index_at(point)
		var die_slot: int = _slot_at(point)
		if index < 0 and die_slot >= 0 and run.plan[die_slot] != null:
			index = run.plan[die_slot].index
		if index < 0 or not _card_enabled(Data.CARDS[_hand()[index]]):
			return
		pressed_card = index
		pressed_slot = die_slot
		press_point = point
		pointer = point
		get_viewport().set_input_as_handled()
	elif pressed_card >= 0:
		var index: int = pressed_card
		var from_slot: int = pressed_slot
		var was_drag: bool = dragging
		_clear_pointer()
		get_viewport().set_input_as_handled()
		if was_drag:
			_drop_card(index, point, from_slot)
		elif from_slot >= 0 and from_slot == _slot_at(point):
			_select_slot(from_slot)
		elif from_slot < 0 and index == _hand_index_at(point):
			_choose_card(index)
		else:
			_refresh_card_art()


func _drop_card(index: int, point: Vector2, from_slot: int) -> void:
	var existing: int = _assigned_slot(index)
	var cell: Vector2i = _grid_cell(point)
	var drop_slot: int = _slot_at(point)
	if run.phase == "move":
		if run.reachable(index).has(cell):
			selected = index
			inspected_card = index
			destination = cell
			message = "目的地 %s · 等待确认移动" % Data.coord(cell)
		else:
			message = "未选到可达格，移动草稿保留"
	elif drop_slot >= 0:
		var slotted: Dictionary = Data.CARDS[run.action_hand[index]]
		slot = drop_slot
		inspected_card = index
		if existing == drop_slot:
			selected = -1
		elif existing >= 0:
			run.swap_slots()
			selected = -1
		elif _needs_target(slotted):
			selected = index
		else:
			run.assign(slot, index)
			selected = -1
		message = ""
	elif from_slot >= 0 and _hand_drop_at(point):
		run.clear_slot(from_slot)
		slot = from_slot
		inspected_card = index
		selected = -1
		message = "已从骰槽收回手牌"
	else:
		var card: Dictionary = Data.CARDS[run.action_hand[index]]
		var action_slot: int = existing if existing >= 0 else slot
		if _needs_target(card) and run.assign(action_slot, index, run.target_at(run.action_hand[index], cell)):
			inspected_card = index
			selected = -1
			slot = action_slot
			if run.plan.size() > 1 and run.plan[1 - slot] == null:
				slot = 1 - slot
			message = ""
		elif not _needs_target(card) and cell == run.state.cell:
			inspected_card = index
			run.assign(action_slot, index)
			selected = -1
			if run.plan.size() > 1 and run.plan[1 - action_slot] == null:
				slot = 1 - action_slot
			message = ""
		else:
			message = "落点无效，原有草稿保留"
	_play(AudioClick)
	_refresh()


func _active_card() -> int:
	return pressed_card if dragging else selected

func _draw_card_overlay() -> void:
	if not run.phase in ["move", "plan"]:
		return
	var hand := _hand()
	if dragging and pressed_card >= 0 and pressed_card < hand.size():
		var card: Dictionary = Data.CARDS[hand[pressed_card]]
		_draw_drag_preview(card)

func _detail_index() -> int:
	var count := _hand().size()
	for index: int in [_active_card(), inspected_card, hovered_card]:
		if index >= 0 and index < count:
			return index
	return -1

func _detail_timing(index: int, card: Dictionary) -> String:
	if run.phase == "move":
		return "本回合还可使用 %d 张移动牌" % run.remaining_moves()
	var assigned := _assigned_slot(index)
	var die_slot := assigned if assigned >= 0 else slot
	if dragging:
		var drop_slot := _slot_at(pointer)
		if drop_slot >= 0:
			die_slot = drop_slot
	var speeds: Array[String] = []
	var changes: Array[String] = []
	for offset: int in card.offsets:
		speeds.append(str(run.dice[die_slot] + offset))
		changes.append("%+d" % offset)
	var timing := "骰槽 %d · 骰点 %d · 速度差 %s · 实际 %s" % [die_slot + 1, run.dice[die_slot], " / ".join(changes), " / ".join(speeds)]
	if assigned >= 0 and run.plan[assigned].target >= 0:
		timing += " · " + run.target_name(run.action_hand[index], run.plan[assigned].target)
	return timing

func _detail_description(card: Dictionary) -> String:
	match card.kind:
		"move":
			if card.cost > 0:
				return "最多走 %d 格 · 可使用机体匹配的跨越能力" % card.steps
			return "沿常规地形最多走 %d 格" % card.steps
		"attack":
			if card.offsets.size() == 1:
				return "射程 4 格 · 伤害 %d · 开火时热量 +1" % card.damage
			return "射程 4 格 · %d 伤害 ×%d 次 · 每次热量 +1" % [card.damage, card.offsets.size()]
		"guard":
			return "获得 %d 格挡 · 吸收伤害 · 持续到回合结束" % card.value
		"evade":
			return "闪避阈值 %d · 超过阈值时解除闪避" % card.value
		"ready":
			return "下回合额外抽取 1 张行为牌"
		"cool":
			return "降低 1 点热量 · 已登记禁火仍会结算"
	return card.detail

func _draw_card_details() -> void:
	var index: int = _detail_index()
	if index < 0:
		return
	var card: Dictionary = Data.CARDS[_hand()[index]]
	CardFace.detail(self, BattleHud.detail_rect(), card, _detail_timing(index, card), _detail_description(card))


func _draw_drag_preview(card: Dictionary) -> void:
	BattleHud.drag_preview(drag_overlay, self, card)


func _assigned_slot(index: int) -> int:
	for i in run.plan.size():
		var entry = run.plan[i]
		if entry != null and entry.index == index:
			return i
	return -1

func _choose_card(index: int) -> void:
	inspected_card = index
	message = ""
	if run.phase == "move":
		selected = index
		destination = Vector2i(-1, -1)
	else:
		var existing: int = _assigned_slot(index)
		if existing >= 0:
			slot = existing
		var card: Dictionary = Data.CARDS[run.action_hand[index]]
		if not _needs_target(card):
			run.assign(slot, index)
			selected = -1
			if run.plan.size() > 1 and run.plan[1 - slot] == null:
				slot = 1 - slot
		else:
			selected = index
	_play(AudioClick)
	_refresh()


func _select_slot(index: int) -> void:
	slot = index
	if selected < 0 and run.plan[index] != null:
		inspected_card = run.plan[index].index
	_refresh()


func _swap_slots() -> void:
	run.swap_slots()
	slot = 1 - slot
	_refresh()


func _gui_input(event: InputEvent) -> void:
	if map_open:
		return
	if event is InputEventMouseMotion and run.phase in ["move", "plan"]:
		var moved_to: Vector2i = _grid_cell(event.position)
		if hover != moved_to:
			hover = moved_to
			queue_redraw()
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not run.phase in ["move", "plan"]:
		return
	if not popup.is_empty() and BattleHud.popup_rect(popup, self).has_point(event.position):
		accept_event()
		return
	if _grid_cell(event.position).x < 0:
		return
	var at: Vector2i = _grid_cell(event.position)
	if run.phase == "move" and selected >= 0:
		if run.reachable(selected).has(at):
			destination = at
			message = "已选目的地 %s" % Data.coord(at)
		else:
			message = "当前移动卡无法到达该格"
	elif run.phase == "plan" and selected >= 0:
		var target: int = run.target_at(run.action_hand[selected], at)
		if run.assign(slot, selected, target):
			selected = -1
			if run.plan.size() > 1 and run.plan[1 - slot] == null:
				slot = 1 - slot
			message = ""
		else:
			message = "请选择一名存活队友" if Data.CARDS[run.action_hand[selected]].kind == "cover" else "请选择有效的敌方目标"
	_refresh()
	accept_event()


func _grid_cell(at: Vector2) -> Vector2i:
	var cell: Vector2i = camera.cell_at(at)
	return cell if run.has_map_cell(cell) else Vector2i(-1, -1)


func _camera_button_rect(index: int) -> Rect2:
	return Rect2(14, 540 + index * 39, 52, 34)


func _camera_command(key: Key) -> bool:
	match key:
		KEY_Q: camera.rotate_by(-30, 0)
		KEY_E: camera.rotate_by(30, 0)
		KEY_BRACKETLEFT, KEY_Z: camera.rotate_by(0, -8)
		KEY_BRACKETRIGHT, KEY_X: camera.rotate_by(0, 8)
		KEY_V: camera.next_preset()
		KEY_R: camera.reset()
		KEY_W: camera.pan_by(Vector2(0, -0.65))
		KEY_S: camera.pan_by(Vector2(0, 0.65))
		KEY_A: camera.pan_by(Vector2(-0.65, 0))
		KEY_D: camera.pan_by(Vector2(0.65, 0))
		_: return false
	_refresh_camera()
	return true


func _refresh_camera() -> void:
	camera.follow(run)
	stage.refresh_view()
	hover = Vector2i(-1, -1)
	world_canvas.queue_redraw()
	queue_redraw()


func _camera_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		return _camera_command(event.keycode)
	if event is InputEventMouseMotion and orbit_button != MOUSE_BUTTON_NONE:
		if orbit_button == MOUSE_BUTTON_RIGHT:
			camera.rotate_by(event.relative.x * 0.34, -event.relative.y * 0.25)
		else:
			camera.pan_by(-event.relative * 0.018 / camera.zoom)
		_refresh_camera()
		return true
	if event is InputEventMouseButton:
		if not event.pressed and event.button_index == orbit_button:
			orbit_button = MOUSE_BUTTON_NONE
			return true
		if not event.pressed or not Camera.VIEW.has_point(event.position):
			return false
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			orbit_button = event.button_index
			return true
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var amount := 0.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.15
			camera.zoom = clampf(camera.zoom + amount, Camera.MIN_ZOOM, Camera.MAX_ZOOM)
			_refresh_camera()
			return true
	return false


func _cancel() -> void:
	inspected_card = -1
	if run.phase == "move":
		_reset_selection()
	elif run.phase == "plan":
		if selected >= 0:
			selected = -1
		else:
			run.clear_slot(slot)
		message = ""
	_refresh()


func _confirm() -> void:
	if run.phase == "move":
		var moving: bool = destination.x >= 0
		if not run.confirm_move(selected if moving else -1, destination):
			return
		_play(AudioMove if moving else AudioClick)
	elif run.phase == "plan":
		if selected >= 0:
			message = "请选择目标，或按 Esc 取消这张牌"
			queue_redraw()
			return
		var did_attack := false
		for draft in run.plan:
			if draft != null and Data.CARDS[draft.id].kind == "attack":
				did_attack = true
		run.execute()
		_play(AudioResult if run.phase in ["supply", "complete", "lost"] else AudioFire if did_attack else AudioClick)
	_reset_selection()
	inspected_card = -1
	hand_open = false
	popup = ""
	_refresh()


func _reward_controls() -> void:
	var rewards: Array = run.reward_cards()
	for i in rewards.size():
		var id: String = rewards[i]
		var button := _button(Rect2(377, 488 + 63 * i, 686, 49), "%s　·　%s" % [Data.CARDS[id].label, Data.CARDS[id].detail],
			_take_reward.bind(id), i == 0)
		if i == 0:
			button.grab_focus()

func _take_reward(id: String) -> void:
	run.take_reward(id)
	_refresh()


func _end_controls() -> void:
	_button(Rect2(790, 654, 460, 43), "返回联盟赛主菜单", _leave_mode, false, false, 16)
	if run.phase == "supply":
		for index in run.team.size():
			var ally: Dictionary = run.ally_state(index)
			var area := Rect2(790, 420 + index * 68, 460, 56)
			if ally.hp <= 0:
				_button(area, "复活%s   /   %d 金" % [run.unit_name(index), run.revival_cost()],
					func(): run.revive(index); _refresh(), false, not run.can_revive(index))
			else:
				var caption := "购买 10 枚小弹丸   /   6 金" if run.team.size() == 1 else "%s · 补弹 +10   /   6 金" % run.unit_name(index)
				_button(area, caption, func(): run.buy_ammo(index); _refresh(), false, run.state.gold < 6)
		if run.team.size() == 1:
			_button(Rect2(790, 488, 460, 56), "护卫哨兵已加入" if run.state.recruit else "招募护卫哨兵   /   16 金",
				func(): run.recruit(); _refresh(), false, run.state.gold < 16 or run.state.recruit)
		_button(Rect2(790, 588, 460, 56), "出发 · 第 %d 层  →" % run.next_floor_number(), _enter_next_floor, true).grab_focus()
	else:
		_button(Rect2(790, 558, 460, 58), "返回赛前配置  →", _reset, true).grab_focus()

func _enter_next_floor() -> void:
	if run.finish_supply():
		_reset_selection()
		inspected_card = -1
	_refresh()

func _reset() -> void:
	run = Run.new()
	camera = Camera.new()
	music.stop()
	_reset_selection()
	_refresh()

func _leave_mode() -> void:
	audio.stop()
	music.stop()
	exit_requested.emit()

func _toggle_fullscreen() -> void:
	fullscreen_requested.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F11:
		_toggle_fullscreen()
	elif event.keycode == KEY_ESCAPE and run.phase in ["move", "plan"]:
		if pressed_card >= 0:
			_clear_pointer()
			_refresh_card_art()
		elif selected >= 0 or inspected_card >= 0:
			_cancel()
		elif not popup.is_empty():
			popup = ""
			_refresh()
		elif hand_open:
			hand_open = false
			_refresh()
		else:
			_cancel()
	elif not map_open and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and run.phase in ["move", "plan"]:
		_confirm()


func _text(at: Vector2, caption: String, font_size := 17, color := TEXT, font: Font = Type.BODY) -> void:
	draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _panel(rect: Rect2, color := PANEL, accent := Color("#334c63")) -> void:
	draw_rect(rect, color)
	draw_rect(rect, accent, false, 1.0)
	draw_line(rect.position, rect.position + Vector2(43, 0), accent.lightened(0.22), 2)

func _draw() -> void:
	if run.phase == "setup":
		_draw_setup()
		return
	if run.phase in ["supply", "lost", "complete"]:
		_draw_end()
		return
	world_canvas.queue_redraw()
	if map_open:
		Maps.draw_large(self, run, camera)
		return
	_draw_battle()
	if run.phase == "upgrade":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.03, 0.05, 0.84))
		_panel(Rect2(330, 250, 780, 465), Color("#14263a"), BLUE)
		_text(Vector2(377, 325), "等级提升", 48, BLUE, Type.DISPLAY)
		_text(Vector2(377, 384), "%s · 等级 02" % run.unit_name(run.active_unit), 27, TEXT, Type.DISPLAY)
		_text(Vector2(377, 429), "下回合获得第二个速度骰。选择一张牌加入牌组。", 18, SOFT)

func _draw_setup() -> void:
	draw_texture_rect(Arena, Rect2(24, 24, 1392, 852), false, Color("#657f9e"))
	draw_rect(Rect2(41, 42, 1358, 815), Color(0.025, 0.05, 0.08, 0.73))
	draw_line(Vector2(73, 115), Vector2(1367, 115), Color("#47718e"), 1)
	_text(Vector2(78, 91), "RM 自走棋", 30, TEXT, Type.DISPLAY)
	_text(Vector2(1090, 91), "ROGUELIKE", 25, BLUE, Type.READOUT)
	_text(Vector2(80, 198), "远征测试", 65, TEXT, Type.DISPLAY)
	_text(Vector2(83, 244), "单步兵部署　／　连续棋盘战斗", 22, BLUE, Type.DISPLAY)
	var art := [Tunnel, Dogleg, Infantry][terrain_choice.selected] as Texture2D if is_instance_valid(terrain_choice) else Tunnel
	_draw_robot(art, Rect2(184, 273, 395, 340), Color.WHITE, 1)
	_text(Vector2(91, 698), "首层部署", 29, TEXT, Type.DISPLAY)
	_text(Vector2(92, 742), "击败楼层首领，经补给继续推进。", 17, SOFT)
	_text(Vector2(92, 779), "F11 切换全屏", 15, SOFT)
	_panel(Rect2(772, 221, 500, 546), Color("#111e2e"), Color("#466780"))
	_text(Vector2(810, 285), "赛前配置", 35, TEXT, Type.DISPLAY)
	_text(Vector2(810, 332), "地形构型", 17, BLUE)
	_text(Vector2(810, 418), "底盘", 17, BLUE)
	_text(Vector2(810, 504), "发射机构", 17, BLUE)

func _draw_battle() -> void:
	if is_instance_valid(minimap_button):
		minimap_button.visible = not _aiming()
		if minimap_button.visible:
			Maps.draw_minimap(self, run, camera)
	if not message.is_empty():
		draw_rect(Rect2(96, 2, 700, 26), Color(0.04, 0.07, 0.11, 0.85))
		_text(Vector2(104, 21), BattleHud.clip(message, 44), 15, GOLD)
	if hand_open:
		for i in _hand().size():
			draw_rect(_card_rect(i).grow(3), Color(0.03, 0.05, 0.09, 0.72))
	if not popup.is_empty():
		BattleHud.popup(self, self)
	_draw_card_details()


func _cell_rect(cell: Vector2i) -> Rect2:
	return camera.cell_rect(cell)


func _draw_robot(sheet: Texture2D, rect: Rect2, tint: Color, direction: int) -> void:
	var half := sheet.get_size() / 2.0
	var source := Rect2(Vector2(direction % 2, direction >> 1) * half, half)
	draw_texture_rect_region(sheet, rect, source, tint)

func _draw_end() -> void:
	var lost: bool = run.phase == "lost"
	draw_texture_rect(ResultRed if lost else ResultBlue, Rect2(Vector2(24,24),Vector2(1392,852)), false)
	draw_rect(Rect2(24,24,1392,852), Color(0.02,0.07,0.12,0.65))
	if not lost:
		draw_texture_rect(Crest, Rect2(138, 219, 390, 385), false)
	_panel(Rect2(747, 172, 550, 550), Color("#102033"), RED if lost else BLUE)
	_text(Vector2(790, 251), "任务失败" if lost else "补给层" if run.phase == "supply" else ("第 6 层结算" if run.floor_number == 5 else "第 %d 层结算" % run.floor_number), 55, RED if lost else BLUE, Type.DISPLAY)
	_text(Vector2(790, 315), run.state.reason, 23, TEXT, Type.DISPLAY)
	_text(Vector2(790, 360), "第 %d 回合　生命 %d　弹丸 %d　金币 %d" % [run.round_number, run.state.hp, run.state.ammo, run.state.gold], 19, TEXT)
	if run.phase == "supply":
		_text(Vector2(790, 574), "补给完成后，存活单位与牌组进入下一层。", 15, SOFT)
	elif run.phase == "complete":
		_text(Vector2(790, 441), "已通关 %d 个战斗层" % run.floor_number, 20, TEXT)


func _toggle_popup(key: String) -> void:
	if key == "hand":
		hand_open = not hand_open
	else:
		popup = "" if popup == key else key
	_play(AudioClick)
	_refresh()

func _unit_button_rect(index: int) -> Rect2:
	return BattleHud.unit_button_rect(index)

func _confirm_rect() -> Rect2:
	return BattleHud.confirm_rect()

func _return_rect() -> Rect2:
	return BattleHud.return_rect()

func _hud_button_rect(key: String) -> Rect2:
	return BattleHud.hud_button_rect(key)

func _hand_drop_at(point: Vector2) -> bool:
	if not hand_open or run.phase != "plan":
		return false
	if _slot_at(point) >= 0:
		return false
	if not BattleHud.hand_drop_rect().has_point(point):
		return false
	for i in _hand().size():
		if _card_rect(i).has_point(point):
			return true
	return false
