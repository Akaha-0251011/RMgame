extends RefCounted
## 机器人参考图和赛场地块的绘制。格位与通行规则来自 Board。

const Board := preload("res://scripts/core/board.gd")
const RobotTextures := preload("res://scripts/ui/robot_textures.gd")
const TYPE_GLYPH := {"infantry": "步", "sentry": "哨", "heavy": "重"}
# Atlas quadrants in right, down, left, up order.
const BATTLE_FRAMES := [1, 0, 3, 2]
const SENTRY_BATTLE_FRAMES := [3, 0, 1, 2]
# Muzzle coordinates inside each trimmed 2D atlas frame, in atlas order.
const MUZZLE_UV := {
	"infantry": [Vector2(0.45, 0.60), Vector2(0.82, 0.40), Vector2(0.50, 0.12), Vector2(0.14, 0.43)],
	"sentry": [Vector2(0.50, 0.40), Vector2(0.19, 0.30), Vector2(0.54, 0.06), Vector2(0.77, 0.32)],
	"heavy": [Vector2(0.48, 0.62), Vector2(0.85, 0.28), Vector2(0.52, 0.09), Vector2(0.13, 0.36)],
}
static var fog_mask: ImageTexture
static var fog_cells := {}

static func draw_portrait(cv: CanvasItem, panel: Rect2, type: String) -> void:
	_draw_plate(cv, panel, type, "portrait")

