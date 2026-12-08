extends RefCounted
## Imported button skins. Draw sizes follow the existing hit rectangles.

const Typeface := preload("res://scripts/ui/typeface.gd")

enum Scene { NAVIGATION, PREPARATION, BATTLE, RESULT }

const NAVIGATION := preload("res://assets/ui/buttons/navigation.png")
const PREPARATION := preload("res://assets/ui/buttons/preparation.png")
const SOCKET := preload("res://assets/ui/buttons/command.png")
const RESULT := preload("res://assets/ui/buttons/result.png")
const ICONS := {
	"attack": preload("res://assets/ui/buttons/icons/crosshair.svg"),
	"shield": preload("res://assets/ui/buttons/icons/shield.svg"),
	"check": preload("res://assets/ui/buttons/icons/check.svg"),
	"undo": preload("res://assets/ui/buttons/icons/undo-2.svg"),
	"log": preload("res://assets/ui/buttons/icons/list.svg"),
	"auto": preload("res://assets/ui/buttons/icons/play.svg"),
	"left": preload("res://assets/ui/buttons/icons/chevron-left.svg"),
	"right": preload("res://assets/ui/buttons/icons/chevron-right.svg"),
	"assemble": preload("res://assets/ui/buttons/icons/box.svg"),
	"ammo": preload("res://assets/ui/resources/ammo.svg"),
	"hp": preload("res://assets/ui/resources/hp.svg"),
	"heat": preload("res://assets/ui/resources/heat.svg"),
	"power": preload("res://assets/ui/resources/power.svg"),
	"gold": preload("res://assets/ui/resources/gold.svg"),
	"large_ammo": preload("res://assets/ui/resources/large-ammo.svg"),
}

static func scene_for(s: Dictionary) -> Scene:
	match s["phase"]:
		"menu", "tutorial_menu", "difficulty", "settings": return Scene.NAVIGATION
		"spec", "deploy", "sentry_setup": return Scene.PREPARATION
		"over":
			if not s["log_open"]:
				return Scene.RESULT
	return Scene.BATTLE

static func draw_plate(cv: CanvasItem, rect: Rect2, context: Scene, accent: Color,
		enabled: bool, hovered: bool, primary: bool) -> void:
	var texture: Texture2D
	match context:
		Scene.NAVIGATION: texture = NAVIGATION
		Scene.RESULT: texture = RESULT
		_: texture = PREPARATION
	_draw_sliced(cv, texture, rect, _surface_color(accent, enabled, hovered, primary))

static func draw_socket(cv: CanvasItem, rect: Rect2, accent: Color, enabled: bool, hovered: bool, active: bool) -> void:
	cv.draw_texture_rect(SOCKET, rect, false, _surface_color(accent, enabled, hovered, active))

static func draw_icon(cv: CanvasItem, center: Vector2, icon: String, color: Color, extent := 21.0) -> bool:
	var texture: Texture2D = ICONS.get(icon)
	if texture == null:
		return false
	var size := Vector2.ONE * extent
	cv.draw_texture_rect(texture, Rect2(center - size * 0.5, size), false, color)
	return true

static func _surface_color(accent: Color, enabled: bool, hovered: bool, primary: bool) -> Color:
	if not enabled:
		return Color(0.49, 0.52, 0.56, 0.7)
	if hovered:
		return Color.WHITE.lerp(accent, 0.28 if primary else 0.14)
	if primary:
		return Color.WHITE.lerp(accent, 0.45)
	return Color(0.73, 0.78, 0.84)

static func _draw_sliced(cv: CanvasItem, texture: Texture2D, dest: Rect2, tint: Color) -> void:
	var size := texture.get_size()
	var source_cap := minf(size.x * 0.25, size.y * 0.78)
	var cap := minf(dest.size.x * 0.25, dest.size.y * source_cap / size.y)
	var x := dest.position.x
	var y := dest.position.y
	var height := dest.size.y
	cv.draw_texture_rect_region(texture, Rect2(x, y, cap, height),
		Rect2(0.0, 0.0, source_cap, size.y), tint)
	cv.draw_texture_rect_region(texture, Rect2(x + cap, y, dest.size.x - 2.0 * cap, height),
		Rect2(source_cap, 0.0, size.x - 2.0 * source_cap, size.y), tint)
	cv.draw_texture_rect_region(texture, Rect2(dest.end.x - cap, y, cap, height),
		Rect2(size.x - source_cap, 0.0, source_cap, size.y), tint)

static func draw_resource_value(cv: CanvasItem, pos: Vector2, icon: String, value: String, color: Color, size := 10) -> void:
	var extent := float(size) + 2.0
	draw_icon(cv, pos + Vector2(extent * 0.5, -float(size) * 0.38), icon, color, extent)
	cv.draw_string(Typeface.READOUT, pos + Vector2(extent + 1.0, 0), value,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, size + 2, color)

