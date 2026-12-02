extends RefCounted

const Type = preload("res://scripts/ui/typeface.gd")
const Art = preload("res://scripts/ui/button_art.gd")
const CardFace = preload("res://scripts/roguelike/card_face.gd")
const Data = preload("res://scripts/roguelike/floor_data.gd")
const Arena = preload("res://assets/arena/arena_deck.png")
const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const TileArt = preload("res://scripts/roguelike/tile_art.gd")
const Infantry = preload("res://assets/robots/infantry-battle.png")
const Tunnel = preload("res://assets/robots/infantry-tunnel-battle.png")
const Dogleg = preload("res://assets/robots/infantry-dogleg-battle.png")
const Sentry = preload("res://assets/robots/sentry-battle.png")
const Heavy = preload("res://assets/robots/heavy-battle.png")

const Camera = preload("res://scripts/roguelike/battle_camera.gd")
const CARD_SIZE := Vector2(153, 102)
const BLUE := Color("#72dfff")
const RED := Color("#ff777b")
const GOLD := Color("#ffd284")
const TEXT := Color("#ecf5ff")
const SOFT := Color("#a4b9ce")
const PANEL := Color("#101b29")
const KEYS: Array[String] = ["hand", "queue", "resources", "log"]
const LABELS: Dictionary = {"hand": "牌", "queue": "序", "resources": "资", "log": "况"}
const TIPS: Dictionary = {
	"hand": "手牌 · 点击展开或收起",
	"queue": "行动顺位与敌方意图",
	"resources": "单位资源与楼层信息",
	"log": "战况记录"
}
const INTENT_NAMES: Dictionary = {
	"area": "区域攻击",
	"shot": "锁定射击",
	"guard": "举盾",
	"rest": "整备",
	"patrol": "调整站位"
}

static func card_rect(index: int) -> Rect2:
	return Rect2(Vector2(104 + index * 162, 736), CARD_SIZE)

static func slot_rect(index: int) -> Rect2:
	return Rect2(900 + index * 112, 846, 104, 44)

static func hand_drop_rect() -> Rect2:
	return Rect2(96, 728, 984, 116)

static func hud_button_rect(key: String) -> Rect2:
	match key:
		"hand": return Rect2(10, 846, 76, 44)
		"queue": return Rect2(1354, 34, 76, 44)
		"resources": return Rect2(1354, 86, 76, 44)
		"log": return Rect2(1354, 138, 76, 44)
		"menu": return Rect2(1354, 846, 76, 44)
		"swap": return Rect2(1128, 846, 100, 44)
		"undo": return Rect2(1236, 846, 76, 44)
	return Rect2()

static func confirm_rect() -> Rect2:
	return Rect2(1330, 786, 100, 52)

static func return_rect() -> Rect2:
	return hud_button_rect("menu")

static func unit_button_rect(index: int) -> Rect2:
	return Rect2(10, 34 + index * 50, 76, 44)

static func detail_rect() -> Rect2:
	return Rect2(96, 34, 358, 104)

static func popup_rect(key: String, g) -> Rect2:
	var run = g.run
	match key:
		"queue":
			if run.phase == "plan":
				var timeline: Array = run.visible_timeline(g.shown_preview.get("timeline", []))
				var count: int = mini(8, timeline.size())
				var height: float = 62.0 + maxf(1, count) * 26.0 + 14.0
				if not g.shown_preview.is_empty():
					height += 26.0
					var next: Dictionary = g.shown_preview.state
					if bool(next.melt) or bool(next.hot):
						height += 22.0
				return Rect2(1010, 190, 340, clampf(height, 112, 360))
			var intents: Array = run.visible_intents()
			return Rect2(1010, 190, 340, clampf(62.0 + maxf(1, intents.size()) * 30.0 + 12.0, 112, 300))
		"resources":
			return Rect2(1046, 190, 304, 316)
		"log":
			var lines: Array = run.log_lines
			var shown: int = mini(9, lines.size())
			return Rect2(1010, 190, 340, clampf(62.0 + maxf(1, shown) * 24.0 + 12.0, 112, 300))
	return Rect2()

static func close_rect(key: String, g) -> Rect2:
	var rect: Rect2 = popup_rect(key, g)
	if rect.size == Vector2.ZERO:
		return Rect2()
	return Rect2(rect.position.x + rect.size.x - 52, rect.position.y + 4, 44, 32)

static func text(cv: CanvasItem, at: Vector2, caption: String, size := 17, color := TEXT, font: Font = Type.BODY) -> void:
	cv.draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

static func panel(cv: CanvasItem, rect: Rect2, fill := PANEL, accent := Color("#334c63")) -> void:
	cv.draw_rect(rect, fill)
	cv.draw_rect(rect, accent, false, 1.0)
	cv.draw_line(rect.position, rect.position + Vector2(43, 0), accent.lightened(0.22), 2)

