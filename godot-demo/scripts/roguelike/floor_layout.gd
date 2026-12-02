extends RefCounted

const Data = preload("res://scripts/roguelike/floor_data.gd")
const FloorTwo = preload("res://scripts/roguelike/second_floor_data.gd")
const Room = preload("res://scripts/roguelike/boss_room.gd")
const LIMITS := [Vector2i(13, 11), Vector2i(15, 12), Vector2i(17, 13), Vector2i(19, 15), Vector2i(21, 16)]
const CENTRAL_ROOM_LIMIT := Vector2i(24, 20)
const TILE_COUNTS := [100, 128, 156, 216, 248]
enum { DECK, GRATE, HIGH, TUNNEL, WALL, SUPPLY, BOUNDARY }
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SCATTER := [WALL, WALL, WALL, WALL, WALL, WALL, WALL, WALL, HIGH, HIGH, HIGH, TUNNEL, TUNNEL, TUNNEL]

static func fixed(start: Vector2i, event: Vector2i, enemies: Array) -> Dictionary:
	var tiles := {Data.HIGH: HIGH, Data.TUNNEL: TUNNEL, event: SUPPLY}
	return {"size": Data.SIZE, "start": start, "event": event, "enemies": enemies, "tiles": tiles, "ring": false}

static func generate(seed_value: int, floor_number := 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var profile := clampi(floor_number - 1, 0, TILE_COUNTS.size() - 1)
	var limit: Vector2i = LIMITS[profile]
	var count: int = TILE_COUNTS[profile]
	var central_room := floor_number == 5 and rng.randi_range(0, 1) == 0
	var shape := _grow_around_room(rng, count) if central_room else _grow(rng, limit, count)
	while shape.size.x * shape.size.y == count:
		shape = _grow(rng, limit, count)
	var tiles: Dictionary = shape.tiles
	var size: Vector2i = shape.size
	var occupied := {}
	if central_room:
		occupied[shape.room_exit] = true
	var start := _take_cell(tiles, occupied, rng, func(cell: Vector2i):
		return cell.x == 1 and cell.y >= 2 and cell.y < size.y - 1 and DIRECTIONS.filter(func(direction: Vector2i): return tiles.has(cell + direction)).size() >= 2
	)
	var guard_start := Vector2i(-1, -1)
	if floor_number > 1:
		guard_start = _take_cell(tiles, occupied, rng, func(cell: Vector2i): return Data.distance(cell, start) == 1)
	var boss: Vector2i
	if central_room:
		boss = shape.room_exit
	else:
		boss = _take_cell(tiles, occupied, rng, func(cell: Vector2i): return cell.x == size.x - 1)
	var event := _take_cell(tiles, occupied, rng, func(cell: Vector2i): return Data.distance(cell, start) in [3, 4, 5])
	var enemies: Array = (Data.HOSTILES if floor_number == 1 else FloorTwo.HOSTILES).duplicate(true)
	for index in 3:
		var low := 2 + (2 + profile / 2) * index
		enemies[index].cell = _take_cell(tiles, occupied, rng, func(cell: Vector2i): return Data.distance(cell, start) >= low and Data.distance(cell, start) <= low + 2)
	enemies[3].cell = boss
	var candidates: Array[Vector2i] = []
	for cell: Vector2i in tiles:
		tiles[cell] = GRATE if rng.randi_range(0, 5) == 0 else DECK
		if not occupied.has(cell) and Data.distance(cell, start) > 1 and cell.x >= 2 and cell.x <= size.x - 2:
			candidates.append(cell)
	for kind: int in SCATTER:
		while not candidates.is_empty():
			var cell: Vector2i = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
			var previous: int = tiles[cell]
			tiles[cell] = kind
			if _ordinary_ground_connected(tiles, start):
				break
			tiles[cell] = previous
	tiles[event] = SUPPLY
	var layout := {"size": size, "start": start, "guard_start": guard_start, "event": event, "enemies": enemies, "tiles": tiles, "ring": true}
	if floor_number == 4:
		enemies.back().merge({"label": "第四层首领", "hp": 350, "gold": 18}, true)
	elif floor_number in [3, 5]:
		_attach_room(layout, floor_number, central_room)
	layout.boundary = _boundary(layout.tiles)
	return layout

static func _attach_room(layout: Dictionary, floor_number: int, central_room: bool) -> void:
	if not central_room:
		var offset := Vector2i(0, 3)
		var shifted := {}
		for cell: Vector2i in layout.tiles:
			shifted[cell + offset] = layout.tiles[cell]
		layout.tiles = shifted
		layout.start += offset
		layout.guard_start += offset
		layout.event += offset
		layout.size += offset
		for enemy: Dictionary in layout.enemies:
			enemy.cell += offset
	var boss: Dictionary = layout.enemies.back()
	var annex := Room.attach(layout.tiles, boss.cell, DECK, WALL, GRATE)
	layout.boss_room = annex.room
	layout.gate = annex.gate
	layout.room_location = "center" if central_room else "edge"
	layout.size = layout.size.max(annex.room.end)
	boss.merge({"cell": annex.boss, "label": "幽灵守卫" if floor_number == 3 else "核心守卫", "hp": 150 if floor_number == 3 else 420,
		"gold": 18, "shot": 40 if floor_number == 3 else 45, "area": 25 if floor_number == 3 else 35}, true)

static func _grow(rng: RandomNumberGenerator, limit: Vector2i, count: int) -> Dictionary:
	var origin := limit / 2 + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
	var cells := {origin: DECK}
	var queued := {origin: true}
	var frontier: Array[Vector2i] = []
	_add_frontier(origin, frontier, queued, limit)
	while cells.size() < count:
		var cell: Vector2i = frontier.pop_at(rng.randi_range(0, frontier.size() - 1))
		cells[cell] = DECK
		_add_frontier(cell, frontier, queued, limit)
	return _normalize(cells)

static func _grow_around_room(rng: RandomNumberGenerator, count: int) -> Dictionary:
	var origin := Vector2i(rng.randi_range(9, 11), rng.randi_range(6, 8))
	var excluded := Room.central_exclusion(origin)
	var escort := excluded.grow(1)
	var exit := Vector2i(escort.position.x, origin.y + Room.ROOM_SIZE.y / 2)
	var cells := {}
	var queued := {}
	# A connected ring of ordinary terrain places the room inside the exploration area.
	for y in range(escort.position.y, escort.end.y):
		for x in range(escort.position.x, escort.end.x):
			var cell := Vector2i(x, y)
			queued[cell] = true
			if not excluded.has_point(cell):
				cells[cell] = DECK
	var frontier: Array[Vector2i] = []
	for cell: Vector2i in cells:
		_add_frontier(cell, frontier, queued, CENTRAL_ROOM_LIMIT)
	while cells.size() < count:
		var cell: Vector2i = frontier.pop_at(rng.randi_range(0, frontier.size() - 1))
		cells[cell] = DECK
		_add_frontier(cell, frontier, queued, CENTRAL_ROOM_LIMIT)
	return _normalize(cells, exit)

static func _normalize(cells: Dictionary, room_exit := Vector2i(-1, -1)) -> Dictionary:
	var low: Vector2i = cells.keys().front()
	var high := low
	for cell: Vector2i in cells:
		low = low.min(cell)
		high = high.max(cell)
	var tiles := {}
	for cell: Vector2i in cells:
		tiles[cell - low] = DECK
	return {"tiles": tiles, "size": high - low + Vector2i.ONE, "room_exit": room_exit - low}

static func _add_frontier(cell: Vector2i, frontier: Array[Vector2i], queued: Dictionary, limit: Vector2i) -> void:
	for direction: Vector2i in DIRECTIONS:
		var next := cell + direction
		if contains(limit, next) and not queued.has(next):
			queued[next] = true
			frontier.append(next)

static func _take_cell(tiles: Dictionary, occupied: Dictionary, rng: RandomNumberGenerator, preferred: Callable) -> Vector2i:
	var pool: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []
	for cell: Vector2i in tiles:
		if occupied.has(cell):
			continue
		fallback.append(cell)
		if preferred.call(cell):
			pool.append(cell)
	if pool.is_empty():
		pool = fallback
	var cell: Vector2i = pool[rng.randi_range(0, pool.size() - 1)]
	occupied[cell] = true
	return cell

static func _boundary(tiles: Dictionary) -> Dictionary:
	var ring := {}
	for cell: Vector2i in tiles:
		for y in range(-1, 2):
			for x in range(-1, 2):
				var neighbor := cell + Vector2i(x, y)
				if not tiles.has(neighbor):
					ring[neighbor] = true
	return ring

static func contains(size: Vector2i, cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size).has_point(cell)

static func ordinary(kind: int) -> bool:
	return kind in [DECK, GRATE, SUPPLY]

static func passable(kind: int, special: bool, terrain_spec: int) -> bool:
	return ordinary(kind) or (special and (kind == HIGH and terrain_spec != 0 or kind == TUNNEL and terrain_spec == 0))

static func _ordinary_ground_connected(tiles: Dictionary, start: Vector2i) -> bool:
	var seen := {start: true}
	var frontier: Array[Vector2i] = [start]
	var head := 0
	while head < frontier.size():
		var cell := frontier[head]
		head += 1
		for direction: Vector2i in DIRECTIONS:
			var next := cell + direction
			if not seen.has(next) and ordinary(tiles.get(next, BOUNDARY)):
				seen[next] = true
				frontier.append(next)
	for cell: Vector2i in tiles:
		if ordinary(tiles[cell]) and not seen.has(cell):
			return false
	return true

