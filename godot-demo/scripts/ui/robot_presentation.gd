extends Node2D
## One robot's visuals. The board may compose it into its canvas to order roofs and effects.

const LeagueCamera := preload("res://scripts/ui/league_camera.gd")
const RobotTextures := preload("res://scripts/ui/robot_textures.gd")
const Units := preload("res://scripts/core/units.gd")
const BattleEffects := preload("res://scripts/ui/battle_effects.gd")
const StatusFx := preload("res://scripts/ui/status_fx.gd")
const ButtonArt := preload("res://scripts/ui/button_art.gd")
const Typeface := preload("res://scripts/ui/typeface.gd")

const C_BG := Color("#0a1120")
const C_ALLY := Color("#3e8dff")
const C_ENEMY := Color("#fa4d59")
const C_DIM := Color("#8fa3c8")
const C_TEXT := Color("#e7eefc")
const C_GOLD := Color("#fbbf24")
const C_OK := Color("#34d399")
const C_ACTION := Color("#84c5ff")
const C_HEAT := Color("#ff9a65")

# Atlas quadrants in right, down, left, up order.
const BATTLE_FRAMES := [1, 0, 3, 2]
const SENTRY_BATTLE_FRAMES := [3, 0, 1, 2]
# Muzzle coordinates inside each trimmed 2D atlas frame, in atlas order.
const MUZZLE_UV := {
	"infantry": [Vector2(0.45, 0.60), Vector2(0.82, 0.40), Vector2(0.50, 0.12), Vector2(0.14, 0.43)],
	"infantry-tunnel": [Vector2(0.49, 0.39), Vector2(0.90, 0.13), Vector2(0.51, 0.04), Vector2(0.11, 0.13)],
	"infantry-dogleg": [Vector2(0.49, 0.46), Vector2(0.93, 0.27), Vector2(0.51, 0.24), Vector2(0.04, 0.27)],
	"sentry": [Vector2(0.50, 0.40), Vector2(0.19, 0.30), Vector2(0.54, 0.06), Vector2(0.77, 0.32)],
	"sentry-tunnel": [Vector2(0.54, 0.49), Vector2(0.07, 0.32), Vector2(0.50, 0.05), Vector2(0.92, 0.32)],
	"heavy": [Vector2(0.48, 0.62), Vector2(0.85, 0.28), Vector2(0.52, 0.09), Vector2(0.13, 0.36)],
}

@export_enum("infantry", "sentry", "heavy") var preview_type := "infantry"
@export_enum("ally", "enemy") var preview_side := "ally"
@export var animate_preview := true

var board_composited := false
var _preview_unit: Dictionary
var _preview_time := 0.0

func _ready() -> void:
	if board_composited:
		set_process(false)
		return
	_preview_unit = Units.make("preview", preview_side, preview_type, "A1", 80)

func _process(delta: float) -> void:
	RobotTextures.poll()
	_preview_time += delta
	queue_redraw()

func _draw() -> void:
	if board_composited or _preview_unit.is_empty():
		return
	var demo_time := _preview_time if animate_preview else 0.0
	var heading := -PI * 0.5 + demo_time * 1.1
	var pace := 0.5 - 0.5 * cos(demo_time * 2.0)
	var phase := fposmod(demo_time, 12.0)
	_preview_unit["heat"] = roundi(float(_preview_unit["heat_max"]) * 0.7) if phase >= 4.0 else 0
	_preview_unit["def_buff"] = 1 if phase >= 4.0 and phase < 7.0 else 0
	_preview_unit["overheat"] = 1 if phase >= 7.0 and phase < 10.0 else 0
	var hp: int = 0 if phase >= 10.0 else _preview_unit["max_hp"]
	var reaction := {"wreck": minf(1.0, (phase - 10.0) * 1.8)} if hp == 0 else {}
	var pose := {"cell": Vector2(_preview_unit["cell"]), "heading": heading, "drive": pace, "bank": sin(demo_time * 2.0) * pace * 0.12}
	var options := {"cover": 0.0, "motion_elapsed": demo_time, "selected": false,
		"clock": demo_time, "show_overheat": true, "burst": {}, "assembly_flash": {},
		"show_numbers": true, "waiting_move": false, "evade_draft": false, "wreck_label": ""}
	var center := get_viewport_rect().get_center() if get_parent() == get_tree().root else Vector2.ZERO
	draw_board(self, Transform2D.IDENTITY, center, _preview_unit, hp, pose, reaction, options)

static func on_board(s: Dictionary, index: int) -> bool:
	var unit: Dictionary = s["units"][index]
	if unit.is_empty() or not s["board_area"].has_point(unit["cell"]):
		return false
	if unit["side"] == "enemy" and (s["prep_route_edit"] or (s["fog"] and not s["visible"].has(unit["cell"]))):
		return false
	if s["prep_route_edit"] and s["phase"] == "deploy" and not s["deployment"].has(index):
		return false
	var drag: Dictionary = s["board_drag"]
	return drag.get("kind") != "deploy" or drag["unit"] != index


