extends RefCounted

const Data = preload("res://scripts/roguelike/floor_data.gd")
const Layout = preload("res://scripts/roguelike/floor_layout.gd")
const Unit = preload("res://scripts/roguelike/unit_state.gd")

# Patrols and friendly units can move out of the way. Only fixed occupancy counts here.
static func can_reach_supply(team: Array, supply: Vector2i, tile_at: Callable, terrain_specs: Array, permanently_blocked: Callable) -> bool:
	if not Layout.ordinary(tile_at.call(supply)):
		return false
	for index in team.size():
		var saved: Dictionary = team[index]
		var unit: Dictionary = saved.unit
		if unit.hp <= 0 or unit.melt:
			continue
		if _can_reach(saved, supply, tile_at, int(terrain_specs[index]), permanently_blocked):
			return true
	return false

static func _can_reach(saved: Dictionary, supply: Vector2i, tile_at: Callable, terrain: int, permanently_blocked: Callable) -> bool:
	var unit: Dictionary = saved.unit
	var origin: Vector2i = unit.cell
	if origin == supply:
		return true
	var cards := Unit.rebuild_deck(saved.move_deck, saved.move_hand, saved.move_discard)
	var move_kinds := {}
	for id: String in cards:
		var card: Dictionary = Data.CARDS.get(id, {})
		if card.get("kind") == "move":
			move_kinds[id] = card
	# A regenerating unit can wait for power before its next move.
	var regenerates: bool = unit.regen > 0
	var budget: int = unit.max_power if regenerates else unit.power
	var best := {origin: budget}
	var frontier: Array[Vector2i] = [origin]
	var head := 0
	while head < frontier.size():
		var cell := frontier[head]
		head += 1
		var available: int = best[cell]
		for id: String in move_kinds:
			var card: Dictionary = move_kinds[id]
			if card.cost > available:
				continue
			var remaining: int = available if regenerates else available - int(card.cost)
			for next: Vector2i in _destinations(cell, int(card.steps), id == "cross", tile_at, terrain, permanently_blocked):
				if next == supply:
					return true
				if remaining > int(best.get(next, -1)):
					best[next] = remaining
					frontier.append(next)
	return false

static func _destinations(origin: Vector2i, distance: int, special: bool, tile_at: Callable, terrain: int, permanently_blocked: Callable) -> Array[Vector2i]:
	var seen := {origin: 0}
	var cells: Array[Vector2i] = [origin]
	var head := 0
	while head < cells.size():
		var cell := cells[head]
		head += 1
		var steps: int = seen[cell]
		if steps >= distance:
			continue
		for offset: Vector2i in Layout.DIRECTIONS:
			var next := cell + offset
			if seen.has(next) or permanently_blocked.call(next):
				continue
			if not Layout.can_step(tile_at.call(cell), tile_at.call(next), offset, special, terrain):
				continue
			seen[next] = steps + 1
			cells.append(next)
	cells.pop_front()
	return cells
