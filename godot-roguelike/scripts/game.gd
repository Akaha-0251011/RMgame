extends Control

const Data = preload("res://scripts/floor_data.gd")
const Run = preload("res://scripts/floor_run.gd")
const Type = preload("res://scripts/ui/typeface.gd")
const Art = preload("res://scripts/ui/button_art.gd")
const Arena = preload("res://assets/arena/arena_deck.png")
const ArenaObjects = preload("res://assets/arena/arena_3d_deck.png")
const ResultBlue = preload("res://assets/ui/match_result/blue_background.png")
const ResultRed = preload("res://assets/ui/match_result/red_background.png")
const Crest = preload("res://assets/ui/match_result/blue_victory_crest.png")
const Infantry = preload("res://assets/robots/infantry-battle.png")
const Tunnel = preload("res://assets/robots/infantry-tunnel-battle.png")
const Dogleg = preload("res://assets/robots/infantry-dogleg-battle.png")
const Sentry = preload("res://assets/robots/sentry-battle.png")
const Heavy = preload("res://assets/robots/heavy-battle.png")
const AudioMove = preload("res://assets/sfx/move.wav")
const AudioFire = preload("res://assets/sfx/fire.wav")
const AudioResult = preload("res://assets/sfx/result.wav")
const AudioClick = preload("res://assets/sfx/button.wav")
const Ambient = preload("res://assets/music/menu.ogg")
const CELL := 70.0
const GRID := Rect2(58, 149, 840, 560)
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	widgets = Control.new()
	widgets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(widgets)
	audio = AudioStreamPlayer.new()
	audio.volume_db = -12.0
	add_child(audio)
	music = AudioStreamPlayer.new()
	music.volume_db = -23.0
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
	selected = -1
	slot = 0
	destination = Vector2i(-1, -1)
	message = ""

func _refresh() -> void:
	for child in widgets.get_children():
		widgets.remove_child(child)
		child.queue_free()
	shown_preview = run.preview() if run.phase == "plan" else {}
	match run.phase:
		"setup": _setup_controls()
		"move", "plan": _battle_controls()
		"upgrade": _reward_controls()
		"supply", "complete", "lost": _end_controls()
	queue_redraw()

func _setup_controls() -> void:
	terrain_choice = _options(Rect2(810, 345, 420, 48), ["过洞 · 隧道", "狗腿 · 高地", "平衡 · 高地"], 0)
	chassis_choice = _options(Rect2(810, 431, 420, 48), ["血量优先 · 350 生命", "功率优先 · 100 功率上限"], 1)
	weapon_choice = _options(Rect2(810, 517, 420, 48), ["爆发优先 · 双段射击", "冷却优先 · 散热整备"], 0)
	terrain_choice.item_selected.connect(func(_index): queue_redraw())
	fixture_choice = CheckBox.new()
	fixture_choice.text = "固定骰点与牌序 · 复现企划战报"
	fixture_choice.button_pressed = true
	_position(fixture_choice, Vector2(805, 595), Vector2(430, 38))
	var start := _button(Rect2(810, 664, 420, 58), "部署步兵　→", _start, true, false, 22)
	start.grab_focus()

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
	_button(Rect2(1305, 37, 100, 36), "全屏 F11", _toggle_fullscreen, false, false, 14)
	var moving: bool = run.phase == "move"
	var hand: Array = run.move_hand if moving else run.action_hand
	for i in hand.size():
		var card: Dictionary = Data.CARDS[hand[i]]
		var in_slot := _assigned_slot(i) if not moving else -1
		var text: String = card.label
		if in_slot >= 0:
			text += "  ·  槽 %d" % (in_slot + 1)
		var disabled: bool = (run.state.locked or run.state.melt) and card.kind == "attack"
		var item := _button(Rect2(35 + i * 162, 791, 153, 71), text, _choose_card.bind(i), selected == i or in_slot >= 0, disabled, 17)
		item.tooltip_text = card.detail
		item.alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.add_theme_constant_override("outline_size", 2)
		if not disabled:
			var tint := _card_color(card.kind)
			item.add_theme_color_override("font_color", tint)
			item.add_theme_stylebox_override("normal", _box(Color("#16283a") if selected != i else Color("#214b62"), tint if selected == i or in_slot >= 0 else Color("#415971"), 2 if selected == i or in_slot >= 0 else 1))
	if not moving:
		for i in run.dice.size():
			var draft = run.plan[i]
			var caption := str(run.dice[i])
			if draft != null:
				caption += "  " + Data.CARDS[draft.id].label
			else:
				caption += "  空槽"
			_button(Rect2(976 + i * 201, 165, 190, 42), caption, _select_slot.bind(i), slot == i)
	_button(Rect2(1040, 758, 135, 40), "撤销 Esc", _cancel, false, false, 15)
	if not moving and run.plan.size() == 2:
		_button(Rect2(1250, 219, 117, 29), "交换骰槽", _swap_slots, false, run.plan[0] == null and run.plan[1] == null, 14)
	var confirm := "确认移动" if destination.x >= 0 else "原地待命"
	if not moving:
		confirm = "执行本回合"
	_button(Rect2(1040, 810, 365, 51), confirm + "  →", _confirm, true, false, 20)
	_button(Rect2(1190, 758, 215, 40), "返回赛前配置", _reset, false, false, 15)

