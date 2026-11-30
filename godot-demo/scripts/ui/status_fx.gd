extends RefCounted
## Status cues stay inside the unit cell. The board still owns visibility and layering.

const Units := preload("res://scripts/core/units.gd")
const HEAT := Color("#ffae64")
const WEAK := Color("#d9a6f6")
const EVADE := Color("#e6f8ff")
const DEFENSE := Color("#60d5f4")
const COOLING := Color("#9eddd8")
const PROTECTED := Color("#ffe6a0")
const REPAIR := Color("#9aefb2")
const BURST_TIME := 0.78
const ICON_ORBIT_PERIOD := 5.2
const HEAT_ICON := [Vector2(-9, 3), Vector2(-5, 3), Vector2(-2, -5),
	Vector2(2, 4), Vector2(5, -2), Vector2(9, -2)]
const WEAK_ICON := [Vector2(-4, -4), Vector2(0, 0), Vector2(4, -4),
	Vector2(4, 1), Vector2(0, 5), Vector2(-4, 1)]
enum Orbit { OVERHEAT, WEAKENED, EVADE, GUARD, DEFENSE, COOLING, REVIVE, REPAIR }

# color, particle count, angular speed, orbit half-width, orbit half-height, vertical offset
const ORBITS := {
	Orbit.OVERHEAT: [HEAT, 5, 4.8, 23.0, 9.0, -8.0],
	Orbit.WEAKENED: [WEAK, 4, -1.5, 21.0, 6.0, 10.0],
	Orbit.EVADE: [EVADE, 3, 6.8, 28.0, 9.0, 3.0],
	Orbit.GUARD: [PROTECTED, 4, 2.2, 26.0, 12.0, 0.0],
	Orbit.DEFENSE: [DEFENSE, 4, 2.4, 29.0, 7.0, 11.0],
	Orbit.COOLING: [COOLING, 4, -3.0, 24.0, 10.0, -4.0],
	Orbit.REVIVE: [PROTECTED, 7, 7.2, 26.0, 9.0, 0.0],
	Orbit.REPAIR: [REPAIR, 6, -5.4, 28.0, 10.0, 1.0],
}

static func active_orbits(unit: Dictionary, show_overheat: bool, recovery: Dictionary) -> Array[int]:
	var active: Array[int] = []
	if not recovery.is_empty():
		active.append(Orbit.REVIVE if recovery["kind"] == "revive" else Orbit.REPAIR)
	else:
		if show_overheat and unit["overheat"] > 0:
			active.append(Orbit.OVERHEAT)
		if unit["weak"]:
			active.append(Orbit.WEAKENED)
		if unit["evading"]:
			active.append(Orbit.EVADE)
	if Units.is_protected(unit):
		active.append(Orbit.GUARD)
	if unit["def_buff"] > 0:
		active.append(Orbit.DEFENSE)
	if unit["heat_buff"] > 0:
		active.append(Orbit.COOLING)
	if active.size() > 2:
		active.resize(2)
	return active

static func draw_orbits(cv: CanvasItem, center: Vector2, active: Array[int], clock: float,
		recovery: Dictionary, foreground: bool) -> void:
	for rank in active.size():
		var kind := active[rank]
		var style: Array = ORBITS[kind]
		var hue: Color = style[0]
		var count: int = style[1]
		var speed: float = style[2]
		var radius := Vector2(style[3], style[4])
		var height: float = style[5]
		var time := clock
		var opacity := 1.0 if rank == 0 else 0.69
		if kind in [Orbit.REVIVE, Orbit.REPAIR]:
			time = float(recovery["time"])
			var progress := clampf(time / BURST_TIME, 0.0, 1.0)
			opacity *= 1.0 - smoothstep(0.38, 1.0, progress)
			if kind == Orbit.REVIVE:
				height = lerpf(12.0, -15.0, progress)
			else:
				radius *= lerpf(1.0, 0.52, progress)
		var origin := center + Vector2(0, height)
		for index in count:
			var angle := fposmod(time * speed, TAU) + float(index) * TAU / count + rank * 0.54
			var plane := Vector2.from_angle(angle)
			if (plane.y >= 0.0) != foreground:
				continue
			var life := 0.72 + 0.28 * sin(time * 6.5 + index * 2.17)
			var alpha := opacity * life * (1.0 if foreground else 0.50)
			var head := origin + plane * radius
			var tail_span := 0.37 if kind == Orbit.EVADE else 0.18
			var tail := origin + Vector2.from_angle(angle - signf(speed) * tail_span) * radius
			cv.draw_line(tail, head, Color(hue, alpha * 0.60), 2.3, true)
			cv.draw_circle(head, 3.4, Color(hue, alpha * 0.19), true, -1.0, true)
			cv.draw_circle(head, 1.7, Color(hue.lerp(Color.WHITE, 0.30), alpha), true, -1.0, true)

