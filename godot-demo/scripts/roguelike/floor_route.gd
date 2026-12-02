extends RefCounted

const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const FloorTwo = preload("res://scripts/roguelike/second_floor_data.gd")


static func battle(layout: Dictionary, ally_starts: Array, event_ammo: int, boss_room := Rect2i()) -> Dictionary:
	return {
		"layout": layout,
		"ally_starts": ally_starts,
		"event_ammo": event_ammo,
		"boss_room": boss_room,
	}


static func prototype(first_layout: Dictionary) -> Array[Dictionary]:
	var second_layout := Layout.fixed(FloorTwo.START, FloorTwo.EVENT, FloorTwo.HOSTILES)
	return [
		battle(first_layout, [first_layout.start], 6),
		battle(second_layout, [FloorTwo.START, FloorTwo.GUARD_START], 8),
	]


static func battle_at(floors: Array, number: int) -> Dictionary:
	if number < 1 or number > floors.size():
		return {}
	return floors[number - 1]


static func next_battle(floors: Array, completed_number: int) -> Dictionary:
	if completed_number < 1:
		return {}
	return battle_at(floors, completed_number + 1)


static func victory_phase(floors: Array, number: int) -> String:
	return "complete" if next_battle(floors, number).is_empty() else "supply"