func _assigned_slot(index: int) -> int:
	for i in run.plan.size():
		var entry = run.plan[i]
		if entry != null and entry.index == index:
			return i
	return -1

func _choose_card(index: int) -> void:
	message = ""
	if run.phase == "move":
		selected = index
		destination = Vector2i(-1, -1)
	else:
		var existing := _assigned_slot(index)
		if existing >= 0:
			slot = existing
		var card: Dictionary = Data.CARDS[run.action_hand[index]]
		if card.kind != "attack":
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
	_refresh()

func _swap_slots() -> void:
	run.swap_slots()
	slot = 1 - slot
	_refresh()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and run.phase in ["move", "plan"]:
		var at := _grid_cell(event.position)
		if hover != at:
			hover = at
			queue_redraw()
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not run.phase in ["move", "plan"] or not GRID.has_point(event.position):
		return
	var at := _grid_cell(event.position)
	if run.phase == "move" and selected >= 0:
		if run.reachable(selected).has(at):
			destination = at
			message = "已选目的地 %s" % Data.coord(at)
		else:
			message = "当前移动卡无法到达该格"
	elif run.phase == "plan" and selected >= 0:
		var target: int = run.enemy_at(at)
		if run.assign(slot, selected, target):
			selected = -1
			if run.plan.size() > 1 and run.plan[1 - slot] == null:
				slot = 1 - slot
			message = ""
		else:
			message = "请选择射程内的存活敌人"
	_refresh()
	accept_event()

func _grid_cell(at: Vector2) -> Vector2i:
	return Vector2i(((at - GRID.position) / CELL).floor()) if GRID.has_point(at) else Vector2i(-1, -1)

func _cancel() -> void:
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
		var moving := destination.x >= 0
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
		_play(AudioResult if run.phase in ["supply", "lost"] else AudioFire if did_attack else AudioClick)
	_reset_selection()
	_refresh()

func _reward_controls() -> void:
	for i in Data.REWARDS.size():
		var id: String = Data.REWARDS[i]
		var button := _button(Rect2(377, 488 + 63 * i, 686, 49), "%s　·　%s" % [Data.CARDS[id].label, Data.CARDS[id].detail],
			_take_reward.bind(id), i == 0)
		if i == 0:
			button.grab_focus()

func _take_reward(id: String) -> void:
	run.take_reward(id)
	_refresh()


