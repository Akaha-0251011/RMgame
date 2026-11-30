extends AudioStreamPlayer

enum Cue { SILENCE, MENU, PREPARATION, BATTLE, RESULT }

const TRACKS := {
	Cue.MENU: preload("res://assets/music/menu.ogg"),
	Cue.PREPARATION: preload("res://assets/music/preparation.ogg"),
	Cue.BATTLE: preload("res://assets/music/battle.ogg"),
	Cue.RESULT: preload("res://assets/music/result.ogg"),
}
const PLAYBACK_DB := -8.0

var _cue := Cue.SILENCE
var _fade: Tween

func _ready() -> void:
	bus = &"Music"

func update_phase(phase: String, lesson: String, effects_playing: bool) -> void:
	var next := cue_for_phase(phase, lesson, effects_playing)
	if next == _cue:
		return
	_cue = next
	if _fade != null:
		_fade.kill()
	stop()
	stream = null
	var track: AudioStreamOggVorbis = TRACKS.get(_cue)
	if track == null:
		return
	track.loop = _cue != Cue.RESULT
	stream = track
	volume_db = -36.0
	play()
	_fade = create_tween()
	_fade.tween_property(self, "volume_db", PLAYBACK_DB, 0.25)

static func cue_for_phase(phase: String, lesson: String, effects_playing: bool) -> Cue:
	if not lesson.is_empty() and lesson != "final_battle":
		return Cue.SILENCE
	match phase:
		"menu", "difficulty", "settings":
			return Cue.MENU
		"spec", "deploy", "sentry_setup":
			return Cue.PREPARATION
		"buy", "move", "terrain", "enemy", "interact", "resolve":
			return Cue.BATTLE
		"over", "lesson_done":
			return Cue.BATTLE if effects_playing else Cue.RESULT
	return Cue.SILENCE
