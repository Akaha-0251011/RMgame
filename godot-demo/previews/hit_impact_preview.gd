extends Node2D

const View := preload("res://scripts/ui/view.gd")
const HIT_IMPACT := preload("res://assets/vfx/hit_impact.tscn")
const TARGET := Vector2(590, 404)

var impact: Node2D

func _ready() -> void:
	play_impact()

func play_impact() -> void:
	if is_instance_valid(impact):
		impact.queue_free()
	impact = HIT_IMPACT.instantiate()
	impact.position = TARGET
	add_child(impact)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var cell := View.BATTLE_CELL
	draw_rect(get_viewport_rect(), View.C_BG)
	draw_rect(Rect2(382, 163, 416, 419), View.C_PANEL)
	draw_rect(Rect2(382, 163, 416, 419), View.C_LINE, false)
	draw_line(Vector2(382, 163), Vector2(798, 163), View.C_ALLY, 2)
	draw_string(font, Vector2(416, 206), "命中特效", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, View.C_TEXT)
	draw_string(font, Vector2(416, 237), "3V3 棋盘预览 · 单格 76 px", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, View.C_DIM)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var offset := Vector2(x, y) * cell - Vector2.ONE * cell / 2.0
			var rect := Rect2(TARGET + offset, Vector2.ONE * cell)
			draw_rect(rect.grow(-1), View.C_CELL)
			draw_rect(rect.grow(-1), View.C_LINE, false)
	draw_circle(TARGET, 19, View.C_BG, true, -1, true)
	draw_circle(TARGET, 17, Color(View.C_ENEMY, 0.45), true, -1, true)
	draw_arc(TARGET, 19, 0, TAU, 32, View.C_ENEMY, 2.0, true)
	draw_string(font, TARGET + Vector2(-8, 6), "步", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, View.C_TEXT)
