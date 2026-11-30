extends RefCounted
## Presentation of the resolved projectile queue. No effect rolls or applies damage.

const FLIGHT := 0.29
const IMPACT := 0.24
const WRECK := 0.65
const DAMAGE_TIME := 0.48
const DAMAGE_LANES := 3
const FLIPBOOK := preload("res://assets/vfx/pellet_flipbook.png")
const FLIPBOOK_ROWS := 5
const MUZZLE_ROW := 2
const IMPACT_ROW := 3
const WRECK_ROW := 4

static func hold(trace: Dictionary) -> float:
	if trace.get("destroyed", false):
		return WRECK
	if trace.get("damage", 0) > 0:
		return DAMAGE_TIME
	return IMPACT if trace.get("hit", false) else 0.0

static func unit_poses(tracers: Array) -> Dictionary:
	var poses := {}
	for trace: Dictionary in tracers:
		var t: float = trace["t"]
		if t >= 0.0 and t < 0.15 / FLIGHT and not trace.get("impact_only", false):
			var shooter := _pose(poses, trace["unit_id"])
			var kick := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.13, 0.15 / FLIGHT, t))
			var distance := 7.0 if trace["ammo_kind"] == "big" else 4.2
			shooter["recoil"] = -Vector2(trace["to"] - trace["from"]).normalized() * kick * distance
		if not trace.get("hit", false):
			continue
		var target := _pose(poses, trace["target_id"])
		if t < 1.0:
			if not target.has("hp"):
				target["hp"] = trace["hp_before"]
			continue
		var age := (t - 1.0) * FLIGHT
		var strength := 1.0 - smoothstep(0.0, 0.13, age)
		target["flash"] = strength
		target["flinch"] = Vector2(trace["to"] - trace["from"]).normalized() * (3.2 * strength)
		if trace.get("destroyed", false):
			target["wreck"] = clampf(age / WRECK, 0.0, 1.0)
	return poses

static func _pose(poses: Dictionary, id: String) -> Dictionary:
	if not poses.has(id):
		poses[id] = {}
	return poses[id]

static func drive(cv: CanvasItem, center: Vector2, heading: float, elapsed: float, strength: float) -> void:
	if strength <= 0.04:
		return
	var axis := Vector2.from_angle(heading)
	for side: float in [-1.0, 1.0]:
		var origin := center - axis * 12.0 + axis.orthogonal() * side * 8.0 + Vector2(0, 5)
		for i in 3:
			var age := fposmod(elapsed * 4.6 + i / 3.0, 1.0)
			var point := origin - axis * age * 14.0 + axis.orthogonal() * side * age * 3.5
			var alpha := strength * sin(age * PI) * (1.0 - age) * 0.34
			cv.draw_circle(point, 1.6 + age * 3.7, Color("#c7d9e3", alpha), true, -1.0, true)

static func pellet(cv: CanvasItem, board: Transform2D, trace: Dictionary, from: Vector2, to: Vector2, muzzle: Vector2) -> void:
	var t: float = trace["t"]
	if t < 0.0:
		return
	var large: bool = trace["ammo_kind"] == "big"
	var axis := from.direction_to(to)
	var heading := axis.angle()
	var hit: bool = trace.get("hit", false)
	var contact := to - axis * (9.0 if hit else 0.0)
	if t < 1.0:
		if trace.get("impact_only", false):
			return
		var head := muzzle.lerp(contact, t)
		var trail := clampf(muzzle.distance_to(head) / 0.79, 12.0 if large else 5.0, 57.0 if large else 29.0)
		var roll := fposmod(t * 1.16 + (0.31 if large else 0.0), 1.0)
		_sprite(cv, board, head, heading, Vector2(trail, 27.0 if large else 12.0), Vector2(0.79, 0.5), 1 if large else 0, roll)
		if t < 0.31:
			var flash_size := Vector2(43, 29) if large else Vector2(34, 24)
			var tint := Color.WHITE if large else Color("#d1ff9a")
			_sprite(cv, board, muzzle, heading, flash_size, Vector2(0.36, 0.5), MUZZLE_ROW, t / 0.31, tint)
	elif hit:
		var age := (t - 1.0) * FLIGHT
		if age < IMPACT:
			var spread := Vector2(66, 61) if large else Vector2(52, 48)
			var tilt := sin(float(trace["hp_before"]) * 0.89) * 0.21
			_sprite(cv, board, contact, heading + tilt, spread, Vector2(0.5, 0.5), IMPACT_ROW, age / IMPACT)
		if trace.get("destroyed", false):
			_sprite(cv, board, to + Vector2(0, -6), 0.0, Vector2(82, 78), Vector2(0.5, 0.5), WRECK_ROW, clampf(age / WRECK, 0.0, 1.0))

static func damage_number(cv: CanvasItem, center: Vector2, trace: Dictionary, clear_side: float) -> void:
	var damage: int = trace.get("damage", 0)
	var age := (float(trace["t"]) - 1.0) * FLIGHT
	if damage <= 0 or age < 0.0 or age >= DAMAGE_TIME:
		return
	var phase := age / DAMAGE_TIME
	var lane: int = trace["damage_lane"]
	var offset: float = [0.0, -40.0, 39.0][lane]
	if clear_side != 0.0:
		offset = float([39.0, -38.0, 55.0][lane]) * clear_side
	var emphasis: bool = trace["ammo_kind"] == "big" or trace.get("destroyed", false)
	var font := preload("res://assets/ui/fonts/readout.tres")
	var size := roundi((22.0 if emphasis else 17.0) + 4.0 * (1.0 - smoothstep(0.0, 0.19, phase)))
	var alpha := 1.0 - smoothstep(0.42, 1.0, phase)
	var label := "−%d" % damage
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var stagger := 5.0 if lane == 1 else 0.0
	if lane == 2 and clear_side != 0.0:
		stagger = 13.0
	var baseline := maxf(139.0, center.y - 25.0 - 43.0 * phase + stagger)
	var point := Vector2(center.x + offset * (0.98 + phase * 0.16) - width * 0.5, baseline)
	var ink := Color("#ffc371") if emphasis else Color("#fff1dd")
	cv.draw_string_outline(font, point, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, 5, Color("#19131a", alpha * 0.96))
	cv.draw_string(font, point, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, Color(ink, alpha))

static func _sprite(cv: CanvasItem, board: Transform2D, point: Vector2, heading: float, size: Vector2, anchor: Vector2, row: int, phase: float, ink := Color.WHITE) -> void:
	var edge := FLIPBOOK.get_height() / float(FLIPBOOK_ROWS)
	var columns := FLIPBOOK.get_width() / edge
	var column := mini(floori(phase * columns), int(columns) - 1)
	var frame := Rect2(Vector2(column, row) * edge, Vector2.ONE * edge)
	cv.draw_set_transform_matrix(board * Transform2D(heading, point))
	cv.draw_texture_rect_region(FLIPBOOK, Rect2(-size * anchor, size), frame, ink)
	cv.draw_set_transform_matrix(board)