static func board_pose(s: Dictionary, index: int) -> Dictionary:
	var unit: Dictionary = s["units"][index]
	var hp := int(s["piece_fx"].get(unit["id"], {}).get("hp", unit["hp"] if unit["alive"] else 0))
	var pose: Dictionary = s["motion"].pose(unit)
	var order: Dictionary = s["drafts"].get(index, {})
	if hp > 0 and s["phase"] in ["interact", "resolve"] and order.has("cell") and order["cell"] != unit["cell"]:
		pose["heading"] = Vector2(order["cell"] - unit["cell"]).angle()
	var cell := Vector2(unit["cell"]) if hp <= 0 else Vector2(pose["cell"])
	pose["world"] = Vector3(cell.x, LeagueCamera.moving_height(cell), cell.y)
	pose["hp"] = hp
	return pose


static func battle_frame(type: String, heading: float) -> int:
	var cardinal := posmod(roundi(heading / (PI * 0.5)), 4)
	return (SENTRY_BATTLE_FRAMES if type == "sentry" else BATTLE_FRAMES)[cardinal]


static func side_frame(type: String, faces_right: bool) -> int:
	return (SENTRY_BATTLE_FRAMES if type == "sentry" else BATTLE_FRAMES)[0 if faces_right else 2]


func draw_board(cv: CanvasItem, board_transform: Transform2D, center: Vector2, u: Dictionary,
		hp: int, pose: Dictionary, reaction: Dictionary, options: Dictionary) -> Vector2:
	var heading: float = pose["heading"]
	var mode_3d: bool = options.get("mode_3d", false)
	var head: Vector2 = options.get("head", center)
	if hp <= 0:
		return _draw_wreck(cv, board_transform, center, u, heading, reaction.get("wreck", 1.0), options)

	var recoil: Vector2 = reaction.get("recoil", Vector2.ZERO)
	var flinch: Vector2 = reaction.get("flinch", Vector2.ZERO)
	var flash_strength: float = reaction.get("flash", 0.0)
	var cover: float = options["cover"]
	var ally: bool = u["side"] == "ally"
	var col := C_ALLY if ally else C_ENEMY
	var rim := Color("#a4ddff") if ally else Color("#ffb0a9")
	if not mode_3d:
		cv.draw_circle(center + Vector2(0, 2), 23.0, Color("#0a1321", 0.84), true, -1.0, true)
		cv.draw_circle(center, 21.0, Color("#31516b") if ally else Color("#603d47"), true, -1.0, true)
		cv.draw_arc(center, 21.0, 0.0, TAU, 40, rim, 1.8, true)
		BattleEffects.drive(cv, center, heading, options["motion_elapsed"], pose["drive"] * (1.0 - cover))
		if options["selected"]:
			cv.draw_arc(center, 26, 0, TAU, 28, C_GOLD, 2.5)
	var clock: float = options["clock"]
	var show_status: bool = Vector2(u["cell"]).is_equal_approx(pose["cell"])
	var show_overheat: bool = options["show_overheat"]
	var burst: Dictionary = options["burst"]
	if burst.get("cell") != u["cell"]:
		burst = {}
	var orbits: Array[int] = []
	if show_status:
		if not mode_3d:
			StatusFx.draw_base(cv, center, u, clock)
		orbits = StatusFx.active_orbits(u, show_overheat, burst)
		StatusFx.draw_orbits(cv, center, orbits, clock, burst, false)
		StatusFx.draw_orbit_icons(cv, center, u, clock, show_overheat, false)
	var muzzle: Vector2 = options.get("muzzle", center)
	if u.has("glyph"):
		_draw_glyph(cv, center, u["glyph"], Color.WHITE)
	elif not mode_3d:
		var forward := Vector2.from_angle(heading)
		var flank := forward.orthogonal()
		cv.draw_colored_polygon(PackedVector2Array([
			center + forward * 23.5, center + forward * 18.0 + flank * 3.0,
			center + forward * 18.0 - flank * 3.0,
		]), rim)
		var tint := Color.WHITE.lerp(Color(1.30, 1.13, 0.92), flash_strength)
		muzzle = draw_body(cv, board_transform, center + recoil + flinch, u, heading, false, pose["drive"], pose["bank"], cover, tint)
	if show_status:
		StatusFx.draw_orbits(cv, center, orbits, clock, burst, true)
		StatusFx.draw_orbit_icons(cv, center, u, clock, show_overheat, true)
	if u["type"] == "heavy":
		var badge_center := head + Vector2(25, -7) if mode_3d else center + Vector2(20, 13)
		var flash: Dictionary = options["assembly_flash"]
		var assembly := assembly_state(u)
		if flash.get("id") == u["id"]:
			var progress: float = flash["time"] / 0.48
			var flash_color := C_ACTION if assembly == "pending" else C_OK
			cv.draw_arc(badge_center, lerpf(10.0, 23.0, progress), 0.0, TAU, 24, Color(flash_color, 1.0 - progress), 2.0, true)
		_draw_assembly_badge(cv, badge_center, assembly)
	var ratio: float = float(hp) / float(u["max_hp"])
	var bar := Rect2(head + Vector2(-20, -10), Vector2(40, 4)) if mode_3d else Rect2(center + Vector2(-22, 24), Vector2(44, 4))
	if mode_3d:
		cv.draw_rect(bar.grow(1.0), Color("#101824"))
	cv.draw_rect(bar, Color("#000000", 0.55), true)
	cv.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, 4)), col, true)
	var heat_ratio: float = float(u["heat"]) / float(u["heat_max"])
	var heat_bar := Rect2(bar.position + Vector2(0, 6), Vector2(bar.size.x, 3))
	cv.draw_rect(heat_bar, Color("#000000", 0.55), true)
	cv.draw_rect(Rect2(heat_bar.position, Vector2(heat_bar.size.x * heat_ratio, 3)), C_ENEMY if u["overheat"] > 0 else C_HEAT, true)
	if options["show_numbers"]:
		var numbers_at := head + Vector2(0, -15 if mode_3d else -23)
		ButtonArt.draw_resource_value(cv, numbers_at + Vector2(-30, 0), "hp", str(hp), Color.WHITE)
		ButtonArt.draw_resource_value(cv, numbers_at + Vector2(5, 0), "ammo", str(u["ammo"]), C_TEXT)
	if options["waiting_move"]:
		var pulse := 0.5 + 0.5 * sin(float(options["clock"]) * TAU * 1.4)
		var lift := (32.0 if options["show_numbers"] else 15.0) if mode_3d else 30.0
		var tip := head + Vector2(0, -lift - pulse * 4)
		var points := PackedVector2Array([tip + Vector2(-8, -7), tip, tip + Vector2(8, -7)])
		cv.draw_polyline(points, C_BG, 6.0, true)
		cv.draw_polyline(points, C_GOLD, 3.0, true)
	if show_status:
		var evade_draft: bool = options["evade_draft"]
		StatusFx.draw_status(cv, center, u, clock, evade_draft)
		StatusFx.draw_recovery(cv, center, burst)

	return muzzle

