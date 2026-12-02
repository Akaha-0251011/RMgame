extends RefCounted

const Type = preload("res://scripts/ui/typeface.gd")
const Art = preload("res://scripts/ui/button_art.gd")
const Frame = preload("res://assets/arena/arena_deck.png")
const Mech = preload("res://assets/robots/infantry-tunnel-battle.png")

const TEXT := Color("#eef6ff")
const SOFT := Color("#adc2d5")
const KINDS := {
	"move": ["移动", "right", Color("#98e9ff")],
	"attack": ["攻击", "attack", Color("#ffb4a4")],
	"guard": ["防御", "shield", Color("#a9d9ff")],
	"evade": ["防御", "shield", Color("#a9d9ff")],
	"ready": ["效果", "log", Color("#ffdc9f")],
	"cool": ["效果", "heat", Color("#ffdc9f")],
	"cover": ["援护", "shield", Color("#7de8c3")],
	"taunt": ["挑衅", "attack", Color("#ffdc9f")],
}

static func accent(card: Dictionary) -> Color:
	return KINDS[card.kind][2]

static func _text(cv: CanvasItem, at: Vector2, value: String, size: int, color: Color, font: Font = Type.BODY) -> void:
	cv.draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

static func _cost(card: Dictionary) -> String:
	if card.kind == "attack":
		return "弹丸 %d" % (card.ammo * card.offsets.size())
	return "功率 %d" % card.get("cost", 0)

static func _effect(card: Dictionary) -> String:
	match card.kind:
		"move": return "移动 ≤%d 格" % card.steps
		"attack": return "伤害 %d" % card.damage if card.offsets.size() == 1 else "%d 伤害 ×%d" % [card.damage, card.offsets.size()]
		"guard": return "格挡 %d" % card.value
		"evade": return "闪避 %d" % card.value
		"ready": return "下回合多抽 1 张"
		"cool": return "热量 −1"
		"cover": return "代接一次攻击"
		"taunt": return "吸引后续攻击"
	return ""

static func _hex(cv: CanvasItem, center: Vector2, radius: float, fill: Color, stroke: Color, width: float = 1.5) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		var a := TAU * i / 6.0 - PI / 6.0
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	cv.draw_colored_polygon(pts, fill)
	var loop := pts.duplicate()
	loop.append(pts[0])
	cv.draw_polyline(loop, stroke, width)

static func _mech_thumb(cv: CanvasItem, rect: Rect2, card: Dictionary, tint: Color, unavailable: bool) -> void:
	var row: Array = KINDS[card.kind]
	var alpha := 0.93 if not unavailable else 0.42
	var modulate := Color(tint.r, tint.g, tint.b, alpha)
	var tile := Mech.get_size() / 2.0
	var art := rect.grow(-3)
	if card.kind in ["move", "attack"]:
		var atlas_origin := Vector2(tile.x, tile.y if card.kind == "attack" else 0.0)
		cv.draw_texture_rect_region(Mech, art, Rect2(atlas_origin, tile), modulate)
	else:
		Art.draw_icon(cv, rect.get_center(), row[1], Color(tint.r, tint.g, tint.b, alpha), minf(rect.size.x, rect.size.y) * 0.55)

static func _fit_text(cv: CanvasItem, at: Vector2, value: String, size: int, color: Color, font: Font, max_w: float) -> void:
	var s := size
	while s > 9 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 1
	cv.draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, s, color)

static func _cost_parts(card: Dictionary) -> Array:
	if card.kind == "attack":
		return ["弹丸", str(card.ammo * card.offsets.size())]
	return ["功率", str(card.get("cost", 0))]