static func draw_squad_portrait(cv: CanvasItem, panel: Rect2, type: String, alive: bool) -> void:
	var art := RobotTextures.get_art(type, "portrait")
	if art == null:
		cv.draw_string(ThemeDB.fallback_font, panel.position + Vector2(22, 34), TYPE_GLYPH[type], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#86a7bf"))
		return
	var opacity := RobotTextures.opacity(type, "portrait") * (1.0 if alive else 0.36)
	cv.draw_texture_rect(art, _fit_art(panel, art), false, Color(Color.WHITE, opacity))

static func _fit_art(panel: Rect2, art: Texture2D) -> Rect2:
	var size := art.get_size()
	var fit := size * minf(panel.size.x / size.x, panel.size.y / size.y)
	return Rect2(panel.get_center() - fit * 0.5, fit)

static func _draw_plate(cv: CanvasItem, panel: Rect2, type: String, view: String) -> void:
	var center := panel.get_center()
	for y in range(0, int(panel.size.y), 20):
		cv.draw_line(panel.position + Vector2(0, y), panel.position + Vector2(panel.size.x, y), Color("#739cc2", 0.10))
	cv.draw_arc(center, minf(panel.size.x, panel.size.y) * 0.42, 0.0, TAU, 48, Color("#6eb6ed", 0.27), 1.0, true)
	var art := RobotTextures.get_art(type, view)
	if art == null:
		var label: String = TYPE_GLYPH[type]
		var font := ThemeDB.fallback_font
		cv.draw_string(font, center + Vector2(-17, 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("#6e9ebb"))
		return
	var bounds := _fit_art(panel, art)
	var alpha := RobotTextures.opacity(type, view)
	cv.draw_texture_rect(art, Rect2(bounds.position + Vector2(0, 3), bounds.size), false, Color("#050c18", 0.75 * alpha))
	cv.draw_texture_rect(art, bounds, false, Color(Color.WHITE, alpha))

static func draw_unit(cv: CanvasItem, type: String, fallen := false) -> void:
	var art := RobotTextures.get_art(type, "top_gray" if fallen else "top")
	var alpha := RobotTextures.opacity(type, "top") if art != null else 0.0
	var tint := Color("#bebebe") if fallen else Color.WHITE
	if alpha < 1.0:
		cv.draw_colored_polygon(PackedVector2Array([Vector2(-10, -9), Vector2(10, -9), Vector2(0, 14)]), Color(tint, 1.0 - alpha))
	if art == null:
		return
	var size := art.get_size()
	size *= 38.0 / maxf(size.x, size.y)
	var bounds := Rect2(-size * 0.5, size)
	cv.draw_texture_rect(art, bounds.grow(2.0), false, Color("#101822", alpha))
	cv.draw_texture_rect(art, bounds, false, Color(tint, alpha))

static func draw_piece(cv: CanvasItem, transform: Transform2D, center: Vector2, type: String, heading: float, fallen := false, drive := 0.0, bank := 0.0, cover := 0.0, tint := Color.WHITE) -> Vector2:
	var cardinal := posmod(roundi(heading / (PI * 0.5)), 4)
	var frame: int = (SENTRY_BATTLE_FRAMES if type == "sentry" else BATTLE_FRAMES)[cardinal]
	var view := ("battle_gray_%s" if fallen else "battle_%s") % frame
	var art := RobotTextures.get_art(type, view)
	var alpha := RobotTextures.opacity(type, view)
	if art == null or alpha <= 0.001:
		cv.draw_set_transform_matrix(transform * Transform2D(heading - PI * 0.5, center))
		draw_unit(cv, type, fallen)
		cv.draw_set_transform_matrix(transform)
		return center + Vector2.from_angle(heading) * 15.0
	var weight := 0.52 if type == "heavy" else 1.0
	var natural := 46.0 if type == "heavy" else 43.0
	var scale := natural * lerpf(1.0, 0.76, cover) / maxf(184.0, maxf(art.get_width(), art.get_height()))
	var size := art.get_size() * scale
	var shadow_center := center + Vector2(0, 11)
	cv.draw_set_transform_matrix(transform * Transform2D(0.0, Vector2(1.0, 0.38), 0.0, shadow_center))
	cv.draw_circle(Vector2.ZERO, 18.0, Color("#080e18", 0.23 * alpha), true, -1, true)
	cv.draw_circle(Vector2.ZERO, 14.0, Color("#070c14", (0.52 - drive * 0.15) * alpha), true, -1, true)
	var suspension := Vector2(1.0 + drive * 0.025, 1.0 - drive * 0.045)
	var lift := Vector2(0, -1.0 - drive * 2.7 * weight * (1.0 - cover))
	var body := Transform2D(bank * weight, suspension, 0.0, center + lift)
	cv.draw_set_transform_matrix(transform * body)
	var ink := Color("#b9bdc5") if fallen else tint
	cv.draw_texture_rect(art, Rect2(-size * 0.5, size), false, Color(ink, alpha))
	cv.draw_set_transform_matrix(transform)
	var nozzle: Vector2 = MUZZLE_UV[type][frame]
	return body * ((nozzle - Vector2.ONE * 0.5) * size)

static func assembly_state(unit: Dictionary) -> String:
	return unit.get("assembly", "unassembled" if unit["no_fire"] else "active")

static func draw_assembly_badge(cv: CanvasItem, center: Vector2, state: String) -> void:
	var ink: Color = {"unassembled": Color("#ffdb94"), "pending": Color("#92d6ff")}.get(state, Color("#71efb6"))
	cv.draw_circle(center, 9.5, Color("#0b1925"), true, -1.0, true)
	cv.draw_arc(center, 8.8, 0.0, TAU, 24, ink, 1.2, true)
	match state:
		"unassembled":
			cv.draw_arc(center + Vector2(0, -1), 3.0, PI, TAU, 12, ink, 1.4, true)
			cv.draw_rect(Rect2(center + Vector2(-4, -1), Vector2(8, 5)), ink)
		"pending":
			cv.draw_polyline(PackedVector2Array([center + Vector2(1, -5), center + Vector2(-3, 1), center + Vector2(3, 0), center + Vector2(-1, 5)]), ink, 1.6, true)
		_:
			cv.draw_polyline(PackedVector2Array([center + Vector2(-4, 0), center + Vector2(-1, 3), center + Vector2(4, -3)]), ink, 1.8, true)

static func draw_fog(cv: CanvasItem, board: Rect2, visible: Dictionary) -> void:
	if fog_mask == null or fog_cells != visible:
		var mask := Image.create_empty(Board.SIZE, Board.SIZE, false, Image.FORMAT_RGBA8)
		var shade := Color("#101b2d")
		for y in Board.SIZE:
			for x in Board.SIZE:
				mask.set_pixel(x, y, Color(shade, 0.0 if visible.has(Vector2i(x, y)) else 0.37))
		if fog_mask == null:
			fog_mask = ImageTexture.create_from_image(mask)
		else:
			fog_mask.update(mask)
		fog_cells = visible.duplicate()
	cv.draw_texture_rect(fog_mask, board, false)