static func clip(value: String, length: int) -> String:
	return value if value.length() <= length else value.left(length - 1) + "…"

static func robot(cv: CanvasItem, sheet: Texture2D, rect: Rect2, tint: Color, direction: int) -> void:
	var half: Vector2 = sheet.get_size() / 2.0
	cv.draw_texture_rect_region(sheet, rect, Rect2(Vector2(direction % 2, direction >> 1) * half, half), tint)

static func speed_badge(cv: CanvasItem, center: Vector2, number: String, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		var a: float = TAU * i / 6.0 - PI / 6.0
		pts.append(center + Vector2(cos(a), sin(a)) * 14.0)
	cv.draw_colored_polygon(pts, Color("#142436"))
	var loop: PackedVector2Array = pts.duplicate()
	loop.append(pts[0])
	cv.draw_polyline(loop, color, 1.5)
	text(cv, center + Vector2(-5.0 if number.length() == 1 else -9.0, 6), number, 17, color, Type.READOUT)

static func unit(cv: CanvasItem, rect: Rect2, sprite: Texture2D, hp: int, maximum: int, color: Color, facing: int, marked: bool, tag := "", focus := false) -> void:
	var height := minf(rect.size.x, rect.size.y)
	var center: Vector2 = rect.get_center() + Vector2(0, height * 0.10)
	cv.draw_circle(center, height * 0.36, Color(0.02, 0.04, 0.06, 0.68))
	cv.draw_arc(center, height * 0.36, 0, TAU, 32, color, 2.5 if marked else 1.2, true)
	if marked:
		cv.draw_rect(rect.grow(-3), color, false, 2)
	var art_size := Vector2.ONE * height * (1.08 if focus else 0.90)
	robot(cv, sprite, Rect2(rect.get_center() - art_size * 0.5 - Vector2(0, height * 0.05), art_size), Color.WHITE, facing)
	var bar := Rect2(rect.position + Vector2(12, rect.size.y - 12), Vector2(rect.size.x - 24, 5))
	cv.draw_rect(bar, Color("#1a2835"))
	cv.draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp / maxi(1, maximum), 5)), color)
	if focus:
		var at := rect.get_center() - Vector2(0, height * 0.43)
		var pointer := PackedVector2Array([at + Vector2(-9, -4), at + Vector2(9, -4), at + Vector2(0, 7)])
		cv.draw_colored_polygon(pointer, Color("#dcfaff"))
		pointer.append(pointer[0])
		cv.draw_polyline(pointer, Color("#16334a"), 1.4, true)
	if not tag.is_empty():
		var mark := Rect2(rect.end - Vector2(20, 26), Vector2(10, 10))
		cv.draw_rect(mark, color)
		cv.draw_rect(mark, Color("#0b1420"), false, 1)

