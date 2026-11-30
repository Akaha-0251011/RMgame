extends RefCounted
## Navigation presentation, independent of the match and tutorial state machines.

const SCREEN_TIME := 0.32
const PHASE_TIME := 0.23
const MAX_LOAD_TIME := 4.0
const BLUE := Color("#64c7ff")
const RED := Color("#ff667d")

var screen := ""
var step := ""
var screen_time := SCREEN_TIME
var phase_time := PHASE_TIME
var load_time := 0.0
var waiting := false
var released := false
var label := ""

func update(delta: float, next: String, next_step: String, loading_label: String) -> void:
	if next != screen:
		screen = next
		screen_time = 0.0
		phase_time = PHASE_TIME
		load_time = 0.0
		released = false
		waiting = false
	elif next_step != step:
		phase_time = 0.0
	step = next_step
	label = loading_label
	if not loading_label.is_empty() and not released:
		waiting = true
		load_time += delta
		if load_time < MAX_LOAD_TIME:
			return
		released = true
	if waiting:
		waiting = false
		screen_time = 0.0
	screen_time = minf(screen_time + delta, SCREEN_TIME)
	phase_time = minf(phase_time + delta, PHASE_TIME)

func draw(cv: CanvasItem, bounds: Rect2) -> void:
	cv.draw_set_transform(Vector2.ZERO)
	if waiting:
		_draw_loading(cv, bounds)
	elif screen_time < SCREEN_TIME:
		var progress := smoothstep(0.0, SCREEN_TIME, screen_time)
		var opacity := pow(1.0 - progress, 1.3)
		cv.draw_rect(bounds, Color("#090f1c", opacity * 0.90))
		_draw_edges(cv, bounds, progress, opacity)
	elif phase_time < PHASE_TIME:
		# The stage name is already in the HUD. A short highlight signals the change.
		var progress := smoothstep(0.0, PHASE_TIME, phase_time)
		var pulse := sin(progress * PI)
		_draw_edges(cv, bounds, progress, pulse * 0.7)
		var point := Vector2(bounds.get_center().x, bounds.position.y + 46.0)
		var reach := lerpf(30.0, 82.0, progress)
		cv.draw_line(point + Vector2(-reach, 0), point - Vector2(24, 0), Color(BLUE, pulse), 1.5, true)
		cv.draw_line(point + Vector2(24, 0), point + Vector2(reach, 0), Color(RED, pulse), 1.5, true)

func _draw_edges(cv: CanvasItem, bounds: Rect2, progress: float, alpha: float) -> void:
	var center := bounds.get_center().x
	var edge := bounds.position.y + 4.0
	var run := (0.08 + progress * 0.41) * bounds.size.x
	cv.draw_line(Vector2(center - run, edge), Vector2(center, edge), Color(BLUE, alpha), 2, true)
	cv.draw_line(Vector2(center, edge), Vector2(center + run, edge), Color(RED, alpha), 2, true)

func _draw_loading(cv: CanvasItem, bounds: Rect2) -> void:
	cv.draw_rect(bounds, Color("#090f1c"))
	_draw_edges(cv, bounds, 1.0, 0.68)
	var center := bounds.get_center()
	var ring := center + Vector2(0, -32)
	var turn := load_time * TAU * 0.9
	cv.draw_arc(ring, 25, 0, TAU, 48, Color("#2b3f56"), 2, true)
	cv.draw_arc(ring, 25, turn, turn + PI * 0.72, 26, BLUE, 2.8, true)
	cv.draw_arc(ring, 25, turn + PI, turn + PI * 1.67, 26, RED, 2.8, true)
	var font := preload("res://assets/ui/fonts/display.tres")
	cv.draw_string(font, center + Vector2(-150, 30), label, HORIZONTAL_ALIGNMENT_CENTER, 300, 20, Color("#dceaff"))
	var track := Rect2(center + Vector2(-94, 54), Vector2(188, 3))
	cv.draw_rect(track, Color("#21334b"))
	var offset := (0.5 - 0.5 * cos(load_time * TAU * 0.8)) * 137.0
	cv.draw_rect(Rect2(track.position + Vector2(offset, 0), Vector2(51, 3)), BLUE)