func _end_controls() -> void:
	if run.phase == "supply":
		_button(Rect2(790, 420, 460, 56), "购买 10 枚小弹丸   /   6 金", func(): run.buy_ammo(); _refresh(), false, run.state.gold < 6)
		_button(Rect2(790, 488, 460, 56), "护卫哨兵已加入" if run.state.recruit else "招募护卫哨兵   /   16 金", func(): run.recruit(); _refresh(), false, run.state.gold < 16 or run.state.recruit)
		_button(Rect2(790, 588, 460, 56), "确认补给结算  →", func(): run.finish_supply(); _refresh(), true).grab_focus()
	else:
		_button(Rect2(790, 558, 460, 58), "返回赛前配置  →", _reset, true).grab_focus()

func _reset() -> void:
	run = Run.new()
	music.stop()
	_reset_selection()
	_refresh()

func _toggle_fullscreen() -> void:
	if DisplayServer.get_name() != "headless":
		var window := get_window()
		window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F11:
		_toggle_fullscreen()
	elif event.keycode == KEY_ESCAPE and run.phase in ["move", "plan"]:
		_cancel()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and run.phase in ["move", "plan"]:
		_confirm()

func _card_color(kind: String) -> Color:
	match kind:
		"attack": return Color("#ffc0b3")
		"guard", "evade": return Color("#b9f0ff")
		"ready", "cool": return Color("#ffe1a7")
	return TEXT

func _text(at: Vector2, caption: String, font_size := 17, color := TEXT, font: Font = Type.BODY) -> void:
	draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _panel(rect: Rect2, color := PANEL, accent := Color("#334c63")) -> void:
	draw_rect(rect, color)
	draw_rect(rect, accent, false, 1.0)
	draw_line(rect.position, rect.position + Vector2(43, 0), accent.lightened(0.22), 2)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0a101a"))
	if run.phase == "setup":
		_draw_setup()
		return
	if run.phase in ["supply", "lost", "complete"]:
		_draw_end()
		return
	_draw_battle()
	if run.phase == "upgrade":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.03, 0.05, 0.84))
		_panel(Rect2(330, 250, 780, 465), Color("#14263a"), BLUE)
		_text(Vector2(377, 325), "等级提升", 48, BLUE, Type.DISPLAY)
		_text(Vector2(377, 384), "步兵 · 等级 02", 27, TEXT, Type.DISPLAY)
		_text(Vector2(377, 429), "下回合获得第二个速度骰。选择一张牌加入牌组。", 18, SOFT)

func _draw_setup() -> void:
	draw_texture_rect(Arena, Rect2(24, 24, 1392, 852), false, Color("#657f9e"))
	draw_rect(Rect2(41, 42, 1358, 815), Color(0.025, 0.05, 0.08, 0.73))
	draw_line(Vector2(73, 115), Vector2(1367, 115), Color("#47718e"), 1)
	_text(Vector2(78, 91), "RM 自走棋", 30, TEXT, Type.DISPLAY)
	_text(Vector2(1090, 91), "ROGUELIKE", 25, BLUE, Type.READOUT)
	_text(Vector2(80, 198), "首层试验场", 65, TEXT, Type.DISPLAY)
	_text(Vector2(83, 244), "单步兵部署　／　连续棋盘战斗", 22, BLUE, Type.DISPLAY)
	var art := [Tunnel, Dogleg, Infantry][terrain_choice.selected] as Texture2D if is_instance_valid(terrain_choice) else Tunnel
	_draw_robot(art, Rect2(184, 273, 395, 340), Color.WHITE, 1)
	_text(Vector2(91, 698), "C2 部署点", 29, TEXT, Type.DISPLAY)
	_text(Vector2(92, 742), "击败地图边缘的首领，解锁补给、招募与首层结算。", 17, SOFT)
	_text(Vector2(92, 779), "F11 切换全屏", 15, SOFT)
	_panel(Rect2(772, 221, 500, 546), Color("#111e2e"), Color("#466780"))
	_text(Vector2(810, 285), "赛前配置", 35, TEXT, Type.DISPLAY)
	_text(Vector2(810, 332), "地形构型", 17, BLUE)
	_text(Vector2(810, 418), "底盘", 17, BLUE)
	_text(Vector2(810, 504), "发射机构", 17, BLUE)

