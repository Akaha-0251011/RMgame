extends RefCounted

const Board := preload("res://scripts/core/board.gd")
const Catalog := preload("res://scripts/core/catalog.gd")
const Units := preload("res://scripts/core/units.gd")

static func in_range(unit: Dictionary, cell: Vector2i) -> bool:
	var origin: Vector2i = unit["cell"]
	var distance := Board.distance(origin, cell)
	if not Board.in_board(cell) or distance > Catalog.attack_range(unit["type"]):
		return false
	if Board.terrain(origin) == "tunnel":
		return distance > 0 and cell - origin == Units.facing(unit) * distance
	return true

static func visible_cells(units: Array, side: String) -> Dictionary:
	var cells := {}
	for unit in units:
		if not unit["alive"] or unit["side"] != side:
			continue
		cells[unit["cell"]] = true
		for y in Board.SIZE:
			for x in Board.SIZE:
				var cell := Vector2i(x, y)
				if in_range(unit, cell) and Board.los_clear(unit["cell"], cell):
					cells[cell] = true
	return cells
