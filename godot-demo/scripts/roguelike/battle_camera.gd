extends RefCounted

const VIEW := Rect2(96.0, 34.0, 1248.0, 832.0)
const CLIP := Rect2(77.0, 18.0, 1271.0, 856.0)
const DEFAULT_ZOOM := 1.5
const MIN_ZOOM := 1.0
const MAX_ZOOM := 1.75
const PRESETS := [Vector2(24, 40), Vector2(36, 30), Vector2(0, 64)]
const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const HIGHLAND_HEIGHT := 0.40
const TALL_HEIGHT := 0.80
const RAMP_CENTER_HEIGHT := 0.20

var zoom := DEFAULT_ZOOM
var yaw_deg := 24.0
var pitch_deg := 40.0
var pan_offset := Vector2.ZERO
var camera_3d: Camera3D
var focus := Vector3.ZERO
var _run
var _active := -1
var _preset := 0
var _tile_heights: Dictionary = {}
var _ramp_directions: Dictionary = {}


func rotate_by(yaw: float, pitch: float) -> void:
	yaw_deg = fposmod(yaw_deg + yaw, 360.0)
	pitch_deg = clampf(pitch_deg + pitch, 26.0, 72.0)


func pan_by(offset: Vector2) -> void:
	pan_offset = (pan_offset + offset.rotated(-deg_to_rad(yaw_deg))).limit_length(12.0)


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


func follow(run) -> void:
	if _run != run or _active != run.active_unit:
		pan_offset = Vector2.ZERO
	_run = run
	_active = run.active_unit
	_tile_heights.clear()
	_ramp_directions.clear()
	for cell: Vector2i in run.layout.tiles:
		if not run.is_explored(cell):
			continue
		match run.tile_at(cell):
			Layout.HIGH_TALL: _tile_heights[cell] = TALL_HEIGHT
			Layout.HIGH: _tile_heights[cell] = HIGHLAND_HEIGHT
			Layout.RAMP:
				_tile_heights[cell] = RAMP_CENTER_HEIGHT
				_ramp_directions[cell] = run.layout.get("orientations", {}).get(cell, Vector2i.UP)
	var dimensions := Vector2(run.map_size())
	var center := (dimensions - Vector2.ONE) * 0.5
	if not run.fixture:
		var active: Vector2 = Vector2(run.state.cell)
		center = active.clamp(Vector2(2.5, 2.0), dimensions - Vector2(3.5, 3.0))
	center += pan_offset
	focus = Vector3(center.x, 0, center.y)
	var yaw := deg_to_rad(yaw_deg)
	var pitch := deg_to_rad(pitch_deg)
	var ray := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var pitch_scale := 1.0 + maxf(0.0, (pitch_deg - 42.0) / 30.0) * 0.24
	# Give the near edge of the raised plinth room at high viewing angles.
	focus += Vector3(sin(yaw), 0.0, cos(yaw)) * (pitch_scale - 1.0) * 4.0
	var distance := (22.0 * pitch_scale) / zoom
	if run.fixture:
		distance = 22.0 * pitch_scale * DEFAULT_ZOOM / zoom
	_place_camera(ray, distance)
	if run.fixture and pan_offset == Vector2.ZERO:
		# Keep the fixed tutorial board accessible at its default framing.
		for attempt in 8:
			var fits := true
			for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(dimensions.x - 0.5, -0.5),
					dimensions - Vector2(0.5, 0.5), Vector2(-0.5, dimensions.y - 0.5)]:
				if not VIEW.grow(-14).has_point(project(Vector3(corner.x, 0, corner.y))):
					fits = false
					break
			if fits:
				break
			distance *= 1.10
			_place_camera(ray, distance)


func _place_camera(ray: Vector3, distance: float) -> void:
	camera_3d.position = focus + ray * distance
	camera_3d.look_at(focus)


func height_at(cell: Vector2i) -> float:
	return _tile_heights.get(cell, 0.0)


func project(point: Vector3) -> Vector2:
	return camera_3d.unproject_position(point) + CLIP.position


func cell_screen_center(cell: Vector2i, lift := 0.0) -> Vector2:
	return project(Vector3(cell.x, height_at(cell) + lift, cell.y))


func cell_polygon(cell: Vector2i, margin := 0.04) -> PackedVector2Array:
	var points := PackedVector2Array()
	var edge := 0.5 - margin
	var grade := Vector2(_ramp_directions.get(cell, Vector2i.ZERO)) * HIGHLAND_HEIGHT
	for offset: Vector2 in [Vector2(-edge, -edge), Vector2(edge, -edge), Vector2(edge, edge), Vector2(-edge, edge)]:
		points.append(project(Vector3(cell.x + offset.x, height_at(cell) + offset.dot(grade) + 0.004, cell.y + offset.y)))
	return points


func cell_rect(cell: Vector2i) -> Rect2:
	var center := cell_screen_center(cell)
	var extent := Vector2.ZERO
	for point in cell_polygon(cell, 0.0):
		extent = extent.max((point - center).abs())
	return Rect2(center - extent, extent * 2.0)


func _ground_point(point: Vector2, height: float) -> Vector3:
	var local := point - CLIP.position
	var ray := camera_3d.project_ray_normal(local)
	var start := camera_3d.project_ray_origin(local)
	if ray.y >= -0.001:
		return start + ray * camera_3d.far
	return start + ray * ((height - start.y) / ray.y)


func cell_at(point: Vector2) -> Vector2i:
	if not VIEW.has_point(point):
		return Vector2i(-1, -1)
	for height: float in [TALL_HEIGHT, HIGHLAND_HEIGHT, RAMP_CENTER_HEIGHT]:
		var raised := _ground_point(point, height)
		var elevated_cell := Vector2i(floori(raised.x + 0.5), floori(raised.z + 0.5))
		if height == RAMP_CENTER_HEIGHT:
			# Test the projected sloped surface, including corners outside its midpoint plane.
			if _ramp_directions.has(elevated_cell) and Geometry2D.is_point_in_polygon(point, cell_polygon(elevated_cell, 0.0)):
				return elevated_cell
			for ramp: Vector2i in _ramp_directions:
				if Geometry2D.is_point_in_polygon(point, cell_polygon(ramp, 0.0)):
					return ramp
		elif height_at(elevated_cell) == height:
			return elevated_cell
	var ground := _ground_point(point, 0.0)
	return Vector2i(floori(ground.x + 0.5), floori(ground.z + 0.5))


func visible_cells(run) -> Rect2:
	var dimensions := Vector2(run.map_size())
	var footprint := PackedVector2Array()
	for sample: Vector2 in [VIEW.position, Vector2(VIEW.end.x, VIEW.position.y), VIEW.end,
			Vector2(VIEW.position.x, VIEW.end.y)]:
		var hit := _ground_point(sample, 0.0)
		footprint.append(Vector2(hit.x + 0.5, hit.z + 0.5))
	var board := PackedVector2Array([Vector2.ZERO, Vector2(dimensions.x, 0), dimensions, Vector2(0, dimensions.y)])
	var intersections := Geometry2D.intersect_polygons(footprint, board)
	if intersections.is_empty():
		return Rect2()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for cell: Vector2 in intersections[0]:
		low = low.min(cell)
		high = high.max(cell)
	return Rect2(low, high - low)