func _draw_battle() -> void:
	_panel(Rect2(24, 21, 1392, 88), Color("#142335"))
	_text(Vector2(45, 55), "首层试验场", 27, TEXT, Type.DISPLAY)
	_text(Vector2(46, 85), "击败楼层首领", 15, SOFT)
	_text(Vector2(223, 53), "回合", 15, SOFT)
	_text(Vector2(222, 88), "%02d" % run.round_number, 37, BLUE, Type.READOUT)
	var s: Dictionary = run.state
	Art.draw_resource_value(self, Vector2(328, 70), "hp", "%d/%d" % [s.hp, s.max_hp], TEXT, 20)
	Art.draw_resource_value(self, Vector2(503, 70), "power", "%d/%d" % [s.power, s.max_power], BLUE, 20)
	Art.draw_resource_value(self, Vector2(671, 70), "ammo", str(s.ammo), TEXT, 20)
	Art.draw_resource_value(self, Vector2(790, 70), "heat", "%d/5" % s.heat, RED if s.heat >= 3 else GOLD, 20)
	Art.draw_resource_value(self, Vector2(926, 70), "gold", str(s.gold), GOLD, 20)
	_text(Vector2(1051, 61), "步兵 LV.%d" % s.level, 20, TEXT, Type.DISPLAY)
	_text(Vector2(1051, 85), "熔毁" if s.melt else "禁火" if s.locked else "伤害 %d · 击败 %d" % [s.damage, s.kills], 13, RED if s.locked or s.melt else SOFT)
	_draw_grid()
	_draw_side()
	_panel(Rect2(24, 742, 999, 137), Color("#101c29"))
	var hand_title := "移动手牌" if run.phase == "move" else "行为手牌"
	var hint := "先选移动卡，再点击蓝色可达格" if run.phase == "move" else "选骰槽和行为卡，攻击牌需点击敌方目标"
	if selected >= 0 and run.phase in ["move", "plan"]:
		var hand: Array = run.move_hand if run.phase == "move" else run.action_hand
		hint = Data.CARDS[hand[selected]].detail
	_text(Vector2(36, 775), hand_title, 20, TEXT, Type.DISPLAY)
	_text(Vector2(174, 774), message if not message.is_empty() else hint, 15, BLUE if message.is_empty() else GOLD)

