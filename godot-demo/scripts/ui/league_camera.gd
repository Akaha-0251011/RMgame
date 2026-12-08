extends RefCounted
## One lens for the viewport, board overlays, and headless input.

const Board := preload("res://scripts/core/board.gd")
const CLIP := Rect2(256, 116, 670, 636)
const VIEW := Rect2(268, 124, 646, 620)
const WIDE_CLIP := Rect2(116, 118, 948, 628)
const WIDE_VIEW := Rect2(128, 124, 924, 616)
const PREP_CLIP := Rect2(16, 80, 624, 624)
const PREP_VIEW := Rect2(24, 88, 608, 608)
const PRESETS := [Vector2(222.0, 38.0), Vector2(246.0, 29.0), Vector2(204.0, 64.0)]
const FOV := 27.0
const NEAR := 0.15
const DEFAULT_ZOOM := 1.42
const HIGHLAND_HEIGHT := 0.40
const NO_CELL := Vector2i(-1, -1)

var yaw_deg := 222.0
var pitch_deg := 38.0
var lesson_panel := false
var zoom := DEFAULT_ZOOM
var pan_offset := Vector2.ZERO
var _preset := 0
var _frame_key: Array = []
var _transform := Transform3D.IDENTITY
var _focal := 1.0


func rotate_by(yaw: float, pitch: float) -> void:
	yaw_deg = fposmod(yaw_deg + yaw, 360.0)
	pitch_deg = clampf(pitch_deg + pitch, 26.0, 72.0)


func pan_by(offset: Vector2) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var ground_offset := Vector2(offset.x, offset.y / sin(deg_to_rad(pitch_deg)))
	pan_offset = (pan_offset + ground_offset.rotated(-yaw)).limit_length(4.0)


func zoom_by(amount: float) -> void:
	zoom = clampf(zoom + amount, 1.0, 1.75)


func next_preset() -> void:
	_preset = (_preset + 1) % PRESETS.size()
	yaw_deg = PRESETS[_preset].x
	pitch_deg = PRESETS[_preset].y


func reset() -> void:
	_preset = 0
	yaw_deg = PRESETS[0].x
	pitch_deg = PRESETS[0].y
	zoom = DEFAULT_ZOOM
	pan_offset = Vector2.ZERO


func clip_rect(prep: bool) -> Rect2:
	return PREP_CLIP if prep else (CLIP if lesson_panel else WIDE_CLIP)


func view_rect(prep: bool) -> Rect2:
	return PREP_VIEW if prep else (VIEW if lesson_panel else WIDE_VIEW)


static func height_at(cell: Vector2i) -> float:
	return HIGHLAND_HEIGHT if Board.terrain(cell) == "highland" else 0.0


static func surface(cell: Vector2i, lift := 0.0) -> Vector3:
	return Vector3(cell.x, height_at(cell) + lift, cell.y)


static func moving_height(cell: Vector2) -> float:
	# BattleMotion already eases the position between the two cells of a step.
	var lower := Vector2i(cell.floor())
	var t := cell - Vector2(lower)
	var a := lerpf(height_at(lower), height_at(lower + Vector2i.RIGHT), t.x)
	var b := lerpf(height_at(lower + Vector2i.DOWN), height_at(lower + Vector2i.ONE), t.x)
	return lerpf(a, b, t.y)


func camera_transform(area: Rect2i, prep: bool) -> Transform3D:
	_prepare(area, prep)
	return _transform


func _prepare(area: Rect2i, prep: bool) -> void:
	var angles: Vector2 = PRESETS[0] if prep else Vector2(yaw_deg, pitch_deg)
	var magnification := DEFAULT_ZOOM if prep else zoom
	var pan := Vector2.ZERO if prep else pan_offset
	var key := [area, prep, lesson_panel, angles, magnification, pan]
	if key == _frame_key:
		return
	_frame_key = key
	var clip := clip_rect(prep)
	_focal = clip.size.y * 0.5 / tan(deg_to_rad(FOV) * 0.5)
	var yaw := deg_to_rad(angles.x)
	var pitch := deg_to_rad(angles.y)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var basis := Basis.looking_at(-back)
	var center := Vector2(area.position) + (Vector2(area.size) - Vector2.ONE) * 0.5
	var focus := Vector3(center.x, 0.10, center.y)
	if area == Rect2i(0, 0, Board.SIZE, Board.SIZE):
		focus = Vector3(2.65, 0.10, 2.65)
	var gutter := view_rect(prep).size * 0.5 - Vector2(18, 18)
	# Fit all eight corners of the diorama bounds, including the perimeter and footing.
	var extent := Vector2(area.size) * 0.5 + Vector2.ONE * 0.65
	var distance := 0.0
	for x in [-extent.x, extent.x]:
		for y in [-0.38, 0.54]:
			for z in [-extent.y, extent.y]:
				var corner := Vector3(center.x + x, y, center.y + z)
				var p := basis.transposed() * (corner - focus)
				distance = maxf(distance, p.z + maxf(absf(p.x) * _focal / gutter.x, absf(p.y) * _focal / gutter.y))
	focus += Vector3(pan.x, 0, pan.y)
	_transform = Transform3D(basis, focus + back * distance * DEFAULT_ZOOM / magnification)


func project(point: Vector3, area: Rect2i, prep: bool) -> Vector2:
	_prepare(area, prep)
	var local := _transform.basis.transposed() * (point - _transform.origin)
	return clip_rect(prep).get_center() + Vector2(local.x, -local.y) * (_focal / -local.z)


func cell_polygon(cell: Vector2i, area: Rect2i, prep: bool, margin := 0.04) -> PackedVector2Array:
	var points := PackedVector2Array()
	var r := 0.5 - margin
	var center := surface(cell)
	for corner: Vector2 in [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)]:
		points.append(project(center + Vector3(corner.x, 0, corner.y), area, prep))
	return points


func cell_at(point: Vector2, area: Rect2i, prep: bool) -> Vector2i:
	if not view_rect(prep).has_point(point):
		return NO_CELL
	_prepare(area, prep)
	return _pick(point, area, prep)


func _pick(point: Vector2, area: Rect2i, prep: bool) -> Vector2i:
	var pixel := (point - clip_rect(prep).get_center()) / _focal
	var ray := _transform.basis * Vector3(pixel.x, -pixel.y, -1.0)
	if ray.y >= -0.00001:
		return NO_CELL
	var high := _plane_cell(ray, HIGHLAND_HEIGHT)
	if area.has_point(high) and height_at(high) == HIGHLAND_HEIGHT:
		return high
	var ground := _plane_cell(ray, 0.0)
	return ground if area.has_point(ground) else NO_CELL


func _plane_cell(ray: Vector3, height: float) -> Vector2i:
	var hit := _transform.origin + ray * ((height - _transform.origin.y) / ray.y)
	return Vector2i(floori(hit.x + 0.5), floori(hit.z + 0.5))


func route_cells(from: Vector2, to: Vector2, area: Rect2i, prep: bool) -> Array[Vector2i]:
	_prepare(area, prep)
	var cells: Array[Vector2i] = []
	var view := view_rect(prep)
	var last := _pick(from, area, prep) if view.has_point(from) else NO_CELL
	# Sample below pixel spacing so fast pointer events still walk every visible deck.
	var steps := maxi(1, ceili(from.distance_to(to) * 2.0))
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / steps)
		var cell := _pick(point, area, prep) if view.has_point(point) else NO_CELL
		if cell == last:
			continue
		if cell != NO_CELL:
			cells.append(cell)
		last = cell
	return cells
