extends Node

enum Cue { MOVE, FIRE, EVADE, HIT, DESTROYED, RESULT, BUTTON }

const SOUNDS := {
	Cue.MOVE: [preload("res://assets/sfx/move.wav"), -13.0, 1],
	Cue.FIRE: [preload("res://assets/sfx/fire.wav"), -11.0, 3],
	Cue.EVADE: [preload("res://assets/sfx/evade.wav"), -10.0, 1],
	Cue.HIT: [preload("res://assets/sfx/hit.wav"), -10.0, 3],
	Cue.DESTROYED: [preload("res://assets/sfx/destroyed.wav"), -7.0, 2],
	Cue.RESULT: [preload("res://assets/sfx/result.wav"), -9.0, 1],
	Cue.BUTTON: [preload("res://assets/sfx/button.wav"), -14.0, 1],
}

var _players := {}

func _ready() -> void:
	for cue in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		var sound: Array = SOUNDS[cue]
		player.stream = sound[0]
		player.volume_db = sound[1]
		player.max_polyphony = sound[2]
		add_child(player)
		_players[cue] = player

func play(cue: Cue) -> void:
	_players[cue].play()

func stop_all() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stop()