static func compact(cv: CanvasItem, rect: Rect2, card: Dictionary, active: bool, raised: bool, unavailable: bool, assigned: int) -> void:
	var r := rect
	if raised:
		r.position.y -= 5
	var row: Array = KINDS[card.kind]
	var tint: Color = row[2]
	if unavailable:
		tint = tint.lerp(Color("#778d9f"), 0.65)
	var border_alpha := 1.0 if (active or raised) else 0.55
	var border_color := Color(tint.r, tint.g, tint.b, border_alpha)

	cv.draw_rect(r.grow(1), Color(0.03, 0.05, 0.09, 0.94))
	cv.draw_texture_rect(Frame, r, false, Color("#2a3a50") if not active else Color("#344e68"))

	var band_h := 4.0
	cv.draw_rect(Rect2(r.position, Vector2(r.size.x, band_h)), tint)
	cv.draw_rect(Rect2(r.position + Vector2(0, band_h), Vector2(3, r.size.y - band_h)), Color(tint.r, tint.g, tint.b, 0.5))
	cv.draw_rect(r, border_color, false, 2.0 if active or raised else 1.0)

	var parts := _cost_parts(card)
	var cost_unit: String = parts[0]
	var cost_num: String = parts[1]
	var hex_c := r.position + Vector2(16, 19)
	_hex(cv, hex_c, 11.0, Color("#0d1a28"), border_color, 1.5)
	var num_w := Type.READOUT.get_string_size(cost_num, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_text(cv, hex_c + Vector2(-num_w * 0.5, 5), cost_num, 13, TEXT, Type.READOUT)
	_text(cv, r.position + Vector2(30, 23), cost_unit, 14, TEXT)

	if assigned >= 0:
		var slot_str := "槽%d" % (assigned + 1)
		var slot_w := Type.BODY.get_string_size(slot_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		_text(cv, r.position + Vector2(r.size.x - slot_w - 6, 22), slot_str, 11, tint)

	var thumb := Rect2(r.position + Vector2((r.size.x - 46) * 0.5, 28), Vector2(46, 36))
	cv.draw_rect(thumb, Color("#1a2d40"))
	cv.draw_rect(thumb, Color(tint.r, tint.g, tint.b, 0.25), false, 1.0)
	_mech_thumb(cv, thumb, card, tint, unavailable)

	var name_y := 80.0
	_fit_text(cv, r.position + Vector2(7, name_y), card.label, 17, TEXT, Type.DISPLAY, r.size.x - 14)

	var eff := _effect(card) if not unavailable else "暂不可用"
	var eff_color := SOFT if not unavailable else Color("#778d9f")
	_fit_text(cv, r.position + Vector2(7, name_y + 16), eff, 14, eff_color, Type.BODY, r.size.x - 14)

	if active or raised:
		var tri_center := Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y + 4)
		var tri := PackedVector2Array([tri_center + Vector2(-5, 0), tri_center + Vector2(5, 0), tri_center + Vector2(0, 5)])
		cv.draw_colored_polygon(tri, tint)


static func detail(cv: CanvasItem, rect: Rect2, card: Dictionary, timing: String, description: String) -> void:
	var tint := accent(card)
	var o := rect.position

	cv.draw_rect(rect, Color("#0f1b2a"))
	cv.draw_rect(rect, Color(tint.r, tint.g, tint.b, 0.5), false, 1.5)

	cv.draw_rect(Rect2(o, Vector2(rect.size.x, 4)), tint)
	cv.draw_rect(Rect2(o + Vector2(0, 4), Vector2(4, rect.size.y - 4)), Color(tint.r, tint.g, tint.b, 0.35))

	Art.draw_icon(cv, o + Vector2(22, 26), KINDS[card.kind][1], tint, 18)
	_text(cv, o + Vector2(42, 32), card.label, 22, TEXT, Type.DISPLAY)

	var kind_label: String = KINDS[card.kind][0]
	var cost_full := _cost(card)
	var meta := "%s · %s" % [kind_label, cost_full]
	var meta_w := Type.BODY.get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_text(cv, o + Vector2(rect.size.x - meta_w - 14, 30), meta, 15, tint)

	cv.draw_line(o + Vector2(14, 42), o + Vector2(rect.size.x - 14, 42), Color(tint.r, tint.g, tint.b, 0.2), 1.0)

	_fit_text(cv, o + Vector2(14, 58), description, 15, TEXT, Type.BODY, rect.size.x - 28)

	_fit_text(cv, o + Vector2(14, 78), timing, 15, SOFT, Type.BODY, rect.size.x - 28)
