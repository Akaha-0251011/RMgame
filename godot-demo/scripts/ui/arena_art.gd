extends RefCounted
## 机器人参考图和赛场地块的绘制。格位与通行规则来自 Board。

const Board := preload("res://scripts/core/board.gd")
const RobotTextures := preload("res://scripts/ui/robot_textures.gd")
const TYPE_GLYPH := {"infantry": "步", "sentry": "哨", "heavy": "重"}
static var fog_mask: ImageTexture
static var fog_cells := {}

static func draw_portrait(cv: CanvasItem, panel: Rect2, type: String, spec := "") -> void:
	_draw_plate(cv, panel, type, RobotTextures.art_key(type, spec))

static func draw_squad_portrait(cv: CanvasItem, panel: Rect2, unit: Dictionary, alive: bool) -> void:
	var type: String = unit["type"]
	var key := RobotTextures.art_key(type, unit.get("spec", ""))
	var art := RobotTextures.get_art(key, "portrait")
	if art == null:
		cv.draw_string(preload("res://assets/ui/fonts/body.tres"), panel.position + Vector2(22, 34), TYPE_GLYPH[type], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#86a7bf"))
		return
	var opacity := RobotTextures.opacity(key, "portrait") * (1.0 if alive else 0.36)
	cv.draw_texture_rect(art, _fit_art(panel, art), false, Color(Color.WHITE, opacity))

static func _fit_art(panel: Rect2, art: Texture2D) -> Rect2:
	var size := art.get_size()
	var fit := size * minf(panel.size.x / size.x, panel.size.y / size.y)
	return Rect2(panel.get_center() - fit * 0.5, fit)

static func _draw_plate(cv: CanvasItem, panel: Rect2, type: String, key: String) -> void:
	var center := panel.get_center()
	for y in range(0, int(panel.size.y), 20):
		cv.draw_line(panel.position + Vector2(0, y), panel.position + Vector2(panel.size.x, y), Color("#739cc2", 0.10))
	cv.draw_arc(center, minf(panel.size.x, panel.size.y) * 0.42, 0.0, TAU, 48, Color("#6eb6ed", 0.27), 1.0, true)
	var art := RobotTextures.get_art(key, "portrait")
	if art == null:
		var label: String = TYPE_GLYPH[type]
		var font := preload("res://assets/ui/fonts/display.tres")
		cv.draw_string(font, center + Vector2(-17, 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("#6e9ebb"))
		return
	var bounds := _fit_art(panel, art)
	var alpha := RobotTextures.opacity(key, "portrait")
	cv.draw_texture_rect(art, Rect2(bounds.position + Vector2(0, 3), bounds.size), false, Color("#050c18", 0.75 * alpha))
	cv.draw_texture_rect(art, bounds, false, Color(Color.WHITE, alpha))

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