func _draw_grid() -> void:
	draw_texture_rect(Arena, Rect2(24, 120, 911, 611), false)
	draw_rect(GRID, Color(0.035, 0.055, 0.08, 0.55))
	for x in Data.SIZE.x:
		_text(Vector2(GRID.position.x + (x + 0.46) * CELL, 141), char(65+x), 15, TEXT, Type.READOUT)
	for y in Data.SIZE.y:
		_text(Vector2(36, GRID.position.y + (y + 0.58) * CELL), str(y+1), 16, TEXT, Type.READOUT)
		for x in Data.SIZE.x:
			var cell := Vector2i(x,y)
			var rect := _cell_rect(cell)
			draw_rect(rect, Color(0.62, 0.77, 0.91, 0.035 if (x+y) % 2 == 0 else 0.005))
			draw_rect(rect, Color(0.65, 0.81, 0.96, 0.20), false, 1)
	if not run.state.event_used:
		var rect := _cell_rect(Data.EVENT).grow(-5)
		draw_rect(rect, Color(0.48, 0.7, 0.3, 0.26))
		draw_rect(rect, Color("#a7d586"), false, 2)
		Art.draw_icon(self, rect.get_center() - Vector2(0, 6), "ammo", Color("#c0ffac"), 27)
		_text(rect.position + Vector2(12, 48), "补弹 +6", 12, TEXT)
	_draw_tile(Data.HIGH, Rect2(260, 125, 120, 125), "高地", GOLD)
	_draw_tile(Data.TUNNEL, Rect2(243, 14, 178, 116), "隧道", BLUE)
	for intent: Dictionary in run.intents:
		if intent.kind == "area":
			for cell: Vector2i in intent.area:
				var rect := _cell_rect(cell).grow(-2)
				draw_rect(rect, Color(1, 0.18, 0.22, 0.25))
				draw_rect(rect, RED, false, 2)
				Art.draw_icon(self, rect.position + Vector2(13, 13), "attack", RED, 15)
		elif intent.kind == "shot":
			var enemy: Dictionary = run.state.enemies[intent.enemy]
			var a := _cell_rect(enemy.cell).get_center()
			var b := _cell_rect(run.state.cell).get_center()
			draw_dashed_line(a, b, Color(1.0, 0.42, 0.48, 0.73), 2.3, 8)
	if run.phase == "move" and selected >= 0:
		for cell: Vector2i in run.reachable(selected).keys():
			var rect := _cell_rect(cell).grow(-3)
			draw_rect(rect, Color(0.22, 0.74, 1, 0.20))
			draw_rect(rect, BLUE, false, 1.5)
	if destination.x >= 0:
		draw_rect(_cell_rect(destination).grow(-3), Color(0.24, 0.78, 1, 0.32))
		draw_rect(_cell_rect(destination).grow(-3), BLUE, false, 3)
	if hover.x >= 0:
		draw_rect(_cell_rect(hover).grow(-1), Color(1,1,1,0.40), false, 1)
	for i in run.state.enemies.size():
		var unit: Dictionary = run.state.enemies[i]
		if unit.hp <= 0:
			continue
		var sheet := Dogleg if i == 0 else Sentry if i == 1 else Heavy
		var tint := RED if i == 3 else GOLD if i == 2 else Color("#ff9b9e")
		var target: bool = run.phase == "plan" and selected >= 0 and run.valid_target(i)
		_draw_unit(unit.cell, sheet, unit.hp, unit.max_hp, tint, 3, target, "首领" if i == 3 else "精英" if i == 2 else "")
	var player_sheet := [Tunnel, Dogleg, Infantry][run.config.terrain] as Texture2D
	_draw_unit(run.state.cell, player_sheet, run.state.hp, run.state.max_hp, BLUE, 1, true)

func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(GRID.position + Vector2(cell) * CELL, Vector2.ONE * CELL)

func _draw_tile(cell: Vector2i, source: Rect2, title: String, color: Color) -> void:
	var rect := _cell_rect(cell).grow(-5)
	draw_texture_rect_region(ArenaObjects, rect, source, Color("#a6bdce"))
	draw_rect(rect, color, false, 1)
	_text(rect.position + Vector2(3, 51), title, 12, TEXT)

func _draw_robot(sheet: Texture2D, rect: Rect2, tint: Color, direction: int) -> void:
	var half := sheet.get_size() / 2.0
	var source := Rect2(Vector2(direction % 2, direction >> 1) * half, half)
	draw_texture_rect_region(sheet, rect, source, tint)

func _draw_unit(cell: Vector2i, sprite: Texture2D, hp: int, maximum: int, color: Color, facing: int, marked: bool, tag := "") -> void:
	var rect := _cell_rect(cell)
	var center := rect.get_center() + Vector2(0, 9)
	draw_circle(center, 26, Color(0.02, 0.04, 0.06, 0.68))
	draw_arc(center, 26, 0, TAU, 28, color, 2.5 if marked else 1.2, true)
	if marked:
		draw_rect(rect.grow(-3), color, false, 2)
	_draw_robot(sprite, Rect2(rect.position + Vector2(3, 2), Vector2(64, 60)), Color.WHITE, facing)
	var bar := Rect2(rect.position + Vector2(8, 61), Vector2(54, 4))
	draw_rect(bar, Color("#1a2835"))
	draw_rect(Rect2(bar.position, Vector2(54.0 * hp / maximum, 4)), color)
	if tag.is_empty():
		_text(rect.position + Vector2(23, 13), str(hp), 14, TEXT, Type.READOUT)
	else:
		_text(rect.position + Vector2(4, 13), "%s %d" % [tag, hp], 12, color)