static func grid(cv: CanvasItem, g) -> void:
	var run = g.run
	if not run.has_boundary():
		cv.draw_texture_rect(Arena, Rect2(84, 22, 1272, 856), false)
	var dimensions: Vector2i = run.map_size()
	var rim := 1 if run.has_boundary() else 0
	for y in range(-rim, dimensions.y + rim):
		for x in range(-rim, dimensions.x + rim):
			var cell := Vector2i(x, y)
			var rect: Rect2 = g._cell_rect(cell)
			if not rect.intersects(Camera.VIEW):
				continue
			if not run.has_map_cell(cell):
				if run.has_boundary_cell(cell):
					TileArt.draw_tile(cv, rect, Layout.BOUNDARY, true)
				continue
			if not run.is_explored(cell):
				cv.draw_rect(rect, Color("#101824"))
				cv.draw_rect(rect, Color("#29364a"), false, 1)
				continue
			var visible: bool = run.is_visible(cell)
			var kind: int = run.tile_at(cell)
			if kind == Layout.SUPPLY and run.state.event_used:
				kind = Layout.DECK
			TileArt.draw_tile(cv, rect, kind, visible)
			if kind == Layout.SUPPLY:
				Art.draw_icon(cv, rect.get_center(), "ammo", Color("#c0ffac") if visible else Color("#729e75"), 25)
	for x in dimensions.x:
		var rect: Rect2 = g._cell_rect(Vector2i(x, 0))
		text(cv, Vector2(rect.get_center().x - 5, Camera.VIEW.position.y - 6), char(65 + x), 14, SOFT, Type.READOUT)
	for y in dimensions.y:
		var rect: Rect2 = g._cell_rect(Vector2i(0, y))
		text(cv, Vector2(Camera.VIEW.position.x - 22, rect.get_center().y + 5), str(y + 1), 15, SOFT, Type.READOUT)
	for intent: Dictionary in run.visible_intents():
		if intent.kind == "area":
			for cell: Vector2i in intent.area:
				if not run.is_visible(cell):
					continue
				var area_rect: Rect2 = g._cell_rect(cell).grow(-2)
				cv.draw_rect(area_rect, Color(1, 0.18, 0.22, 0.25))
				cv.draw_rect(area_rect, RED, false, 2)
				Art.draw_icon(cv, area_rect.position + Vector2(16, 16), "attack", RED, 18)
		elif intent.kind == "shot":
			var enemy: Dictionary = run.state.enemies[intent.enemy]
			var target: int = intent.target
			for row: Dictionary in run.visible_timeline(g.shown_preview.get("timeline", [])):
				if row.entry.side == 1 and row.entry.enemy == intent.enemy:
					target = row.target
					break
			cv.draw_dashed_line(g._cell_rect(enemy.cell).get_center(), g._cell_rect(run.ally_state(target).cell).get_center(), Color(1.0, 0.42, 0.48, 0.73), 2.3, 8)
	if run.phase == "move" and g._active_card() >= 0:
		for cell: Vector2i in run.reachable(g._active_card()).keys():
			var reach_rect: Rect2 = g._cell_rect(cell).grow(-3)
			cv.draw_rect(reach_rect, Color(0.22, 0.74, 1, 0.20))
			cv.draw_rect(reach_rect, BLUE, false, 1.5)
	if g.destination.x >= 0:
		cv.draw_rect(g._cell_rect(g.destination).grow(-3), Color(0.24, 0.78, 1, 0.32))
		cv.draw_rect(g._cell_rect(g.destination).grow(-3), BLUE, false, 3)
	if g.hover.x >= 0:
		cv.draw_rect(g._cell_rect(g.hover).grow(-1), Color(1, 1, 1, 0.40), false, 1)
	for i in run.state.enemies.size():
		var e: Dictionary = run.state.enemies[i]
		if not run.enemy_visible(i):
			continue
		var sheet: Texture2D = Dogleg if e.art == "infantry-dogleg" else Sentry if e.art == "sentry" else Heavy
		var tint: Color = RED if i == run.state.enemies.size() - 1 else GOLD if i == 2 else Color("#ff9b9e")
		var targeted := false
		if run.phase == "plan" and g._active_card() >= 0:
			var aim: Dictionary = Data.CARDS[g._hand()[g._active_card()]]
			targeted = aim.kind in ["attack", "taunt"] and run.can_target(aim, i)
		unit(cv, g._cell_rect(e.cell), sheet, e.hp, e.max_hp, tint, 3, targeted, "首领" if i == 3 else "精英" if i == 2 else "")
	if run.phase == "plan":
		for draft in run.plan:
			if draft != null and draft.target >= 0:
				cv.draw_dashed_line(g._cell_rect(run.state.cell).get_center(), g._cell_rect(run.target_cell(draft.id, draft.target)).get_center(), Color(0.32, 0.77, 1.0, 0.72), 2.5, 10)
	for index in run.team.size():
		var ally: Dictionary = run.ally_state(index)
		if ally.hp <= 0:
			continue
		var ally_sheet: Texture2D = ([Tunnel, Dogleg, Infantry][run.config.terrain] as Texture2D) if index == 0 else Sentry
		var marked: bool = run.active_unit == index
		if run.phase == "plan" and g._active_card() >= 0:
			var held: Dictionary = Data.CARDS[g._hand()[g._active_card()]]
			marked = marked or held.kind == "cover" and run.can_target(held, index)
		unit(cv, g._cell_rect(ally.cell), ally_sheet, ally.hp, ally.max_hp, BLUE, 1, marked, "护卫" if index == 1 else "", run.active_unit == index)

static func drag_preview(cv: CanvasItem, g, card: Dictionary) -> void:
	var run = g.run
	var pointer: Vector2 = g.pointer
	var cell: Vector2i = g._grid_cell(pointer)
	var target := -1
	var die_slot: int = g._slot_at(pointer)
	var valid := false
	if run.phase == "move":
		valid = run.reachable(g.pressed_card).has(cell)
	elif g._needs_target(card):
		target = run.target_at(run.action_hand[g.pressed_card], cell)
		valid = die_slot >= 0 or run.can_target(card, target)
	else:
		valid = die_slot >= 0 or cell == run.state.cell
	var color: Color = BLUE if valid else CardFace.accent(card)
	if run.phase == "plan" and g._needs_target(card) and cell.x >= 0:
		cv.draw_dashed_line(g._cell_rect(run.state.cell).get_center(), pointer, color, 3.0, 12.0)
		cv.draw_arc(pointer, 12, 0, TAU, 24, color, 2.5, true)
	if die_slot >= 0:
		cv.draw_rect(slot_rect(die_slot).grow(3), color, false, 3)
	var pos := Vector2(clampf(pointer.x + 22, 10, 1277), clampf(pointer.y + 12, 10, 730))
	if pointer.x > 1230:
		pos.x = pointer.x - 170
	CardFace.compact(cv, Rect2(pos, CARD_SIZE), card, valid, false, false, -1)
	if target >= 0 and run.phase == "plan" and run.can_target(card, target):
		cv.draw_rect(Rect2(pos + Vector2(0, -30), Vector2(186, 27)), Color("#122236"))
		text(cv, pos + Vector2(8, -10), run.target_name(run.action_hand[g.pressed_card], target), 14, TEXT)

