extends RefCounted

const VIEW := Rect2(96.0, 34.0, 1248.0, 832.0)
const CLIP := Rect2(77.0, 18.0, 1271.0, 856.0)
const DEFAULT_ZOOM := 1.5
const MIN_ZOOM := 1.0
const MAX_ZOOM := 1.75

var zoom := DEFAULT_ZOOM
var origin := VIEW.position
var step := Vector2.ONE
var padding := Vector2.ZERO

func follow(run) -> void:
	var dimensions := Vector2(run.map_size())
	padding = Vector2.ONE if run.has_boundary() else Vector2.ZERO
	var scale_factor := 1.0 if run.fixture else zoom
	var extent := VIEW.size * scale_factor
	step = extent / (dimensions + padding * 2.0)
	var center := (Vector2(run.state.cell) + padding + Vector2(0.5, 0.5)) * step
	origin = (VIEW.get_center() - center).clamp(VIEW.end - extent, VIEW.position)

func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(origin + (Vector2(cell) + padding) * step, step)

func cell_at(point: Vector2) -> Vector2i:
	if not VIEW.has_point(point):
		return Vector2i(-1, -1)
	return Vector2i(((point - origin) / step - padding).floor())

func visible_cells(run) -> Rect2:
	var top_left := (VIEW.position - origin) / step - padding
	var end := (VIEW.end - origin) / step - padding
	var bounds := Rect2(Vector2.ZERO, Vector2(run.map_size()))
	return bounds.intersection(Rect2(top_left, end - top_left))

