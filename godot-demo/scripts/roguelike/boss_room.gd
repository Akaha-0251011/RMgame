extends RefCounted

const ROOM_SIZE := Vector2i(7, 7)
const PASSAGE_LENGTH := 3
const BOSS_CELL := Vector2i(5, 3)
const COVER_CELLS := [Vector2i(2, 1), Vector2i(2, 5), Vector2i(4, 1), Vector2i(4, 5)]
const GRATES := [Vector2i(1, 3), Vector2i(3, 3), Vector2i(5, 3)]

static func central_exclusion(room_origin: Vector2i) -> Rect2i:
	# Keep ordinary cells off the room perimeter and off both sides of the passage.
	return Rect2i(room_origin - Vector2i(PASSAGE_LENGTH, 1), ROOM_SIZE + Vector2i(PASSAGE_LENGTH + 1, 2))

static func attach(tiles: Dictionary, exit: Vector2i, deck: int, wall: int, grate: int) -> Dictionary:
	for distance in range(1, PASSAGE_LENGTH + 1):
		tiles[exit + Vector2i(distance, 0)] = deck
	var room := Rect2i(exit + Vector2i(PASSAGE_LENGTH + 1, -3), ROOM_SIZE)
	for y in room.size.y:
		for x in room.size.x:
			var local := Vector2i(x, y)
			tiles[room.position + local] = wall if local in COVER_CELLS else grate if local in GRATES else deck
	return {"room": room, "gate": exit + Vector2i(PASSAGE_LENGTH, 0), "boss": room.position + BOSS_CELL}