static func draw_base(cv: CanvasItem, center: Vector2, unit: Dictionary, clock: float) -> void:
	if unit["def_buff"] > 0:
		var lift := sin(clock * TAU * 0.72)
		for side in [-1.0, 1.0]:
			var points := PackedVector2Array([
				center + Vector2(side * 15, 20),
				center + Vector2(side * 25, 15),
				center + Vector2(side * 28, 8),
			])
			cv.draw_polyline(points, Color("#0a2135"), 5.0, true)
			cv.draw_polyline(points, Color(DEFENSE, 0.84 + lift * 0.14), 2.8, true)
	if unit["heat_buff"] > 0:
		for step in 3:
			var y := -6.0 + step * 6.0 + fposmod(clock * 8.0, 6.0)
			for side in [-1.0, 1.0]:
				var tip := center + Vector2(side * 29, y)
				cv.draw_polyline(PackedVector2Array([tip + Vector2(-3, -2), tip + Vector2(0, 2),
					tip + Vector2(3, -2)]), COOLING, 2.0, true)

static func draw_status(cv: CanvasItem, center: Vector2, unit: Dictionary, clock: float,
		evade_draft: bool) -> void:
	if Units.is_protected(unit):
		for quadrant in 4:
			var angle := PI * 0.25 + quadrant * PI * 0.5
			cv.draw_arc(center, 27.0, angle - 0.19, angle + 0.19, 8, PROTECTED, 2.0, true)
	if unit["evading"] or evade_draft:
		var shift := fposmod(clock * 12.0, 4.0)
		var ink := Color(EVADE, 1.0 if unit["evading"] else 0.62)
		for side in [-1.0, 1.0]:
			for stripe in 2:
				var pos := center + Vector2(side * (23 + stripe * 4), shift - 4 - stripe * 4)
				cv.draw_line(pos, pos + Vector2(-5, 8), Color("#17263b"), 4.0, true)
				cv.draw_line(pos, pos + Vector2(-5, 8), ink, 2.0, true)

static func draw_orbit_icons(cv: CanvasItem, center: Vector2, unit: Dictionary, clock: float,
		show_overheat: bool, foreground: bool) -> void:
	var angle := fposmod(clock, ICON_ORBIT_PERIOD) * TAU / ICON_ORBIT_PERIOD
	if show_overheat and unit["overheat"] > 0:
		_draw_orbit_icon(cv, center, angle, HEAT_ICON, HEAT, foreground)
	if unit["weak"]:
		_draw_orbit_icon(cv, center, angle + PI, WEAK_ICON, WEAK, foreground)

static func _draw_orbit_icon(cv: CanvasItem, center: Vector2, angle: float,
		points: Array, color: Color, foreground: bool) -> void:
	var plane := Vector2.from_angle(angle)
	if (plane.y >= 0.0) != foreground:
		return
	var pos := center + Vector2(plane.x * 25.0, plane.y * 11.0 - 15.0)
	var depth := (plane.y + 1.0) * 0.5
	var scale := lerpf(0.64, 0.78, depth)
	var line := Transform2D(0.0, Vector2.ONE * scale, 0.0, pos) * PackedVector2Array(points)
	cv.draw_polyline(line, Color("#101624"), 4.0 * scale, true)
	cv.draw_polyline(line, Color(color, lerpf(0.76, 1.0, depth)), 2.3 * scale, true)

static func draw_recovery(cv: CanvasItem, center: Vector2, event: Dictionary) -> void:
	if event.is_empty():
		return
	var t := clampf(float(event["time"]) / BURST_TIME, 0.0, 1.0)
	var alpha := 1.0 - smoothstep(0.42, 1.0, t)
	if event["kind"] == "revive":
		var scan_y := lerpf(19.0, -20.0, smoothstep(0.0, 0.75, t))
		var left := center + Vector2(-24, scan_y)
		var right := center + Vector2(24, scan_y)
		cv.draw_line(left, right, Color(PROTECTED, alpha * 0.25), 7.0, true)
		cv.draw_line(left, right, Color(PROTECTED, alpha), 2.1, true)
		for side in [-1.0, 1.0]:
			cv.draw_line(center + Vector2(side * 25, 19), center + Vector2(side * 25, scan_y),
				Color(PROTECTED, alpha * 0.55), 2.4, true)
	else:
		for side in [-1.0, 1.0]:
			var marker := center + Vector2(side * lerpf(27.0, 18.0, t), lerpf(15.0, -10.0, t))
			cv.draw_line(marker + Vector2(-4, 0), marker + Vector2(4, 0), Color(REPAIR, alpha), 2.6, true)
			cv.draw_line(marker + Vector2(0, -4), marker + Vector2(0, 4), Color(REPAIR, alpha), 2.6, true)

