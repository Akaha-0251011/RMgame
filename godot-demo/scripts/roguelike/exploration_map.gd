extends RefCounted

const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const Type = preload("res://scripts/ui/typeface.gd")
const MINI := Rect2(1153, 44, 176, 155)
const LARGE := Rect2(394, 109, 652, 682)
const CLOSE := Rect2(935, 130, 86, 39)
const ACTIVE := Color("#cffbff")
const ALLY := Color("#53bdea")
const ENEMY := Color("#ed7c82")
const FRAME := Color("#5e8ca7")
const INK := Color("#deefff")

static func draw_minimap(canvas: CanvasItem, run, camera) -> void:
	_panel(canvas, MINI, Color("#101c29ee"))
	_draw_map(canvas, Rect2(MINI.position + Vector2(12, 27), MINI.size - Vector2(24, 35)), run, camera, false)
	_text(canvas, MINI.position + Vector2(12, 19), "小地图", 14, INK)
	_text(canvas, MINI.position + Vector2(143, 19), "M", 14, ALLY)

static func draw_large(canvas: CanvasItem, run, camera) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color("#060a10e0"))
	_panel(canvas, LARGE, Color("#101c29"))
	_text(canvas, LARGE.position + Vector2(24, 48), "第 %d 层" % run.floor_number, 22, INK)
	_draw_map(canvas, Rect2(LARGE.position + Vector2(23, 76), LARGE.size - Vector2(46, 137)), run, camera, true)
	var key := LARGE.position + Vector2(52, LARGE.size.y - 30)
	var labels := ["当前机体", "队友", "可见敌军", "已探索"]
	var colors := [ACTIVE, ALLY, ENEMY, Color("#37586a")]
	for index in labels.size():
		var at := key + Vector2(index * 145, 0)
		canvas.draw_circle(at, 4, colors[index], true, -1, true)
		_text(canvas, at + Vector2(13, 5), labels[index], 15, INK)

static func _draw_map(canvas: CanvasItem, rect: Rect2, run, camera, large: bool) -> void:
	var dimensions := Vector2(run.map_size())
	var edge := 1 if run.has_boundary() else 0
	var extent := dimensions + Vector2.ONE * edge * 2
	var cell := minf(rect.size.x / extent.x, rect.size.y / extent.y)
	var origin := rect.get_center() - extent * cell * 0.5 + Vector2.ONE * edge * cell
	for y in range(-edge, int(dimensions.y) + edge):
		for x in range(-edge, int(dimensions.x) + edge):
			var spot := Vector2i(x, y)
			if not run.has_map_cell(spot) and not run.has_boundary_cell(spot):
				continue
			var tile := Rect2(origin + Vector2(spot) * cell, Vector2.ONE * cell).grow(-0.6)
			canvas.draw_rect(tile, _tile_color(run, spot))
	if not run.fixture:
		var screen: Rect2 = camera.visible_cells(run)
		var screen_rect := Rect2(origin + screen.position * cell, screen.size * cell)
		screen_rect = screen_rect.intersection(rect.grow(-1.0))
		if screen_rect.has_area():
			canvas.draw_rect(screen_rect, Color("#8bbed6"), false, 2.0 if large else 1.8)
	for index in run.state.enemies.size():
		if run.enemy_visible(index):
			_mark(canvas, origin, run.state.enemies[index].cell, cell, ENEMY, false)
	for index in run.team.size():
		var ally: Dictionary = run.ally_state(index)
		if ally.hp > 0 and index != run.active_unit:
			_mark(canvas, origin, ally.cell, cell, ALLY, false)
	if run.state.hp > 0:
		_mark(canvas, origin, run.state.cell, cell, ACTIVE, true)

static func _tile_color(run, spot: Vector2i) -> Color:
	if run.has_boundary_cell(spot):
		return Color("#263544")
	if not run.is_explored(spot):
		return Color("#192330")
	var kind: int = run.tile_at(spot)
	var color := Color("#648a99") if run.is_visible(spot) else Color("#37586a")
	if kind == Layout.SUPPLY and not run.state.event_used:
		return Color("#83b887") if run.is_visible(spot) else Color("#547957")
	if kind == Layout.HIGH_TALL:
		color = color.lerp(Color("#a06235"), 0.73)
	elif kind == Layout.RAMP:
		color = color.lerp(Color("#a1a67d"), 0.52)
	elif not Layout.ordinary(kind):
		color = color.lerp(Color("#ad8860"), 0.36)
	return color

static func _mark(canvas: CanvasItem, origin: Vector2, spot: Vector2i, step: float, ink: Color, active: bool) -> void:
	var center := origin + (Vector2(spot) + Vector2.ONE * 0.5) * step
	var radius := step * (0.34 if active else 0.26)
	canvas.draw_circle(center, radius + 1.7, Color("#0b1824"), true, -1, true)
	if active:
		canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0)]), ink)
	else:
		canvas.draw_circle(center, radius, ink, true, -1, true)

static func _panel(canvas: CanvasItem, rect: Rect2, color: Color) -> void:
	canvas.draw_rect(rect, color)
	canvas.draw_rect(rect, FRAME, false, 1.0)
	canvas.draw_line(rect.position, rect.position + Vector2(36, 0), ALLY, 2.0)

static func _text(canvas: CanvasItem, at: Vector2, value: String, size: int, ink: Color) -> void:
	canvas.draw_string(Type.BODY, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)

