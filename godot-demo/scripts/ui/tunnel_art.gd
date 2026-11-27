extends RefCounted
## Low road portal interpreted from RMUC 2026 Fig. 4-34 (section A).
## The floor is baked. The roof is drawn over moving units in board space.

const MODEL_ROOF := "res://assets/arena/arena_3d_roof.png"
static var model_roof: Texture2D
static var checked_model_roof := false

static func draw_floor(cv: CanvasItem, cell: Rect2) -> void:
	var center := cell.get_center()
	var road := Rect2(center - Vector2(30, 18), Vector2(60, 36))
	cv.draw_rect(road, Color("#182531"))
	cv.draw_rect(road.grow(-2), Color("#364754"))
	for side: float in [-1.0, 1.0]:
		var y := center.y + 15.0 * side
		cv.draw_line(Vector2(road.position.x + 2, y), Vector2(road.end.x - 2, y), Color("#adbac0"), 1.3, true)
		var mouth := center + Vector2(side * 24.0, 0)
		_chevron(cv, mouth, -side, Color("#e0e4df"), 1.4)
		cv.draw_line(mouth + Vector2(side * 5, -11), mouth + Vector2(side * 5, -5), Color("#cfccb8"), 1.2, true)
		cv.draw_line(mouth + Vector2(side * 5, 5), mouth + Vector2(side * 5, 11), Color("#cfccb8"), 1.2, true)

static func draw_platform_joint(cv: CanvasItem, cell: Rect2, direction: Vector2i) -> void:
	var center := cell.get_center()
	var shoulder := center + Vector2(direction) * 15
	var platform := center + Vector2(direction) * (cell.size.y * 0.5 + 11.0)
	var profile := PackedVector2Array([shoulder + Vector2(-18, 0), shoulder + Vector2(18, 0),
		platform + Vector2(24, 0), platform + Vector2(-24, 0)])
	var support := PackedVector2Array()
	for point in profile:
		support.append(point + Vector2(2, 2))
	cv.draw_colored_polygon(support, Color("#243744"))
	cv.draw_colored_polygon(profile, Color("#62788b"))
	for side: float in [-1.0, 1.0]:
		cv.draw_line(shoulder + Vector2(17 * side, 0), platform + Vector2(23 * side, 0), Color("#a0b4bf"), 1.5, true)
	var crossbar := center + Vector2(direction) * 25.0
	cv.draw_line(crossbar + Vector2(-13, 0), crossbar + Vector2(13, 0), Color("#394e61"), 2, true)
	cv.draw_line(crossbar + Vector2(-9, 1), crossbar + Vector2(9, 1), Color("#819ba8"), 1, true)

static func draw_roof(cv: CanvasItem, cell: Rect2, illumination: float) -> void:
	if not checked_model_roof:
		checked_model_roof = true
		if ResourceLoader.exists(MODEL_ROOF, "Texture2D"):
			model_roof = load(MODEL_ROOF)
	if model_roof != null:
		cv.draw_texture_rect(model_roof, cell, false, Color("#26344a").lerp(Color.WHITE, illumination))
		return
	var center := cell.get_center()
	var cover := Rect2(center - Vector2(18, 18), Vector2(36, 36))
	cv.draw_rect(Rect2(cover.position + Vector2(-3, 2), cover.size + Vector2(6, -4)), Color("#09121c", 0.64))
	var roof := _bevel(cover, 5)
	cv.draw_colored_polygon(roof, _shade(Color("#43515c"), illumination))
	var plate := _bevel(cover.grow(-3), 4)
	cv.draw_colored_polygon(plate, _shade(Color("#8b9aa0"), illumination))
	plate.append(plate[0])
	cv.draw_polyline(plate, _shade(Color("#bbc7c9"), illumination), 1.1, true)
	for side: float in [-1.0, 1.0]:
		var x := center.x + side * 17.0
		cv.draw_line(Vector2(x, cover.position.y + 5), Vector2(x, cover.end.y - 5), _shade(Color("#cad2ce"), illumination), 1.5, true)
		for y in [cover.position.y + 6, cover.end.y - 7]:
			cv.draw_rect(Rect2(Vector2(x - 2.5, y), Vector2(5, 3)), _shade(Color("#54636c"), illumination))
	cv.draw_line(center + Vector2(-12, 0), center + Vector2(12, 0), _shade(Color("#67777d"), illumination), 1.0, true)
	var paint := _shade(Color("#f1f1e8"), illumination)
	_chevron(cv, center + Vector2(3, -5), 1.0, paint, 1.8)
	_chevron(cv, center + Vector2(-3, 5), -1.0, paint, 1.8)

static func _shade(color: Color, illumination: float) -> Color:
	return color.lerp(Color("#142131"), 1.0 - illumination)

static func _chevron(cv: CanvasItem, center: Vector2, direction: float, color: Color, width: float) -> void:
	cv.draw_polyline(PackedVector2Array([center + Vector2(-3 * direction, -2.5), center + Vector2(1.4 * direction, 0),
		center + Vector2(-3 * direction, 2.5)]), color, width, true)

static func _bevel(rect: Rect2, inset: float) -> PackedVector2Array:
	var p := rect.position
	var q := rect.end
	return PackedVector2Array([Vector2(p.x + inset, p.y), Vector2(q.x - inset, p.y), Vector2(q.x, p.y + inset),
		Vector2(q.x, q.y - inset), Vector2(q.x - inset, q.y), Vector2(p.x + inset, q.y),
		Vector2(p.x, q.y - inset), Vector2(p.x, p.y + inset)])
