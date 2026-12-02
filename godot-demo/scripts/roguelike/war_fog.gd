extends RefCounted

const RANGE := 4

static func can_see(from: Vector2i, to: Vector2i, line_clear: Callable) -> bool:
	return absi(from.x - to.x) + absi(from.y - to.y) <= RANGE and line_clear.call(from, to)

# Trace between cell centers. At an exact corner, only a fully closed corner blocks.
static func line_clear(from: Vector2i, to: Vector2i, blocks: Callable) -> bool:
	var delta := to - from
	var span := delta.abs()
	var direction := delta.sign()
	var crossed := Vector2i.ZERO
	var cell := from
	while cell != to:
		var x := (2 * crossed.x + 1) * span.y
		var y := (2 * crossed.y + 1) * span.x
		if x == y:
			if blocks.call(cell + Vector2i(direction.x, 0)) and blocks.call(cell + Vector2i(0, direction.y)):
				return false
			cell += direction
			crossed += Vector2i.ONE
		elif x < y:
			cell.x += direction.x
			crossed.x += 1
		else:
			cell.y += direction.y
			crossed.y += 1
		if cell != to and blocks.call(cell):
			return false
	return true

static func reveal(explored: Dictionary, size: Vector2i, origin: Vector2i, on_board: Callable, clear: Callable) -> void:
	for y in range(maxi(0, origin.y - RANGE), mini(size.y, origin.y + RANGE + 1)):
		for x in range(maxi(0, origin.x - RANGE), mini(size.x, origin.x + RANGE + 1)):
			var cell := Vector2i(x, y)
			if on_board.call(cell) and can_see(origin, cell, clear):
				explored[cell] = true

