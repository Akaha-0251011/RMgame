extends RefCounted
## Full-screen, side-aware match presentation. Gameplay supplies the final outcome.

const BLUE_BACKGROUND := preload("res://assets/ui/match_result/blue_background.png")
const RED_BACKGROUND := preload("res://assets/ui/match_result/red_background.png")
const BLUE_CREST := preload("res://assets/ui/match_result/blue_victory_crest.png")
const RED_CREST := preload("res://assets/ui/match_result/red_victory_crest.png")
const DRAW_CREST := preload("res://assets/ui/match_result/draw_crest.png")

const DURATION := 1.08
const ACTIONS_AT := 0.86
const CENTER_X := 590.0
const BLUE := Color("#56c9ff")
const RED := Color("#ff6376")
const NEUTRAL := Color("#a5b7cb")
const TEXT := Color("#f1f6ff")
const MUTED := Color("#b1c0d3")

static func title_for(winner: String) -> String:
	match winner:
		"ally": return "蓝方胜利"
		"enemy": return "红方胜利"
		_: return "平局"

static func accent_for(winner: String) -> Color:
	match winner:
		"ally": return BLUE
		"enemy": return RED
		_: return NEUTRAL

static func reason_for(winner: String, message: String) -> String:
	var reason := message.trim_suffix("，胜利").trim_suffix("，失败").trim_suffix("，平局")
	reason = reason.replace("我方", "蓝方").replace("敌方", "红方")
	if winner == "enemy":
		reason = reason.replace("落后", "领先")
	if reason.ends_with("：平局"):
		return reason.trim_suffix("：平局") + "，双方计分相同"
	return reason

static func draw(cv: CanvasItem, s: Dictionary) -> void:
	var time: float = s["result_elapsed"]
	var winner: String = s["winner"]
	var tint := accent_for(winner)
	var heading := smoothstep(0.28, 0.62, time)
	var readout := smoothstep(0.55, 0.85, time)
	_draw_art(cv, cv.get_viewport_rect(), winner, time)
	_center_text(cv, Vector2(CENTER_X, 415 + (1.0 - heading) * 17.0), title_for(winner), 61,
		Color(tint.lerp(TEXT, 0.78), heading))
	var reason: String = reason_for(winner, s["over_msg"])
	_center_text(cv, Vector2(CENTER_X, 474), reason, 19, Color(MUTED, readout))
	_draw_scores(cv, s, readout)

static func _draw_art(cv: CanvasItem, bounds: Rect2, winner: String, time: float) -> void:
	var background := RED_BACKGROUND if winner == "enemy" else BLUE_BACKGROUND
	var fade := smoothstep(0.0, 0.30, time)
	var zoom := lerpf(1.06, 1.0, smoothstep(0.0, DURATION, time))
	var base_size := background.get_size()
	var cover := maxf(bounds.size.x / base_size.x, bounds.size.y / base_size.y)
	var bg_size := base_size * cover * zoom
	var modulation := Color(0.75, 0.78, 0.83) if winner != "draw" else Color(0.64, 0.61, 0.48)
	cv.draw_texture_rect(background, Rect2(bounds.get_center() - bg_size * 0.5, bg_size),
		false, Color(modulation, fade))
	var crest := DRAW_CREST
	match winner:
		"ally": crest = BLUE_CREST
		"enemy": crest = RED_CREST
	var show := smoothstep(0.12, 0.55, time)
	var settle := smoothstep(0.48, 0.79, time)
	var crest_scale := lerpf(0.72, 1.035, show) - settle * 0.035
	var source := crest.get_size()
	var width := 188.0 if winner == "draw" else 530.0
	var height := 174.0 if winner == "draw" else 258.0
	var fit := minf(width / source.x, height / source.y)
	var size := source * fit * crest_scale
	var center := Vector2(CENTER_X, 246.0 + (1.0 - show) * 45.0)
	var pulse := sin(PI * smoothstep(0.18, 0.66, time)) * 0.19
	var echo_size := size * (1.0 + show * 0.12)
	cv.draw_texture_rect(crest, Rect2(center - echo_size * 0.5, echo_size), false, Color(Color.WHITE, pulse))
	cv.draw_texture_rect(crest, Rect2(center - size * 0.5, size), false, Color(Color.WHITE, show))

static func _draw_scores(cv: CanvasItem, s: Dictionary, alpha: float) -> void:
	cv.draw_line(Vector2(257, 516), Vector2(923, 516), Color(MUTED, alpha * 0.37), 1.0, true)
	var damage: Dictionary = s["damage_dealt"]
	_center_text(cv, Vector2(392, 551), "蓝方  %d" % s["ctl_ally"], 27, Color(BLUE, alpha))
	_center_text(cv, Vector2(590, 551), "控制度", 17, Color(MUTED, alpha))
	_center_text(cv, Vector2(788, 551), "红方  %d" % s["ctl_enemy"], 27, Color(RED, alpha))
	_center_text(cv, Vector2(392, 591), "伤害 %d" % damage["ally"], 17, Color(MUTED, alpha))
	_center_text(cv, Vector2(590, 591), "第 %d 回合" % s["round_no"], 17, Color(MUTED, alpha))
	_center_text(cv, Vector2(788, 591), "伤害 %d" % damage["enemy"], 17, Color(MUTED, alpha))

static func _center_text(cv: CanvasItem, center: Vector2, text: String, size: int, color: Color) -> void:
	var font := preload("res://scripts/ui/typeface.gd").for_size(size)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := (font.get_ascent(size) - font.get_descent(size)) * 0.5
	cv.draw_string(font, center + Vector2(-width * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
