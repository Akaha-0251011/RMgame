extends RefCounted
## Playback of committed steps. A path never determines the game state.

const STEP_TIME := 0.23
const Units := preload("res://scripts/core/units.gd")

var tracks := {}
var attack_headings := {}
var elapsed := 0.0
var duration := 0.0

func clear() -> void:
	tracks.clear()
	attack_headings.clear()
	elapsed = 0.0
	duration = 0.0

func start(paths: Dictionary, units: Array, fog: bool, before: Dictionary, after: Dictionary) -> void:
	elapsed = 0.0
	duration = 0.0
	for track: Dictionary in tracks.values():
		track["moving"] = false
	for unit: Dictionary in units:
		var id: String = unit["id"]
		var path: Array = paths.get(id, [])
		if path.size() < 2 or unit["cell"] != path.back() or not unit["alive"]:
			continue
		if fog and unit["side"] == "enemy" and path.any(func(cell: Vector2i) -> bool:
			return not before.has(cell) or not after.has(cell)):
			tracks.erase(id)
			continue
		var heading := Vector2(Units.initial_facing(unit["side"])).angle()
		var previous: Dictionary = tracks.get(id, {})
		if not previous.is_empty() and previous["path"].back() == path.front():
			heading = previous["end_heading"]
		var attack: Dictionary = attack_headings.get(id, {})
		if attack.get("cell") == path.front():
			heading = attack["angle"]
		attack_headings.erase(id)
		var end_heading := Vector2(path[-1] - path[-2]).angle()
		tracks[id] = {"path": path, "heading": heading, "end_heading": end_heading, "moving": true}
		duration = maxf(duration, (path.size() - 1) * STEP_TIME)

func is_playing() -> bool:
	return elapsed < duration

func remember_attack_heading(unit: Dictionary, target: Vector2i) -> void:
	var cell: Vector2i = unit["cell"]
	if target != cell:
		attack_headings[unit["id"]] = {"cell": cell, "angle": Vector2(target - cell).angle()}

func pose(unit: Dictionary) -> Dictionary:
	var pose_cell := Vector2(unit["cell"])
	var heading := Vector2(Units.facing(unit)).angle()
	var drive := 0.0
	var bank := 0.0
	var track: Dictionary = tracks.get(unit["id"], {})
	if not track.is_empty() and track["path"].back() == unit["cell"]:
		heading = track["end_heading"]
		var path: Array = track["path"]
		var progress := elapsed / STEP_TIME
		if track["moving"] and progress < path.size() - 1:
			var index := floori(progress)
			var t := progress - index
			var start_cell := Vector2(path[index])
			var end_cell := Vector2(path[index + 1])
			var start_heading: float = track["heading"] if index == 0 else Vector2(path[index] - path[index - 1]).angle()
			var travel_heading := (end_cell - start_cell).angle()
			var step := end_cell - start_cell
			var entering_fast := index > 0 and step == start_cell - Vector2(path[index - 1])
			var leaving_fast := index < path.size() - 2 and step == Vector2(path[index + 2]) - end_cell
			var start_speed := 1.0 if entering_fast else (0.0 if index == 0 else 0.32)
			var end_speed := 1.0 if leaving_fast else (0.0 if index == path.size() - 2 else 0.32)
			var blend := t * t * (3.0 - 2.0 * t) + t * (1.0 - t) * ((1.0 - t) * start_speed - t * end_speed)
			heading = lerp_angle(start_heading, travel_heading, smoothstep(0.0, 0.64, t))
			pose_cell = start_cell.lerp(end_cell, blend)
			var envelope := smoothstep(0.0, 0.42, progress) * smoothstep(0.0, 0.47, path.size() - 1 - progress)
			drive = envelope * (0.71 + 0.29 * sin(PI * t))
			bank = clampf(angle_difference(start_heading, travel_heading) * 0.075, -0.13, 0.13) * sin(PI * t)
	var attack: Dictionary = attack_headings.get(unit["id"], {})
	if attack.get("cell") == unit["cell"]:
		heading = attack["angle"]
	return {"cell": pose_cell, "heading": heading, "drive": drive, "bank": bank}