func _draw_wreck(cv: CanvasItem, board_transform: Transform2D, center: Vector2, unit: Dictionary,
		heading: float, wreck: float, options: Dictionary) -> Vector2:
	var muzzle := center
	if not options.get("mode_3d", false):
		cv.draw_circle(center, 21.0, Color("#313944"), true, -1.0, true)
		cv.draw_arc(center, 21.0, 0.0, TAU, 32, Color("#828a95"), 1.4, true)
		if unit.has("glyph"):
			_draw_glyph(cv, center, unit["glyph"], Color("#bac0ca"))
		else:
			var shake := sin(wreck * TAU * 2.5) * (1.0 - wreck) * 0.22
			var settle := sin(PI * smoothstep(0.0, 0.50, wreck))
			var fall_offset := Vector2(0, settle * 5.0)
			muzzle = draw_body(cv, board_transform, center + fall_offset, unit, heading,
				wreck >= 0.18, 0.0, shake, options["cover"], Color("#ffbd83"))
	var label: String = options["wreck_label"]
	if not label.is_empty():
		var width := Typeface.BODY.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		cv.draw_string(Typeface.BODY, center + Vector2(-width * 0.5, -25), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(C_DIM, 0.9))
	return muzzle

func _draw_glyph(cv: CanvasItem, center: Vector2, glyph: String, ink: Color) -> void:
	cv.draw_string(Typeface.BODY, center + Vector2(-8, 6), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)

func _draw_top(cv: CanvasItem, type: String, fallen := false) -> void:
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

func draw_body(cv: CanvasItem, transform: Transform2D, center: Vector2, unit: Dictionary, heading: float, fallen := false, drive := 0.0, bank := 0.0, cover := 0.0, tint := Color.WHITE) -> Vector2:
	var type: String = unit["type"]
	var key := RobotTextures.art_key(type, unit.get("spec", ""))
	var frame := battle_frame(type, heading)
	var view := ("battle_gray_%s" if fallen else "battle_%s") % frame
	var art := RobotTextures.get_art(key, view)
	var alpha := RobotTextures.opacity(key, view)
	if art == null or alpha <= 0.001:
		cv.draw_set_transform_matrix(transform * Transform2D(heading - PI * 0.5, center))
		_draw_top(cv, type, fallen)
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
	var nozzle: Vector2 = MUZZLE_UV[key][frame]
	return body * ((nozzle - Vector2.ONE * 0.5) * size)

static func assembly_state(unit: Dictionary) -> String:
	return unit.get("assembly", "unassembled" if unit["no_fire"] else "active")

func _draw_assembly_badge(cv: CanvasItem, center: Vector2, state: String) -> void:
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

