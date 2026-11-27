extends RefCounted

const Combat := preload("res://scripts/core/combat.gd")
const Vision := preload("res://scripts/core/vision.gd")
const Units := preload("res://scripts/core/units.gd")

static func valid_target(shooter: Dictionary, target: Dictionary) -> bool:
	return not target.is_empty() and target["side"] != shooter["side"] and target["alive"] and not Units.is_protected(target) and Vision.in_range(shooter, target["cell"])

static func can_evade(unit: Dictionary, settings: Dictionary) -> bool:
	return unit.get("alive", false) and unit["declared"] != "assemble" and unit["power"] >= settings["evadeCost"]

# 验证整批指令，再统一扣除弹药与功率。
static func commit(units: Array, orders: Dictionary, settings: Dictionary) -> bool:
	for index in orders:
		var unit: Dictionary = units[index]
		var order: Dictionary = orders[index]
		if not unit["alive"] or unit["side"] != "ally" or unit["type"] == "sentry" or unit["declared"] != "none":
			return false
		var attack := order.has("count")
		var evade: bool = order.get("evade", false)
		if not attack and not evade:
			return false
		if evade and not can_evade(unit, settings):
			return false
		if attack:
			if order.has("cell"):
				if not Vision.in_range(unit, order["cell"]):
					return false
			elif not order.has("target") or not valid_target(unit, units[order["target"]]):
				return false
			if order["count"] < 1 or order["count"] > Combat.shot_capacity(unit, settings):
				return false
	for index in orders:
		var unit: Dictionary = units[index]
		var order: Dictionary = orders[index]
		if order.has("count"):
			unit["target_cell"] = order["cell"] if order.has("cell") else units[order["target"]]["cell"]
			Combat.declare(unit, settings, order["count"])
		if order.get("evade", false):
			unit["power"] -= int(settings["evadeCost"])
			unit["evading"] = true
			if not order.has("count"):
				unit["declared"] = "evade"
	return true