static func popup(cv: CanvasItem, g) -> void:
	var run = g.run
	var key: String = g.popup
	var rect: Rect2 = popup_rect(key, g)
	if rect.size == Vector2.ZERO:
		return
	panel(cv, rect, Color("#0f1924ee"), BLUE)
	text(cv, rect.position + Vector2(16, 30), TIPS[key].split(" · ")[0], 20, BLUE, Type.DISPLAY)
	var y: float = rect.position.y + 62
	match key:
		"queue":
			if run.phase == "plan":
				var timeline: Array = run.visible_timeline(g.shown_preview.get("timeline", []))
				for i in mini(8, timeline.size()):
					var row: Dictionary = timeline[i]
					var entry: Dictionary = row.entry
					var label: String = row.text
					if entry.side == 0 and run.team.size() > 1:
						label = ("步兵" if entry.actor == 0 else "护卫") + " · " + label
					speed_badge(cv, Vector2(rect.position.x + 26, y - 4), str(entry.speed), BLUE if entry.side == 0 else RED)
					text(cv, Vector2(rect.position.x + 50, y), clip(label if not label.is_empty() else "行动", 18), 15, TEXT)
					y += 26
				if not g.shown_preview.is_empty():
					var next: Dictionary = g.shown_preview.state
					text(cv, Vector2(rect.position.x + 16, y + 8), "预计 弹%d 热%d 功%d" % [next.ammo, next.heat, next.power], 15, GOLD if (next.hot or next.melt) else SOFT)
					if next.melt or next.hot:
						text(cv, Vector2(rect.position.x + 16, y + 30), "预计熔毁" if next.melt else "预计下回合禁火", 15, RED)
			else:
				if run.visible_intents().is_empty():
					text(cv, Vector2(rect.position.x + 16, y), "敌方尚未锁定我方单位。", 15, SOFT)
				for intent: Dictionary in run.visible_intents():
					var foe: Dictionary = run.state.enemies[intent.enemy]
					var kind: String = INTENT_NAMES.get(intent.kind, "行动")
					speed_badge(cv, Vector2(rect.position.x + 26, y - 4), str(intent.speed), RED)
					text(cv, Vector2(rect.position.x + 50, y), clip("%s · %s" % [foe.label, kind], 18), 15, TEXT)
					y += 30
		"resources":
			var s: Dictionary = run.state
			text(cv, Vector2(rect.position.x + 16, y), "第 %d 层 · 回合 %02d" % [run.floor_number, run.round_number], 18, TEXT, Type.DISPLAY)
			text(cv, Vector2(rect.position.x + 16, y + 28), "%s LV.%d" % [run.unit_name(run.active_unit), s.level], 17, BLUE)
			var rows: Array = [["hp", "生命 %d/%d" % [s.hp, s.max_hp], TEXT], ["power", "功率 %d/%d" % [s.power, s.max_power], BLUE], ["ammo", "弹丸 %d" % s.ammo, TEXT], ["heat", "热量 %d/5" % s.heat, RED if s.heat >= 3 else GOLD], ["gold", "金币 %d" % s.gold, GOLD]]
			for i in rows.size():
				Art.draw_icon(cv, Vector2(rect.position.x + 26, y + 62 + i * 30), rows[i][0], rows[i][2], 18)
				text(cv, Vector2(rect.position.x + 46, y + 68 + i * 30), rows[i][1], 16, rows[i][2])
			var status: String = "熔毁" if s.melt else "禁火" if s.locked else "伤害 %d · 击败 %d" % [s.damage, s.kills]
			text(cv, Vector2(rect.position.x + 16, y + 226), status, 15, RED if (s.locked or s.melt) else SOFT)
		"log":
			var recent: Array = run.log_lines.slice(maxi(0, run.log_lines.size() - 9))
			for line: String in recent:
				text(cv, Vector2(rect.position.x + 16, y), clip(line, 21), 14, SOFT)
				y += 24
