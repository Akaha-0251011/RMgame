extends RefCounted
# 连续控制校准带跟踪发射机构的振动信号。

const ATTEMPT_TIME := 12.0
const SUCCESS_HOLD := 0.68
const FAILURE_HOLD := 0.65

const PRACTICE := {"width": 0.32, "speed": 1.35, "gain": 0.24, "loss": 0.19}
const LEVELS := {
	"rookie": {"width": 0.34, "speed": 1.60, "gain": 0.26, "loss": 0.15},
	"standard": {"width": 0.24, "speed": 2.10, "gain": 0.24, "loss": 0.19},
	"veteran": {"width": 0.20, "speed": 2.30, "gain": 0.22, "loss": 0.21},
}

static func begin(unit: Dictionary, in_match: bool, demo: bool = false, level: String = "standard") -> Dictionary:
	var profile: Dictionary = LEVELS.get(level, LEVELS["standard"]) if in_match else PRACTICE
	var state := {
		"unit": unit, "match": in_match, "demo": demo, "started": demo,
		"elapsed": 0.0, "progress": 0.34, "velocity": 0.0,
		"width": profile["width"], "speed": profile["speed"],
		"gain": profile["gain"], "loss": profile["loss"],
		"offset": randf() * TAU if in_match else 0.7,
	}
	state["target"] = _signal_at(state, 0.0)
	state["center"] = clampf(state["target"], state["width"] * 0.5, 1.0 - state["width"] * 0.5)
	return state

static func tracking(state: Dictionary) -> bool:
	return absf(float(state["center"]) - float(state["target"])) <= float(state["width"]) * 0.5

static func advance(state: Dictionary, delta: float, held: bool) -> String:
	if not state["started"]:
		return ""
	var remaining := minf(delta, ATTEMPT_TIME - float(state["elapsed"]))
	while remaining > 0.0:
		var step := minf(remaining, 1.0 / 60.0)
		remaining -= step
		state["elapsed"] += step
		var target := _signal_at(state, state["elapsed"])
		state["target"] = target
		var velocity := move_toward(float(state["velocity"]), 0.98 if held else -0.82, step * 3.6)
		var margin := float(state["width"]) * 0.5
		var center := target if state["demo"] else float(state["center"]) + velocity * step
		state["center"] = clampf(center, margin, 1.0 - margin)
		state["velocity"] = 0.0 if center != state["center"] else velocity
		var rate: float = state["gain"] if tracking(state) else -float(state["loss"])
		state["progress"] = clampf(float(state["progress"]) + rate * step, 0.0, 1.0)
		if state["progress"] >= 1.0:
			return "success"
		if state["progress"] <= 0.0:
			return "failed"
	return "failed" if float(state["elapsed"]) >= ATTEMPT_TIME - 0.0001 else ""

static func _signal_at(state: Dictionary, elapsed: float) -> float:
	var in_match: bool = state["match"]
	var t := elapsed * float(state["speed"])
	var offset: float = state["offset"]
	return 0.5 + (0.40 if in_match else 0.33) * (
		0.76 * sin(t + offset) + 0.24 * sin(t * 2.12 + offset * 0.62)
	)
