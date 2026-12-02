extends RefCounted

const Unit := preload("res://scripts/roguelike/unit_state.gd")
const COST := 12
const AMMO := 6


static func can_revive(unit: Dictionary, gold: int) -> bool:
	return gold >= COST and unit.has("hp") and unit.hp <= 0 and unit.get("max_hp", 0) > 0


# The caller commits both values only after the supply-phase and target checks.
static func revive(unit: Dictionary, gold: int) -> Dictionary:
	if not can_revive(unit, gold):
		return {}
	var restored := unit.duplicate(true)
	restored.hp = maxi(1, floori(float(restored.max_hp) * 0.5))
	restored.ammo = AMMO
	Unit.apply_supply(restored)
	return {"unit": restored, "gold": gold - COST, "cost": COST}