func _draw_side() -> void:
	var planning: bool = run.phase == "plan"
	_panel(Rect2(950, 120, 466, 611), Color("#111d2c"))
	_text(Vector2(976, 153), "攻防编排" if planning else "当前阶段　移动", 25, TEXT, Type.DISPLAY)
	if not planning:
		_text(Vector2(976, 194), "可选一张移动卡，或原地待命。", 16, SOFT)
	_text(Vector2(976, 244), "行动顺位" if planning else "敌方意图", 21, BLUE, Type.DISPLAY)
	var timeline: Array = shown_preview.get("timeline", [])
	if planning:
		for i in mini(8,timeline.size()):
			var row: Dictionary = timeline[i]
			var entry: Dictionary = row.entry
			var label: String = row.text
			if label.is_empty():
				label = "行动"
			_draw_queue_line(274 + i * 26, str(entry.speed), label, entry.side == 0)
	else:
		if run.intents.is_empty():
			_text(Vector2(976, 281), "尚未进入敌方锁敌范围。", 16, SOFT)
		for i in run.intents.size():
			var intent: Dictionary = run.intents[i]
			var enemy: Dictionary = run.state.enemies[intent.enemy]
			var intent_label: String = {"area":"区域攻击", "shot":"锁定射击", "guard":"举盾", "rest":"整备", "patrol":"调整站位"}[intent.kind]
			_draw_queue_line(274 + i * 32, str(intent.speed), "%s · %s" % [enemy.label, intent_label], false)
	if planning and not shown_preview.is_empty():
		var next: Dictionary = shown_preview.state
		_text(Vector2(976, 487), "预计  弹丸 %d  ·  热量 %d  ·  功率 %d" % [next.ammo, next.heat, next.power], 17, GOLD if next.hot or next.melt else TEXT)
		if next.melt or next.hot:
			_text(Vector2(976, 514), "预计熔毁" if next.melt else "预计下回合禁火", 16, RED)
	draw_line(Vector2(974, 536), Vector2(1393, 536), Color("#364d64"))
	_text(Vector2(976, 566), "战况记录", 20, TEXT, Type.DISPLAY)
	var recent: Array = run.log_lines.slice(maxi(0, run.log_lines.size() - 5))
	for i in recent.size():
		_text(Vector2(976, 594 + i * 24), _clip(recent[i], 29), 15, SOFT)

func _draw_queue_line(y: float, number: String, caption: String, ally: bool) -> void:
	var color := BLUE if ally else RED
	draw_rect(Rect2(976, y - 16, 32, 24), Color("#1e3449"))
	_text(Vector2(983, y + 2), number, 18, color, Type.READOUT)
	_text(Vector2(1018, y + 1), _clip(caption, 26), 14, TEXT)

func _clip(value: String, length: int) -> String:
	return value if value.length() <= length else value.left(length - 1) + "…"

func _draw_end() -> void:
	var lost: bool = run.phase == "lost"
	draw_texture_rect(ResultRed if lost else ResultBlue, Rect2(Vector2(24,24),Vector2(1392,852)), false)
	draw_rect(Rect2(24,24,1392,852), Color(0.02,0.07,0.12,0.65))
	if not lost:
		draw_texture_rect(Crest, Rect2(138, 219, 390, 385), false)
	_panel(Rect2(747, 172, 550, 550), Color("#102033"), RED if lost else BLUE)
	_text(Vector2(790, 251), "任务失败" if lost else "补给层" if run.phase == "supply" else "首层结算", 55, RED if lost else BLUE, Type.DISPLAY)
	_text(Vector2(790, 315), run.state.reason, 23, TEXT, Type.DISPLAY)
	_text(Vector2(790, 360), "第 %d 回合　生命 %d　弹丸 %d　金币 %d" % [run.round_number, run.state.hp, run.state.ammo, run.state.gold], 19, TEXT)
	if run.phase == "supply":
		_text(Vector2(790, 574), "复活费用 12 金 · 当前没有阵亡队员", 15, SOFT)
	elif run.phase == "complete":
		_text(Vector2(790, 441), "步兵 + 护卫哨兵 · 第二层待部署" if run.state.recruit else "步兵 · 第二层待部署", 20, TEXT)





